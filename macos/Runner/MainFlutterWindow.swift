import Cocoa
import FlutterMacOS
import window
import LaunchAtLogin

class MainFlutterWindow: NSWindow {
    override func awakeFromNib() {
        let flutterViewController = FlutterViewController()
        let windowFrame = self.frame
        self.contentViewController = flutterViewController
        self.setFrame(windowFrame, display: true)
        
        FlutterMethodChannel(
            name: "launch_at_startup", binaryMessenger: flutterViewController.engine.binaryMessenger
        )
        .setMethodCallHandler { (_ call: FlutterMethodCall, result: @escaping FlutterResult) in
            switch call.method {
            case "launchAtStartupIsEnabled":
                result(LaunchAtLogin.isEnabled)
            case "launchAtStartupSetEnabled":
                if let arguments = call.arguments as? [String: Any] {
                    LaunchAtLogin.isEnabled = arguments["setEnabledValue"] as! Bool
                }
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
        
        registerPowerSave(flutterViewController.engine.binaryMessenger)

        registerDesktopIcons(flutterViewController.engine.binaryMessenger)
        RegisterGeneratedPlugins(registry: flutterViewController)
        super.awakeFromNib()
    }
    override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        super.order(place, relativeTo: otherWin)
        hiddenWindowAtLaunch()
    }
}

private func registerPowerSave(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "io.portal.xfc/power_save", binaryMessenger: messenger)
        .setMethodCallHandler { call, result in
            if call.method == "isPowerSaveMode" {
                if #available(macOS 12.0, *) {
                    result(ProcessInfo.processInfo.isLowPowerModeEnabled)
                } else {
                    result(false)
                }
                return
            }
            result(FlutterMethodNotImplemented)
        }
}

private func registerDesktopIcons(_ messenger: FlutterBinaryMessenger) {
    let name = "com.follow.clashx/desktop_icons"
    let queue = DispatchQueue(label: name, qos: .userInitiated)
    FlutterMethodChannel(name: name, binaryMessenger: messenger)
        .setMethodCallHandler { call, result in
            if call.method == "listRunning" {
                let apps: [[String: String]] = NSWorkspace.shared.runningApplications.compactMap { app in
                    guard let executable = app.executableURL?.lastPathComponent,
                          !executable.isEmpty,
                          app.activationPolicy == .regular || app.bundleURL != nil else { return nil }
                    return ["exe": executable,
                            "name": app.localizedName ?? executable,
                            "bundle": app.bundleURL?.path ?? ""]
                }
                return result(apps)
            }
            guard call.method == "load" else { return result(FlutterMethodNotImplemented) }
            guard let args = call.arguments as? [String: Any],
                  let path = args["source"] as? String else { return result(nil) }
            queue.async {
                let png = autoreleasepool { applicationIcon(path) }
                DispatchQueue.main.async {
                    result(png.map { FlutterStandardTypedData(bytes: $0) })
                }
            }
        }
}

// Use the Finder icon for the bundle, including icons from asset catalogs.
private func applicationIcon(_ path: String) -> Data? {
    guard path.hasPrefix("/"), path.hasSuffix(".app"),
          FileManager.default.fileExists(atPath: path),
          let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 96, pixelsHigh: 96, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
          ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
    let icon = NSWorkspace.shared.icon(forFile: path)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    icon.draw(in: NSRect(x: 0, y: 0, width: 96, height: 96),
              from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])
}

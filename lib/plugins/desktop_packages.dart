import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Installed desktop applications, read without any native code: Spotlight on
/// macOS, the registry through PowerShell on Windows, and `.desktop` files on
/// Linux. `packageName` carries the name the engine matches with
/// PROCESS-NAME — the executable basename — so a picked app is also the rule
/// it becomes.
class DesktopPackages {
  DesktopPackages._internal();

  static DesktopPackages? _instance;

  factory DesktopPackages() {
    _instance ??= DesktopPackages._internal();
    return _instance!;
  }

  @visibleForTesting
  ProcessRunner runProcess = Process.run;

  Future<List<Package>> getPackages() async {
    try {
      if (system.isMacOS) return _sortByName(await _listMacOSApps());
      if (system.isWindows) return _sortByName(await _listWindowsApps());
      if (system.isLinux) return _sortByName(_listLinuxApps());
    } catch (error) {
      commonPrint.log(
        'desktop app listing failed: ${compactError(error)}',
        logLevel: LogLevel.warning,
      );
    }
    return [];
  }

  static List<Package> _sortByName(List<Package> packages) {
    final sorted = [...packages];
    sorted.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return sorted;
  }

  // ---- macOS: Spotlight for the bundles, Info.plist for the executable ----

  static const _macOSMaxConcurrency = 8;

  Future<List<Package>> _listMacOSApps() async {
    final found = await runProcess(
      'mdfind',
      const ['kMDItemContentType == "com.apple.application-bundle"'],
    );
    if (found.exitCode != 0) return [];
    final paths = (found.stdout as String)
        .split('\n')
        .map((item) => item.trim())
        .where((item) => item.endsWith('.app'))
        .toList();
    final pool = TaskPool(_macOSMaxConcurrency);
    final apps = await Future.wait(
      paths.map((path) => pool.run(() => _macOSAppFrom(path))),
    );
    return apps.whereType<Package>().toList();
  }

  Future<Package?> _macOSAppFrom(String path) async {
    final executable = await _macOSExecutable(path);
    if (executable.isEmpty) return null;
    final name = path.split('/').last;
    final label = name.endsWith('.app')
        ? name.substring(0, name.length - '.app'.length)
        : name;
    final systemApp = path.startsWith('/System/') ||
        path.startsWith('/Library/') ||
        path.startsWith('/usr/');
    return Package(
      packageName: executable,
      label: label,
      system: systemApp,
      internet: true,
      lastUpdateTime: 0,
    );
  }

  /// The executable name an app's processes run as, from its Info.plist —
  /// the exact string PROCESS-NAME matches.
  Future<String> _macOSExecutable(String appPath) async {
    final plist = File('$appPath/Contents/Info.plist');
    try {
      final text = latin1.decode(await plist.readAsBytes());
      final executable = parseMacOSExecutable(text);
      if (executable != null) return executable;
    } catch (_) {
      // The file is missing or unreadable; the slow path below reports it.
    }
    try {
      final result = await runProcess('defaults', [
        'read',
        '$appPath/Contents/Info.plist',
        'CFBundleExecutable',
      ]);
      if (result.exitCode == 0) {
        final value = (result.stdout as String).trim();
        if (value.isNotEmpty) return value;
      }
    } catch (_) {}
    return '';
  }

  @visibleForTesting
  static String? parseMacOSExecutable(String plistText) {
    return RegExp(
      r'<key>\s*CFBundleExecutable\s*</key>\s*<string>([^<]+)</string>',
    ).firstMatch(plistText)?.group(1)?.trim();
  }

  // ---- Windows: uninstall registry + App Paths, in one PowerShell call ----

  static const _windowsScript = r'''
$ErrorActionPreference = 'SilentlyContinue'
$items = @{}
$roots = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
Get-ItemProperty $roots | Where-Object { $_.DisplayName } | ForEach-Object {
  $icon = $_.DisplayIcon
  if ($icon -and $icon -match '\.exe(,|$)') {
    $exe = [System.IO.Path]::GetFileName(($icon -split ',')[0])
    if ($exe -and -not $items.ContainsKey($exe)) { $items[$exe] = "$($_.DisplayName)" }
  }
}
Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths' | ForEach-Object {
  $exe = $_.PSChildName
  if (-not $items.ContainsKey($exe)) { $items[$exe] = $exe }
}
$items.GetEnumerator() | ForEach-Object { [PSCustomObject]@{ exe = $_.Key; name = $_.Value } } | ConvertTo-Json -Compress
''';

  Future<List<Package>> _listWindowsApps() async {
    final result = await runProcess('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      _windowsScript,
    ]);
    if (result.exitCode != 0) return [];
    return parseWindowsAppsJson(result.stdout as String);
  }

  @visibleForTesting
  static List<Package> parseWindowsAppsJson(String output) {
    final decoded = json.decode(output);
    final entries = decoded is List ? decoded : decoded == null ? [] : [decoded];
    return [
      for (final entry in entries)
        if (entry is Map)
          Package(
            packageName: '${entry['exe']}',
            label: '${entry['name'] ?? entry['exe']}',
            system: false,
            internet: true,
            lastUpdateTime: 0,
          ),
    ];
  }

  // ---- Linux: .desktop entries, executables stripped of launch args ----

  static List<Package> _listLinuxApps() {
    final dirs = [
      '/usr/share/applications',
      '/usr/local/share/applications',
      '${Platform.environment['HOME']}/.local/share/applications',
    ];
    final packages = <String, Package>{};
    for (final dir in dirs) {
      final entries = Directory(dir).listSync().whereType<File>();
      for (final file in entries) {
        if (!file.path.endsWith('.desktop')) continue;
        final package = parseLinuxDesktopFile(
          file.readAsStringSync(),
          file.path,
        );
        if (package != null) {
          packages.putIfAbsent(package.packageName, () => package);
        }
      }
    }
    return packages.values.toList();
  }

  @visibleForTesting
  static Package? parseLinuxDesktopFile(String content, String path) {
    if (content.contains('NoDisplay=true')) return null;
    if (content.contains('Terminal=true')) return null;
    String? value(String key) {
      final match = RegExp('^$key=(.*)\$', multiLine: true)
          .firstMatch(content);
      return match?.group(1)?.trim();
    }

    final exec = value('Exec');
    if (exec == null || exec.isEmpty) return null;
    final command = exec
        .replaceAll(RegExp(r'%[fFuUdDnNickvm]'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    final executable = command
        .replaceAll("'", '')
        .replaceAll('"', '')
        .split('/')
        .last;
    if (executable.isEmpty) return null;
    final name = value('Name') ??
        path.split('/').last.replaceAll('.desktop', '');
    return Package(
      packageName: executable,
      label: name,
      system: !path.startsWith('${Platform.environment['HOME']}'),
      internet: true,
      lastUpdateTime: 0,
    );
  }
}

final desktopPackages = DesktopPackages();

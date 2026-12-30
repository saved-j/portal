import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../setup.dart' as setup;
import 'package:fl_clash/common/desktop_channel.dart' as channel;
import 'helpers/scratch_temp.dart';

void main() {
  group('setup.dart', () {
    test('a pre build of macOS takes its own bundle id and name', () {
      final config = setup.macosChannelConfig('pre')!;

      expect(config, contains('PRODUCT_BUNDLE_IDENTIFIER = io.portal.xfc.pre'));
      expect(config, contains('APP_DISPLAY_NAME = Portal Pre'));
      expect(setup.macosBundleName('pre'), 'Portal Pre.app');
    });

    test('stable and dev builds of macOS keep the stable identity', () {
      for (final env in ['stable', 'dev']) {
        expect(setup.macosChannelConfig(env), isNull);
        expect(setup.macosBundleName(env), 'Portal.app');
      }
    });

    test('macOS packaging sends old staging files to Trash', () {
      if (!Platform.isMacOS) return;
      final dir = scratchTempDir('portal-packaging-trash-');
      final old = File(p.join(dir.path, 'old.dmg'))
        ..writeAsStringSync('previous');
      setup.trashMacosPath(old.path);
      expect(old.existsSync(), isFalse);
      setup.trashMacosPath(dir.path);
      expect(dir.existsSync(), isFalse);
    });

    test('macOS packaging never calls permanent delete', () {
      final source = File('setup.dart').readAsStringSync();
      final start = source.indexOf('Future<void> _packageMacos(');
      final end = source.indexOf('List<String> macosSigningOrder(', start);
      expect(start, isNonNegative);
      expect(end, greaterThan(start));
      final macos = source.substring(start, end);
      expect(macos, isNot(contains('.deleteSync(')));
      expect(macos, contains('trashMacosPath('));
    });

    test('Windows packaging never calls permanent delete', () {
      final source = File('setup.dart').readAsStringSync();
      final start = source.indexOf('Future<void> _packageWindows(');
      final end = source.indexOf('String _innoSetupCompiler(', start);
      expect(start, isNonNegative);
      expect(end, greaterThan(start));
      final windows = source.substring(start, end);
      expect(windows, isNot(contains('.deleteSync(')));
      expect(windows, isNot(contains('.delete(')));
      expect(windows, contains('trashPath('));
    });

    test('Linux packaging never calls permanent delete', () {
      final source = File('setup.dart').readAsStringSync();
      String between(String from, String to) {
        final start = source.indexOf(from);
        final end = source.indexOf(to, start);
        expect(start, isNonNegative, reason: '$from must be present');
        expect(end, greaterThan(start), reason: '$to must follow $from');
        return source.substring(start, end);
      }

      for (final MapEntry(key: from, value: to) in {
        'Future<void> _packageDeb(': 'String rpmSpecOf(',
        'Future<void> _packageRpm(': 'Future<void> _packageAppImage(',
        'Future<void> _packageAppImage(': 'String _detectArch(',
      }.entries) {
        final body = between(from, to);
        expect(
          body,
          contains('trashPath('),
          reason: '$from must trash, not delete',
        );
        expect(body, isNot(contains('.deleteSync(')), reason: '$from must not unlink');
        expect(body, isNot(contains('.delete(')), reason: '$from must not unlink');
      }
    });

    test('package outputs are preserved before external tools overwrite them', () {
      final source = File('setup.dart').readAsStringSync();
      String body(String from, String to) {
        final start = source.indexOf(from);
        final end = source.indexOf(to, start);
        expect(start, isNonNegative);
        expect(end, greaterThan(start));
        return source.substring(start, end);
      }

      final windows = body(
        'Future<void> _packageWindows(',
        'String _innoSetupCompiler(',
      );
      expect(windows, contains('trashPath(scriptFile.path);'));
      expect(windows, contains('trashPath(setupOutput);'));
      for (final MapEntry(key: from, value: to) in {
        'Future<void> _packageDeb(': 'String rpmSpecOf(',
        'Future<void> _packageRpm(': 'Future<void> _packageAppImage(',
        'Future<void> _packageAppImage(': 'String _detectArch(',
      }.entries) {
        final package = body(from, to);
        expect(package, contains('final output = build.dist('));
        expect(package, contains('trashPath(output);'));
      }
    });

    test('the Windows fallback quarantines instead of deleting', () {
      final scratch = Directory(
        p.join('.dart_tool', 'portal-packaging-test'),
      )..createSync(recursive: true);
      final dir = Directory(
        p.join(
          scratch.path,
          'quarantine-${DateTime.now().microsecondsSinceEpoch}',
        ),
      )..createSync(recursive: true);
      final old = File(p.join(dir.path, 'stale.bin'))
        ..writeAsStringSync('previous');
      setup.quarantinePath(old.path);
      expect(old.existsSync(), isFalse);
      final trash = Directory(p.join(dir.path, '.trash'));
      expect(trash.existsSync(), isTrue);
      final kept = trash
          .listSync()
          .whereType<File>()
          .singleWhere((f) => f.path.contains('stale.bin'));
      expect(kept.readAsStringSync(), 'previous');
      // The fixture moves aside too — a rename, never an unlink.
      setup.quarantinePath(dir.path);
      expect(dir.existsSync(), isFalse);
    });

    test('Linux trash falls back to a reversible quarantine without gio or trash-put', () {
      final source = File('setup.dart').readAsStringSync();
      final start = source.indexOf('void trashPath(');
      final end = source.indexOf('void _runTrash(', start);
      expect(start, isNonNegative);
      expect(end, greaterThan(start));
      final trash = source.substring(start, end);
      expect(trash, contains("if (_tryTrash('gio', ['trash', path])) return;"));
      expect(
        trash,
        contains("if (_tryTrash('trash-put', [path])) return;"),
        reason: 'headless Linux must fall back without throwing',
      );
      expect(trash, contains('quarantinePath(path);'));
      expect(trash, isNot(contains("_runTrash('trash-put'")));
    });

    test('the xcconfig the pre build writes is optional and ignored', () {
      final appInfo = File(
        p.join('macos', 'Runner', 'Configs', 'AppInfo.xcconfig'),
      ).readAsStringSync();
      final gitignore = File('.gitignore').readAsStringSync();

      expect(appInfo, contains('#include? "Channel.xcconfig"'));
      expect(gitignore, contains('/macos/Runner/Configs/Channel.xcconfig'));
    });

    test('a macOS release build fails when its defines and bundle id part', () {
      final project = File(
        p.join('macos', 'Runner.xcodeproj', 'project.pbxproj'),
      ).readAsStringSync();
      final check = project.indexOf(
        'F5C0FFEE2F10000100000002 /* Check Channel */,',
      );
      final sources = project.indexOf(
        '33CC10E92044A3C60003C045 /* Sources */,',
      );

      expect(check, isNonNegative);
      expect(check, lessThan(sources));
      expect(project, contains(r'expected=io.portal.xfc.pre'));
      expect(
        project,
        contains(r'[ \"$CONFIGURATION\" = \"Debug\" ] && exit 0'),
      );
    });

    test('Android reads the channel as Dart does', () {
      final gradle = File(
        p.join('android', 'app', 'build.gradle.kts'),
      ).readAsStringSync();

      expect(gradle, contains('.associate {'));
      expect(gradle, contains('(dartDefines["APP_ENV"] ?: "pre") == "pre"'));
      expect(gradle, contains('applicationIdSuffix = ".pre"'));
    });

    test('parses -v as verbose mode', () {
      final results = setup.createSetupArgParser().parse(['android', '-v']);

      expect(results['verbose'], isTrue);
      expect(results.rest, ['android']);
    });

    test('accepts dev application environment', () {
      final results = setup.createSetupArgParser().parse([
        'android',
        '--env',
        'dev',
      ]);

      expect(results['env'], 'dev');
    });

    test('Flutter build environment does not depend on Core SHA256', () {
      expect(setup.createBuildEnvironment('dev'), {'APP_ENV': 'dev'});
    });

    test('omits verbose from flutter build args by default', () {
      final args = setup.createFlutterBuildArgs(
        platform: 'android',
        verbose: false,
      );

      expect(args, ['dart-define-from-file=env.json', 'split-per-abi']);
    });

    test('adds verbose to flutter build args with -v', () {
      final args = setup.createFlutterBuildArgs(
        platform: 'android',
        verbose: true,
      );

      expect(args, [
        'verbose',
        'dart-define-from-file=env.json',
        'split-per-abi',
      ]);
    });

    test('Windows executable version matches the release version', () {
      final args = setup.createFlutterBuildArgs(
        platform: 'windows',
        verbose: false,
        appVersion: '0.7.78',
      );
      expect(args, ['dart-define-from-file=env.json', 'build-name=0.7.78']);
    });

    test('refuses to package while a native build hook is skipped', () {
      const pubspec = '''
hooks:
  user_defines:
    setup:
      build_assets: false
    rust_api:
      build_assets: true
''';

      expect(setup.packagesNotBuildingAssets(pubspec), ['setup']);
      expect(setup.packagesNotBuildingAssets('name: x\n'), isEmpty);
    });

    test('packages every Linux format on every architecture', () {
      expect(setup.createPackageTargets('linux', null), 'deb,appimage,rpm');
      expect(setup.createPackageTargets('linux', 'deb'), 'deb');
      expect(setup.createPackageTargets('macos', null), 'dmg');
    });

    test('names artifacts by platform and architecture', () {
      expect(
        setup.artifactName('windows', 'amd64', '-setup.exe'),
        'Portal-windows-amd64-setup.exe',
      );
      expect(
        setup.artifactName('android', 'arm64-v8a', '.apk'),
        'Portal-android-arm64-v8a.apk',
      );
    });

    test('signs the code inside the macOS app before the app', () {
      final root = scratchTempDir('setup_sign');
      addTearDown(() => trashDir(root));
      final app = p.join(root.path, 'Portal.app');
      String at(String path) => p.joinAll([app, ...path.split('/')]);
      for (final dir in [
        'Contents/Frameworks/FlutterMacOS.framework',
        'Contents/Frameworks/App.framework',
        'Contents/Library/LoginItems/Helper.app',
        'Contents/Resources/plugin.bundle',
      ]) {
        Directory(at(dir)).createSync(recursive: true);
      }
      for (final file in [
        'Contents/MacOS/Portal',
        'Contents/MacOS/FlClashCore',
        'Contents/Frameworks/Info.plist',
      ]) {
        File(at(file)).createSync(recursive: true);
      }

      expect(setup.macosSigningOrder(app), [
        at('Contents/Frameworks/App.framework'),
        at('Contents/Frameworks/FlutterMacOS.framework'),
        at('Contents/Library/LoginItems/Helper.app'),
        at('Contents/MacOS/FlClashCore'),
        app,
      ]);
    });

    test('unsigned macOS bundle retains the file picker entitlement', () {
      final entitlements = File('macos/Runner/Release.entitlements').readAsStringSync();
      expect(entitlements, contains('com.apple.security.files.user-selected.read-write'));
      const root = '/portal';
      const app = '/portal/build/Portal.app';
      expect(setup.macosAdhocSignArguments(app, app, root), [
        '--force',
        '--sign',
        '-',
        '--entitlements',
        p.join(root, 'macos', 'Runner', 'Release.entitlements'),
        app,
      ]);
      const core = '$app/Contents/MacOS/FlClashCore';
      expect(setup.macosAdhocSignArguments(app, core, root), [
        '--force',
        '--sign',
        '-',
        core,
      ]);
    });

    test('a release tag is the app version, else the pubspec one', () {
      expect(
        setup.appVersionOf(
          pubspecVersion: '0.9.1',
          environment: {'GITHUB_REF_NAME': 'v0.9.2-pre.3'},
        ),
        '0.9.2-pre.3',
      );
      expect(
        setup.appVersionOf(
          pubspecVersion: '0.9.1',
          environment: {'GITHUB_REF_NAME': 'dev'},
        ),
        '0.9.1',
      );
      expect(setup.appVersionOf(pubspecVersion: '0.9.1'), '0.9.1');
    });

    test('the build carries both versions as defines', () {
      expect(
        setup.createBuildDefines(appVersion: '0.9.1', coreVersion: 'v1.19.32'),
        [
          '--dart-define=APP_VERSION=0.9.1',
          '--dart-define=CORE_VERSION=v1.19.32',
        ],
      );
      expect(setup.createBuildDefines(appVersion: '0.9.1', coreVersion: ''), [
        '--dart-define=APP_VERSION=0.9.1',
      ]);
    });

    test('renders the Inno Setup script from the packaging config', () {
      const template =
          'AppId={{APP_ID}}\nAppVersion={{APP_VERSION}}\n{{LANGUAGES}}\n'
          'Arch={{ARCH}}\nFlags: {{RUN_FLAGS}} nowait';
      final script = setup.renderInnoSetup(
        template,
        config: {
          'app_id': 'ABC',
          'display_name': 'Portal',
          'publisher': 'pluralplay',
          'locales': [
            {'lang': 'ru'},
            {'lang': 'en'},
            {'lang': 'zh'},
          ],
          'privileges_required': 'admin',
          'setup_icon_file': r'windows\runner\resources\app_icon.ico',
        },
        version: '0.9.1',
        arch: 'amd64',
        sourceDir: r'C:\build',
        outputDir: r'C:\dist',
        outputBaseName: 'Portal-windows-amd64-setup',
        rootDir: r'C:\repo',
      );
      expect(script, contains('AppId=ABC'));
      expect(script, contains('AppVersion=0.9.1'));
      expect(script, contains('Name: "russian"'));
      expect(script, contains('Name: "english"'));
      expect(script, contains('Name: "chineseSimplified"'));
      expect(
        script,
        contains(
          p.join(
            r'C:\repo',
            'windows',
            'packaging',
            'exe',
            'ChineseSimplified.isl',
          ),
        ),
      );
      expect(script, contains('Arch=x64compatible'));
      expect(script, contains('Flags: runascurrentuser nowait'));
      expect(script, isNot(contains('{{')));
    });

    test('the Windows installer offers Chinese after Russian', () {
      final langs = RegExp(r'- lang: (\w+)')
          .allMatches(
            File('windows/packaging/exe/make_config.yaml').readAsStringSync(),
          )
          .map((match) => match[1])
          .toList();

      expect(langs.first, 'ru');
      expect(langs, contains('zh'));
      expect(
        File(
          'windows/packaging/exe/ChineseSimplified.isl',
        ).readAsBytesSync().take(3),
        [0xEF, 0xBB, 0xBF],
      );
    });

    test('every installer language has every custom message', () {
      final script = File(
        'windows/packaging/exe/inno_setup.iss',
      ).readAsStringSync();
      Set<String> namesOf(String language) => RegExp(
        '^$language\\.(\\w+)=',
        multiLine: true,
      ).allMatches(script).map((match) => match[1]!).toSet();

      final english = namesOf('english');
      expect(english, isNotEmpty);
      expect(namesOf('russian'), english);
      expect(namesOf('chineseSimplified'), english);
    });

    test('the installer clears a stale proxy once it has killed the app', () {
      final script = File(
        'windows/packaging/exe/inno_setup.iss',
      ).readAsStringSync();

      expect(
        script,
        contains("ExecAsOriginalUser(AppPath, '--clear-stale-proxy'"),
      );
      expect(
        script,
        matches(RegExp(r'ssPostInstall then\s+begin[^;]+;\s+ClearStaleProxy;')),
      );
      expect(
        script,
        matches(
          RegExp(r'usUninstall:\s+begin\s+ShutDownApp;\s+ClearStaleProxy;'),
        ),
      );
      expect(
        script,
        matches(
          RegExp(r'ShutDownApp;[\s\S]*?ClearStaleProxyBeforeInstall;\s+Result'),
        ),
        reason: 'an aborted install must not leave the proxy on a dead port',
      );
      expect(
        script,
        contains('Source: "{{CLEAR_PROXY_SCRIPT}}"; Flags: dontcopy'),
      );
      expect(
        script,
        contains("ExtractTemporaryFile('clear_stale_proxy.ps1');"),
      );
      expect(
        File('windows/packaging/exe/clear_stale_proxy.ps1').readAsStringSync(),
        contains(r"'^127\.0\.0\.1:(\d{1,5})$'"),
      );
    });

    test(
      'the installer takes over the previous FlClashX registration in place',
      () {
        final script = File(
          'windows/packaging/exe/inno_setup.iss',
        ).readAsStringSync();

        expect(
          script,
          contains(r'Uninstall\728B3532-C74B-4870-9068-BE70FE12A3E6_is1'),
        );
        expect(script, contains("(Pos('FlClashX', Name) = 1)"));
        expect(script, contains('WizardForm.DirEdit.Text := LegacyDir;'));
        expect(
          script,
          matches(
            RegExp(
              r'ClearStaleProxy;\s+NoteHelperPayload;\s+RetireLegacyInstall;',
            ),
          ),
        );
        expect(script, isNot(contains('Exec(Uninstaller')));
      },
    );

    test('the install names the Helper the payload and the runtime ship', () {
      final buildConfig = File('build_config.yaml').readAsStringSync();
      final rust = File(
        p.join('services', 'helper', 'src', 'service', 'identity.rs'),
      ).readAsStringSync();
      final runtime = File(
        p.join('lib', 'common', 'desktop_channel.dart'),
      ).readAsStringSync();
      const stable = 'PortalHelperService';
      const pre = 'PortalPreHelperService';

      expect(setup.stableDesktop.helper, stable);
      expect(setup.preDesktop.helper, pre);
      expect(buildConfig, contains('helper_name: $stable'));
      expect(rust, contains('const STABLE_HELPER: &str = "$stable";'));
      expect(rust, contains('const PRE_HELPER: &str = "$pre";'));
      expect(runtime, contains("pre ? '$pre' : '$stable'"));
      expect(
        File('setup.dart').readAsStringSync(),
        contains("helper: '$stable'"),
        reason: 'the builder names the same Helper the payload ships',
      );
    });

    test('the installer logs whether the payload carries its Helper', () {
      final script = File(
        'windows/packaging/exe/inno_setup.iss',
      ).readAsStringSync();

      expect(
        script,
        contains(
          "Helper := AddBackslash(ExpandConstant('{app}')) + HelperService + '.exe';",
        ),
        reason: 'the check names the binary the service is registered as',
      );
      expect(script, contains("Log('Helper payload: ' + Helper)"));
      expect(script, matches(RegExp(r'ClearStaleProxy;\s+NoteHelperPayload;')));
    });

    test('the installer keeps a legacy install restorable, not deleted', () {
      final script = File(
        'windows/packaging/exe/inno_setup.iss',
      ).readAsStringSync();

      expect(
        script,
        isNot(contains('DeleteFile(')),
        reason: 'a failed upgrade must leave the previous install intact',
      );
      expect(script, contains("LegacyVault = 'legacy-uninstaller'"));
      expect(script, contains("RestoreNote = 'RESTORE.txt'"));
      expect(script, matches(RegExp(r'not PreserveFile\(Uninstaller\)')));
      expect(
        script,
        contains(
          'if not RegDeleteKeyIncludingSubkeys(LegacyRoot, LegacyUninstallKey) then',
        ),
        reason: 'the retired entry must not uninstall the new files',
      );
      expect(
        script.indexOf('PreserveFile(Uninstaller) or'),
        lessThan(script.indexOf('RegDeleteKeyIncludingSubkeys(')),
        reason: 'the files are safe before the entry naming them goes',
      );
      expect(
        script,
        contains(
          "not PreserveFile(AddBackslash(LegacyDir) + LegacyHelperService + '.exe')",
        ),
        reason: 'the previous Helper is moved aside, not deleted',
      );
      expect(script, isNot(contains('Exec(Uninstaller')));
    });

    test('installed same-AppId upgrade snapshots before payload writes', () {
      final script = File(
        'windows/packaging/exe/inno_setup.iss',
      ).readAsStringSync();
      expect(script, contains('UninstallLogMode=new'));
      expect(script, contains('SnapshotInstalledVersion'));
      expect(script, contains(r'Uninstall\{{APP_ID}}_is1'));
      expect(
        script,
        matches(
          RegExp(
            r'function PrepareToInstall[\s\S]*?SnapshotInstalledVersion[\s\S]*?Result :=',
            multiLine: true,
          ),
        ),
      );
      expect(
        script,
        contains('Source: "{{UPGRADE_SNAPSHOT_SCRIPT}}"; Flags: dontcopy'),
      );
      expect(
        script,
        matches(RegExp(r'''-PreviousServiceName "' \+\s+PreviousHelperService''')),
      );
      expect(script, contains('if ResultCode <> 0 then'));
      expect(script, contains('The installed Helper did not stop; no files have been replaced.'));
      final snapshot = File(
        'windows/packaging/exe/upgrade_snapshot.ps1',
      ).readAsStringSync();
      expect(snapshot, contains('Get-FileHash -LiteralPath'));
      expect(snapshot, contains(r'$regExe export $uninstallPath'));
      expect(snapshot, contains(r'sc.exe queryex $ServiceName'));
      expect(snapshot, contains('COMPLETE.txt'));
      expect(snapshot, contains(r"'^unins[0-9]+\.(exe|dat|msg)$'"));
      expect(script, contains('not InstallSucceeded'));
      expect(
        File('windows/packaging/exe/restore_snapshot.ps1').readAsStringSync(),
        contains(r'Move-Item -LiteralPath $source -Destination $replaced'),
      );
    });

    test('packaged pre executable selects the pre Helper', () {
      expect(
        channel.isPreExecutable(r'C:\Program Files\Portal Pre\PortalPre.exe'),
        isTrue,
      );
      expect(channel.isPreExecutable('/opt/PortalPre/PortalPre'), isTrue);
      expect(
        channel.helperServiceFor(pre: channel.isPreExecutable('PortalPre.exe')),
        setup.preDesktop.helper,
      );
      expect(channel.isPreExecutable('Portal.exe'), isFalse);
    });

    test('legacy retirement fails closed with a full registry export', () {
      final script = File(
        'windows/packaging/exe/inno_setup.iss',
      ).readAsStringSync();
      expect(script, contains('ExportLegacyUninstallKey'));
      expect(
        script,
        contains(
          'RegDeleteKeyIncludingSubkeys(LegacyRoot, LegacyUninstallKey)',
        ),
      );
      expect(script, contains('if not PreserveFile('));
      expect(script, contains('Result := SaveStringToFile('));
    });

    group('a Windows or Linux pre-release', () {
      final template = File(
        'windows/packaging/exe/inno_setup.iss',
      ).readAsStringSync();
      final config = {
        'app_id': 'D915C0D1-2F5B-4676-97D5-6D55F3EF45A4',
        'display_name': 'Portal',
        'executable_name': 'Portal.exe',
      };

      String render(setup.DesktopIdentity identity) => setup.renderInnoSetup(
        template,
        config: config,
        version: '0.5.1',
        arch: 'amd64',
        sourceDir: r'C:\build',
        outputDir: r'C:\dist',
        outputBaseName: 'Portal-windows-amd64-setup',
        rootDir: r'C:\repo',
        identity: identity,
      );

      test('installs under its own id, name, Helper and data', () {
        final pre = render(setup.preDesktop);
        expect(pre, isNot(contains('D915C0D1-2F5B-4676-97D5-6D55F3EF45A4')));
        expect(pre, contains(r'DefaultDirName={autopf}\Portal Pre'));
        expect(pre, contains("HelperService = 'PortalPreHelperService';"));
        expect(pre, contains("PreviousHelperService = 'FlClashXPreHelperService';"));
        expect(pre, contains('AdoptLegacy = False;'));
        expect(pre, contains("KillProcess('PortalPre.exe');"));
        expect(pre, contains('-ExecutableName "PortalPre.exe"'));
        expect(pre, contains(r'{userappdata}\PortalPre'));
        expect(
          RegExp(r'\{\{([A-Z_]+)\}\}').allMatches(pre).map((m) => m[1]),
          everyElement('NAME'),
        );
      });

      test('leaves the stable installer as it was', () {
        final stable = render(setup.stableDesktop);
        expect(stable, contains('AppId=D915C0D1-2F5B-4676-97D5-6D55F3EF45A4'));
        expect(stable, contains(r'DefaultDirName={autopf}\Portal'));
        expect(stable, contains("HelperService = 'PortalHelperService';"));
        expect(stable, contains("PreviousHelperService = 'FlClashXHelperService';"));
        expect(stable, contains('AdoptLegacy = True;'));
        expect(stable, contains("KillProcess('Portal.exe');"));
        expect(stable, contains('-ExecutableName "Portal.exe"'));
        expect(stable, contains(r"{userappdata}\Portal')"));
      });

      test('keeps the Helper demand-start after installer upgrades', () {
        expect(
          template,
          contains(
            "if InstallSucceeded then\n    RunHidden('sc.exe', 'config \"' + HelperService + '\" start= demand')",
          ),
        );
      });

      test('does not relaunch the Helper after setup unless the app starts', () {
        expect(template, contains("if not InstallSucceeded then\n    RunHidden('sc.exe', 'start \"' + HelperService + '\"');"));
        expect(template, matches(RegExp(r'InstallSucceeded := True;\s+ReleaseHelper;')));
      });

      test('restores the original startup mode if setup aborts', () {
        expect(template, contains("RegQueryDWordValue(HKEY_LOCAL_MACHINE,\n      'SYSTEM\\CurrentControlSet\\Services\\' + HelperService, 'Start', HelperStartMode)"));
        expect(template, contains('else if HelperStartMode = 2 then'));
      });

      test('stops only the Core started from its own install', () {
        expect(template, isNot(contains("KillProcess('FlClashCore.exe')")));
        expect(template, matches(RegExp(r'KillCore;\s+Sleep\(1000\);')));
        expect(template, contains(r'$_.Path.StartsWith('));
      });

      test('packages for Linux under its own names', () {
        final linuxConfig = {
          'display_name': 'Portal',
          'startup_wm_class': 'io.portal.xfc',
          'maintainer': {'name': 'pluralplay', 'email': 'x@example.com'},
          'postuninstall_scripts': [
            'rm -f /etc/systemd/system/flclashx-helper.service',
          ],
        };
        final control = setup.debControlOf(
          linuxConfig,
          setup.preDesktop,
          version: '0.5.1',
          arch: 'amd64',
        );
        expect(control, contains('Package: flclashx-pre'));
        expect(control, contains('Description: Portal Pre'));
        final spec = setup.rpmSpecOf(
          linuxConfig,
          setup.preDesktop,
          version: '0.5.1',
        );
        expect(spec, contains('Name: flclashx-pre'));
        expect(spec, contains('/opt/PortalPre/*'));
        expect(
          spec,
          contains('/usr/share/applications/io.portal.xfc.pre.desktop'),
        );
        expect(spec, contains('apps/PortalPre.png'));
        expect(spec, contains('flclashx-pre-helper.service'));
        expect(spec, isNot(contains('/flclashx-helper.service')));
        final entry = setup.desktopEntry(
          linuxConfig,
          exec: setup.linuxExecOf(setup.preDesktop),
          identity: setup.preDesktop,
        );
        expect(entry, contains('Name=Portal Pre'));
        expect(entry, contains('Exec=/opt/PortalPre/PortalPre %u'));
        expect(entry, contains('Icon=PortalPre'));
        expect(entry, contains('StartupWMClass=io.portal.xfc.pre'));
        expect(
          setup.debControlOf(
            linuxConfig,
            setup.stableDesktop,
            version: '0.5.1',
            arch: 'amd64',
          ),
          contains('Package: flclashx\n'),
        );
        expect(
          setup.desktopEntry(linuxConfig, exec: '/opt/Portal/Portal'),
          allOf(
            contains('Icon=Portal\n'),
            contains('StartupWMClass=io.portal.xfc\n'),
          ),
        );
      });

      test(
        'gives a hyphenated version a parseable rpm Version and a Release',
        () {
          final spec = setup.rpmSpecOf(
            {'display_name': 'Portal'},
            setup.stableDesktop,
            version: '0.5.3-portal-duo',
          );

          expect(spec, contains('Version: 0.5.3\n'));
          expect(spec, contains('Release: portal-duo.1\n'));
          expect(spec, isNot(contains('-portal-duo')));
        },
      );

      test('renames the app and Helper in the staged bundle only for pre', () {
        final dir = scratchTempDir('channel_bundle');
        addTearDown(() => trashDir(dir));
        for (final name in ['Portal.exe', 'PortalHelperService.exe']) {
          File('${dir.path}/$name').writeAsStringSync('x');
        }
        setup.renameForChannel(dir.path, setup.stableDesktop, ext: '.exe');
        expect(File('${dir.path}/Portal.exe').existsSync(), isTrue);
        setup.renameForChannel(dir.path, setup.preDesktop, ext: '.exe');
        expect(File('${dir.path}/PortalPre.exe').existsSync(), isTrue);
        expect(
          File('${dir.path}/PortalPreHelperService.exe').existsSync(),
          isTrue,
        );
        expect(File('${dir.path}/Portal.exe').existsSync(), isFalse);
      });

      test('refuses a payload whose Helper is not the one it names', () {
        final dir = scratchTempDir('helper_payload');
        addTearDown(() => trashDir(dir));

        expect(
          setup.helperExecutable(setup.stableDesktop),
          'PortalHelperService.exe',
        );
        expect(
          setup.helperExecutable(setup.preDesktop),
          'PortalPreHelperService.exe',
        );
        expect(setup.helperNameOfBuildConfig('helper_name: X\n'), 'X');
        expect(setup.helperNameOfBuildConfig('tags: with_gvisor\n'), '');

        expect(
          () => setup.requireHelperPayload(
            bundleDir: dir.path,
            identity: setup.stableDesktop,
            buildHelperName: setup.stableDesktop.helper,
          ),
          throwsA(isA<ProcessException>()),
          reason:
              'a bundle without the Helper names a service that never starts',
        );
        File('${dir.path}/PortalHelperService.exe').writeAsStringSync('x');
        setup.requireHelperPayload(
          bundleDir: dir.path,
          identity: setup.stableDesktop,
          buildHelperName: setup.stableDesktop.helper,
        );
        expect(
          () => setup.requireHelperPayload(
            bundleDir: dir.path,
            identity: setup.stableDesktop,
            buildHelperName: 'FlClashXHelperService',
          ),
          throwsA(isA<ProcessException>()),
          reason: 'build_config.yaml and the installer must name one Helper',
        );
      });

      test('checks the Windows bundle before Inno Setup runs', () {
        final source = File('setup.dart').readAsStringSync();
        final start = source.indexOf('Future<void> _packageWindows(');
        final end = source.indexOf('String _innoSetupCompiler(', start);
        final windows = source.substring(start, end);

        expect(start, isNonNegative);
        expect(end, greaterThan(start));
        expect(windows.indexOf('requireHelperPayload('), isNonNegative);
        expect(
          windows.indexOf('requireHelperPayload('),
          lessThan(windows.indexOf('renderInnoSetup(')),
        );
      });

      test('refuses a pre build the channel never reached', () {
        final dir = scratchTempDir('channel_marker');
        addTearDown(() => trashDir(dir));
        final binary = File('${dir.path}/Portal.exe')
          ..writeAsBytesSync([0, ...setup.utf16le('clashx.pre'), 0]);
        setup.requireChannelMarker(binary.path, setup.utf16le('clashx.pre'));
        binary.writeAsBytesSync(setup.utf16le('clashx'));
        expect(
          () => setup.requireChannelMarker(
            binary.path,
            setup.utf16le('clashx.pre'),
          ),
          throwsA(isA<ProcessException>()),
        );
        expect(setup.desktopBuildEnvironment('pre'), {
          'FLCLASHX_CHANNEL': 'pre',
        });
        expect(setup.desktopIdentityOf('stable'), same(setup.stableDesktop));
        expect(setup.desktopIdentityOf('dev'), same(setup.stableDesktop));
      });
    });

    test('bundles the AppIndicator libraries the tray links', () {
      const ldd = '''
\tlinux-vdso.so.1 (0x00007ffd)
\tlibflutter_linux_gtk.so => /opt/bundle/lib/libflutter_linux_gtk.so (0x7f)
\tlibayatana-appindicator3.so.1 => /lib/x86_64-linux-gnu/libayatana-appindicator3.so.1 (0x7f)
\tlibgtk-3.so.0 => /lib/x86_64-linux-gnu/libgtk-3.so.0 (0x7f)
\tlibayatana-indicator3.so.7 => /lib/x86_64-linux-gnu/libayatana-indicator3.so.7 (0x7f)
\tlibayatana-ido3-0.4.so.0 => /lib/x86_64-linux-gnu/libayatana-ido3-0.4.so.0 (0x7f)
\tlibdbusmenu-gtk3.so.4 => /lib/x86_64-linux-gnu/libdbusmenu-gtk3.so.4 (0x7f)
\tlibdbusmenu-glib.so.4 => /lib/x86_64-linux-gnu/libdbusmenu-glib.so.4 (0x7f)
''';

      expect(setup.appIndicatorLibraries(ldd), [
        '/lib/x86_64-linux-gnu/libayatana-appindicator3.so.1',
        '/lib/x86_64-linux-gnu/libayatana-indicator3.so.7',
        '/lib/x86_64-linux-gnu/libayatana-ido3-0.4.so.0',
        '/lib/x86_64-linux-gnu/libdbusmenu-gtk3.so.4',
        '/lib/x86_64-linux-gnu/libdbusmenu-glib.so.4',
      ]);
    });

    test('downloads the appimagetool build matching the host', () {
      expect(setup.appImageToolArch('arm64'), 'aarch64');
      expect(setup.appImageToolArch('amd64'), 'x86_64');
      expect(setup.appImageEnvArch('arm64'), 'arm_aarch64');
      expect(setup.appImageEnvArch('amd64'), 'x86_64');
    });
  });
}

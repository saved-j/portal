import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'helpers/scratch_temp.dart';

Future<String> _firstReadableHklmUninstallSubkey() async {
  final result = await Process.run('reg.exe', [
    'query',
    r'HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall',
  ]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  final lines = '${result.stdout}'
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where(
        (line) => line.startsWith(
          r'HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Uninstall\',
        ),
      )
      .toList();
  expect(lines, isNotEmpty);
  return lines.first.substring(r'HKEY_LOCAL_MACHINE\'.length);
}

void main() {
  group('Windows upgrade snapshot and rollback', () {
    test(
      'Inno Setup strips trailing backslashes from InstallLocation before quoting -Source',
      () {
        final script = File(
          'windows/packaging/exe/inno_setup.iss',
        ).readAsStringSync();

        expect(
          script,
          matches(
            RegExp(
              r"RegQueryStringValue\(HKEY_LOCAL_MACHINE,\s*InstalledUninstallKey,\s*'InstallLocation',\s*InstalledDir\)[\s\S]*?"
              r'InstalledDir\s*:=\s*RemoveBackslashUnlessRoot\(InstalledDir\);',
            ),
          ),
          reason:
              'Inno Setup stores InstallLocation with a trailing backslash, which escapes the closing quote in powershell.exe -File arguments unless removed',
        );
        expect(
          script,
          contains(r"Copy(InstalledDir, Length(InstalledDir), 1) = '\'"),
          reason:
              'drive-root InstallLocation paths that keep a trailing backslash must fail closed before invoking powershell.exe',
        );
      },
    );

    group('PowerShell snapshot execution', () {
      late Directory root;

      setUp(() => root = scratchTempDir('upgrade_snapshot'));
      tearDown(() => trashDir(root));

      test(
        'snapshots a same-AppId HKLM installation with spaces and trailing backslash in Source',
        () async {
          final uninstallKey = await _firstReadableHklmUninstallSubkey();
          final installDir = Directory(
            p.join(root.path, 'Program Files', 'Portal'),
          )..createSync(recursive: true);
          final nestedDir = Directory(
            p.join(installDir.path, 'data', 'flutter_assets'),
          )..createSync(recursive: true);

          File(p.join(installDir.path, 'Portal.exe')).writeAsStringSync('app');
          File(p.join(nestedDir.path, 'asset.txt')).writeAsStringSync('asset');
          File(
            p.join(installDir.path, 'unins000.exe'),
          ).writeAsStringSync('old-unins-exe');
          File(
            p.join(installDir.path, 'unins000.dat'),
          ).writeAsStringSync('old-unins-dat');

          final vaultPath = p.join(root.path, 'vault-same-appid');
          final snapshotScript = p.normalize(
            File('windows/packaging/exe/upgrade_snapshot.ps1').absolute.path,
          );
          final restoreScript = p.normalize(
            File('windows/packaging/exe/restore_snapshot.ps1').absolute.path,
          );

          final result = await Process.run('powershell.exe', [
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            snapshotScript,
            '-Source',
            '${p.normalize(installDir.absolute.path)}\\',
            '-Vault',
            p.normalize(Directory(vaultPath).absolute.path),
            '-UninstallKey',
            uninstallKey,
            '-LegacyKey',
            r'Software\PortalNonExistentLegacy_Test',
            '-ServiceName',
            'EventLog',
            '-LegacyServiceName',
            'PortalNonExistentLegacySvc_Test',
            '-RestoreScript',
            restoreScript,
          ]);

          final errorFile = File(p.join(vaultPath, 'ERROR.txt'));
          final errorText = errorFile.existsSync()
              ? errorFile.readAsStringSync()
              : '';
          expect(
            result.exitCode,
            0,
            reason:
                'stdout: ${result.stdout}\nstderr: ${result.stderr}\nERROR.txt: $errorText',
          );

          final complete = File(p.join(vaultPath, 'COMPLETE.txt'));
          expect(complete.existsSync(), isTrue);
          final completeLines = complete.readAsLinesSync();
          expect(
            completeLines,
            contains('Source=${p.normalize(installDir.absolute.path)}'),
          );
          expect(completeLines, contains('Files=4'));
          expect(completeLines, contains('UninstallKey=HKLM\\$uninstallKey'));
          expect(completeLines, contains('Service=EventLog'));

          expect(File(p.join(vaultPath, 'uninstall.reg')).lengthSync(), greaterThan(0));
          expect(File(p.join(vaultPath, 'service.reg')).lengthSync(), greaterThan(0));
          expect(File(p.join(vaultPath, 'service-config.txt')).lengthSync(), greaterThan(0));
          expect(File(p.join(vaultPath, 'service-state.txt')).lengthSync(), greaterThan(0));
          expect(File(p.join(vaultPath, 'restore_snapshot.ps1')).existsSync(), isTrue);

          expect(
            File(p.join(installDir.path, 'unins000.exe')).existsSync(),
            isFalse,
            reason: 'previous uninstaller must be retired into the vault',
          );
          expect(
            File(
              p.join(vaultPath, 'retired-uninstaller', 'unins000.exe'),
            ).readAsStringSync(),
            'old-unins-exe',
          );
          expect(
            File(p.join(vaultPath, 'files', 'Portal.exe')).readAsStringSync(),
            'app',
          );
        },
        skip: !Platform.isWindows,
      );

      test(
        'falls back to legacy HKCU registration and restores files plus registry cleanly',
        () async {
          final uniqueId = DateTime.now().microsecondsSinceEpoch;
          final legacySubkey = 'Software\\PortalSnapshotTest_$uniqueId';
          final hkcuPath = 'HKCU\\$legacySubkey';

          addTearDown(() async {
            await Process.run('reg.exe', ['delete', hkcuPath, '/f']);
          });

          final addReg = await Process.run('reg.exe', [
            'add',
            hkcuPath,
            '/v',
            'DisplayVersion',
            '/t',
            'REG_SZ',
            '/d',
            '0.4.9',
            '/f',
          ]);
          expect(addReg.exitCode, 0, reason: '${addReg.stderr}');

          final installDir = Directory(
            p.join(root.path, 'Legacy Install', 'FlClashX'),
          )..createSync(recursive: true);
          File(
            p.join(installDir.path, 'FlClashX.exe'),
          ).writeAsStringSync('legacy-binary-v1');
          File(
            p.join(installDir.path, 'config.json'),
          ).writeAsStringSync('{"v":1}');

          final vaultPath = p.normalize(
            Directory(p.join(root.path, 'vault-legacy')).absolute.path,
          );
          final normalizedSource = p.normalize(installDir.absolute.path);
          final snapshotScript = p.normalize(
            File('windows/packaging/exe/upgrade_snapshot.ps1').absolute.path,
          );
          final restoreScript = p.normalize(
            File('windows/packaging/exe/restore_snapshot.ps1').absolute.path,
          );

          final snapResult = await Process.run('powershell.exe', [
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            snapshotScript,
            '-Source',
            normalizedSource,
            '-Vault',
            vaultPath,
            '-UninstallKey',
            'Software\\PortalMissingSameAppId_$uniqueId',
            '-LegacyKey',
            legacySubkey,
            '-ServiceName',
            'PortalMissingSvc_$uniqueId',
            '-LegacyServiceName',
            'PortalMissingLegacySvc_$uniqueId',
            '-RestoreScript',
            restoreScript,
          ]);

          final errorFile = File(p.join(vaultPath, 'ERROR.txt'));
          expect(
            snapResult.exitCode,
            0,
            reason:
                'stderr: ${snapResult.stderr}\nERROR.txt: ${errorFile.existsSync() ? errorFile.readAsStringSync() : ""}',
          );

          // Simulate a partial failed upgrade that mutated files, wrote a new
          // registry value, and even had a trailing backslash in COMPLETE.txt.
          File(
            p.join(installDir.path, 'FlClashX.exe'),
          ).writeAsStringSync('corrupted-half-upgrade');
          File(
            p.join(installDir.path, 'partial_new.dll'),
          ).writeAsStringSync('new-file');
          await Process.run('reg.exe', [
            'add',
            hkcuPath,
            '/v',
            'DisplayVersion',
            '/t',
            'REG_SZ',
            '/d',
            '0.7.84-broken',
            '/f',
          ]);
          await Process.run('reg.exe', [
            'add',
            hkcuPath,
            '/v',
            'ExtraBrokenValue',
            '/t',
            'REG_SZ',
            '/d',
            'remove-me',
            '/f',
          ]);

          final completeFile = File(p.join(vaultPath, 'COMPLETE.txt'));
          completeFile.writeAsStringSync(
            completeFile.readAsStringSync().replaceFirst(
              'Source=$normalizedSource',
              'Source=$normalizedSource\\',
            ),
          );

          final restoreResult = await Process.run('powershell.exe', [
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            p.join(vaultPath, 'restore_snapshot.ps1'),
            '-Vault',
            vaultPath,
          ]);
          expect(
            restoreResult.exitCode,
            0,
            reason:
                'stdout: ${restoreResult.stdout}\nstderr: ${restoreResult.stderr}',
          );

          expect(File(p.join(vaultPath, 'RESTORED.txt')).existsSync(), isTrue);
          expect(
            File(p.join(vaultPath, 'replaced-uninstall.reg')).existsSync(),
            isTrue,
          );
          expect(
            File(p.join(installDir.path, 'FlClashX.exe')).readAsStringSync(),
            'legacy-binary-v1',
          );
          expect(
            File(p.join(installDir.path, 'partial_new.dll')).existsSync(),
            isFalse,
          );

          final siblings = installDir.parent
              .listSync()
              .whereType<Directory>()
              .where(
                (dir) => p
                    .basename(dir.path)
                    .startsWith('FlClashX.failed-upgrade-'),
              )
              .toList();
          expect(
            siblings,
            hasLength(1),
            reason:
                'failed upgrade directory must be moved beside Source, not inside it',
          );

          final queryRestored = await Process.run('reg.exe', ['query', hkcuPath]);
          expect(queryRestored.exitCode, 0);
          expect('${queryRestored.stdout}', contains('0.4.9'));
          expect('${queryRestored.stdout}', isNot(contains('ExtraBrokenValue')));
        },
        skip: !Platform.isWindows,
      );

      test(
        'fails closed without COMPLETE.txt when registered HKLM installation lacks expected Helper service',
        () async {
          final uninstallKey = await _firstReadableHklmUninstallSubkey();
          final installDir = Directory(p.join(root.path, 'BrokenPortal'))
            ..createSync(recursive: true);
          File(
            p.join(installDir.path, 'unins000.exe'),
          ).writeAsStringSync('keep-me');

          final vaultPath = p.normalize(
            Directory(p.join(root.path, 'vault-missing-svc')).absolute.path,
          );
          final result = await Process.run('powershell.exe', [
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            p.normalize(
              File('windows/packaging/exe/upgrade_snapshot.ps1').absolute.path,
            ),
            '-Source',
            p.normalize(installDir.absolute.path),
            '-Vault',
            vaultPath,
            '-UninstallKey',
            uninstallKey,
            '-LegacyKey',
            r'Software\PortalMissingLegacy_Test',
            '-ServiceName',
            'PortalMissingExpectedHelperService_Test',
            '-LegacyServiceName',
            'PortalMissingLegacyHelperService_Test',
            '-RestoreScript',
            p.normalize(
              File('windows/packaging/exe/restore_snapshot.ps1').absolute.path,
            ),
          ]);

          expect(result.exitCode, isNot(0));
          expect(File(p.join(vaultPath, 'COMPLETE.txt')).existsSync(), isFalse);
          expect(
            File(p.join(vaultPath, 'ERROR.txt')).readAsStringSync(),
            contains('Registered Portal installation has no expected Helper service'),
          );
          expect(
            File(p.join(installDir.path, 'unins000.exe')).existsSync(),
            isTrue,
          );

          final preExistingVault = Directory(p.join(root.path, 'existing-vault'))
            ..createSync(recursive: true);
          final existingResult = await Process.run('powershell.exe', [
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            p.normalize(
              File('windows/packaging/exe/upgrade_snapshot.ps1').absolute.path,
            ),
            '-Source',
            p.normalize(installDir.absolute.path),
            '-Vault',
            p.normalize(preExistingVault.absolute.path),
            '-UninstallKey',
            uninstallKey,
            '-LegacyKey',
            r'Software\PortalMissingLegacy_Test',
            '-ServiceName',
            'EventLog',
            '-LegacyServiceName',
            'PortalMissingLegacyHelperService_Test',
            '-RestoreScript',
            p.normalize(
              File('windows/packaging/exe/restore_snapshot.ps1').absolute.path,
            ),
          ]);
          expect(existingResult.exitCode, isNot(0));
          expect(
            File(p.join(preExistingVault.path, 'ERROR.txt')).existsSync(),
            isFalse,
            reason: 'must never overwrite or write ERROR.txt into an existing vault',
          );
        },
        skip: !Platform.isWindows,
      );
    });
  });

  group('reversible Windows legacy cleanup, ACL and updater contracts', () {
    String read(String path) => File(path).readAsStringSync();
    final script = read('windows/packaging/exe/inno_setup.iss');
    final snapshot = read('windows/packaging/exe/upgrade_snapshot.ps1');
    final restore = read('windows/packaging/exe/restore_snapshot.ps1');

    test('no process is stopped by a global image name', () {
      expect(script, isNot(contains('taskkill')));
      expect(script, isNot(contains('/im ')));
      expect(
        script,
        matches(
          RegExp(
            r'function StopOwnedProcess\(const ImageName, Dir: String\): Boolean;[\s\S]*?'
            r'\$_\.Path\.StartsWith\(\$dir, \[StringComparison\]::OrdinalIgnoreCase\)[\s\S]*?'
            r'Stop-Process -Force',
          ),
        ),
        reason: 'only a process whose executable is inside the install directory may be stopped',
      );
      expect(
        script,
        matches(
          RegExp(
            r'procedure KillProcess\(const Name: String\);\s*begin\s+'
            r"StopOwnedProcess\(Name, ExpandConstant\('\{app\}'\)\);\s*end;",
          ),
        ),
        reason: 'the app and its Helper are stopped only from {app}',
      );
      expect(
        script,
        contains("StopOwnedProcess(LegacyHelperService + '.exe', LegacyDir);"),
        reason: 'the legacy Helper is stopped only from LegacyDir',
      );
    });

    test('a service is touched only when its ImagePath is inside the install directory', () {
      expect(
        script,
        matches(
          RegExp(
            r"RegQueryStringValue\(HKEY_LOCAL_MACHINE, 'SYSTEM\\CurrentControlSet\\Services\\' \+ Name, 'ImagePath', Value\)",
          ),
        ),
      );
      expect(
        script,
        matches(
          RegExp(
            r'function ServiceOwnedBy\(const Name, Dir: String\): Boolean;[\s\S]*?'
            r'ImagePath := ServiceImagePath\(Name\);[\s\S]*?'
            r'Pos\(Lowercase\(AddBackslash\(Dir\)\), Lowercase\(ImagePath\)\) > 0',
          ),
        ),
      );
      expect(
        script,
        contains("if ServiceOwnedBy(HelperService, ExpandConstant('{app}')) then"),
        reason: 'a foreign PortalHelperService from another directory must not be disabled or stopped',
      );
      expect(
        script,
        contains('if ServiceOwnedBy(LegacyHelperService, LegacyDir) then'),
      );
      expect(
        script,
        contains("ServiceOwnedBy(PreviousHelperService, ExpandConstant('{app}'))"),
      );
      expect(
        script,
        matches(
          RegExp(
            r"if ServiceOwnedBy\(HelperService, ExpandConstant\('\{app\}'\)\) and\s+not HelperHeld then",
          ),
        ),
        reason: 'an unrelated service sharing the name must not fail the upgrade',
      );
      expect(
        script,
        matches(
          RegExp(
            r"if ServiceOwnedBy\(HelperService, ExpandConstant\('\{app\}'\)\) and\s+not ServiceStopped\(HelperService\) then",
          ),
        ),
        reason: 'the install waits only for its own Helper',
      );
    });

    test('stopping the legacy Helper is idempotent by state and reports the code', () {
      expect(
        script,
        isNot(
          matches(
            RegExp(
              r'''if RunHidden\('net\.exe', 'stop "' \+ LegacyHelperService \+ '"'\) <> 0 then\s+'''
              r'''RaiseException\('Cannot stop the legacy Helper'\);''',
            ),
          ),
        ),
        reason: 'a non-zero net stop code is not proof the service is running',
      );
      expect(
        script,
        matches(
          RegExp(
            r'function StopOwnedService\(const Name: String; Attempts: Integer; var NetCode: Integer\): Boolean;[\s\S]*?'
            r'Result := ServiceStopped\(Name\);\s*if Result then\s+Exit;[\s\S]*?'
            r'''NetCode := RunHidden\('net\.exe', 'stop "' \+ Name \+ '"'\);[\s\S]*?'''
            r'for I := 1 to Attempts do[\s\S]*?Sleep\(500\);',
          ),
        ),
        reason: 'already stopped skips net stop; STOP_PENDING is waited for boundedly',
      );
      expect(script, contains('function ServiceStopped(const Name: String): Boolean;'));
      expect(
        script,
        contains("RunHidden('sc.exe', 'config \"' + LegacyHelperService + '\" start= disabled');"),
        reason: 'the legacy service is disabled before it is stopped or deleted',
      );
      expect(
        script,
        contains('if not StopOwnedService(LegacyHelperService, 30, NetCode) then'),
      );
      expect(
        script,
        matches(
          RegExp(
            r"RaiseException\('Cannot stop the legacy Helper \(service ' \+ LegacyHelperService \+[\s\S]*?IntToStr\(NetCode\)",
          ),
        ),
        reason: 'a failure names the service and the net stop exit code',
      );
      expect(
        script,
        contains("StopOwnedProcess('FlClashX.exe', LegacyDir);"),
        reason: 'the 0.4.x app is stopped only from LegacyDir before it is preserved',
      );
      expect(
        script,
        contains("PreserveFile(AddBackslash(LegacyDir) + 'FlClashX.exe')"),
        reason: 'the 0.4.x application binary is quarantined in the vault, never deleted',
      );
      expect(script, contains('function WaitServiceRemoved(const Name: String; Attempts: Integer): Boolean;'));
      expect(
        script,
        matches(
          RegExp(
            r'''DeleteCode := RunHidden\('sc\.exe', 'delete "' \+ LegacyHelperService \+ '"'\);[\s\S]*?'''
            r'if not WaitServiceRemoved\(LegacyHelperService, 30\) then[\s\S]*?'
            r"RaiseException\('Cannot retire the legacy Helper service[\s\S]*?IntToStr\(DeleteCode\)",
          ),
        ),
        reason: 'a pending delete is waited for and a failure is verified, not ignored',
      );
    });

    test('the snapshot writes a hash manifest and restore verifies it', () {
      expect(snapshot, contains('manifest.json'));
      expect(
        snapshot,
        matches(
          RegExp(r'path = \$relative; bytes = \$item\.Length; sha256 = \$hash'),
        ),
      );
      expect(
        snapshot.indexOf("Join-Path \$Vault 'manifest.json'"),
        lessThan(snapshot.indexOf("Join-Path \$Vault 'COMPLETE.txt'")),
        reason: 'COMPLETE.txt is written only after the manifest exists',
      );
      expect(restore, contains('manifest.json'));
      expect(restore, contains('ConvertFrom-Json'));
      expect(restore, contains('Snapshot file hash mismatch'));
      expect(restore, contains('Restored file hash mismatch'));
      for (final text in [snapshot, restore]) {
        expect(text, isNot(contains('Remove-Item')));
        expect(text, isNot(contains('rm -')));
        expect(text, isNot(contains('APPDATA')));
        expect(text, isNot(contains('profiles')));
      }
    });

    test('preserved files and the install tree stay open to the current user SID', () {
      for (final text in [snapshot, restore]) {
        expect(text, contains('function Grant-PortalUserAccess'));
        expect(text, contains('SetAccessRule'));
        expect(text, contains('FullControl'));
        expect(text, contains('Get-Acl'));
        expect(text, isNot(contains('S-1-1-0')), reason: 'never grant Everyone');
      }
      expect(snapshot, contains('function Resolve-PortalUserSid'));
      expect(snapshot, contains('Get-CimInstance Win32_Process'));
      expect(snapshot, contains("'explorer.exe'"));
      expect(snapshot, contains('WindowsIdentity]::GetCurrent().User.Value'));
      expect(snapshot, contains(r'^S-1-5-21-'));
      expect(snapshot, contains(r'UserSid=$UserSid'));
      expect(
        snapshot,
        contains(r'Grant-PortalUserAccess -Root $Vault -Sid $UserSid'),
      );
      expect(
        snapshot,
        contains(r'Grant-PortalUserAccess -Root $Source -Sid $UserSid'),
      );
      expect(restore, contains(r"values['UserSid']"));
      expect(
        restore,
        contains(r'Grant-PortalUserAccess -Root $source -Sid $UserSid'),
      );
      expect(
        restore,
        contains(r'Grant-PortalUserAccess -Root $Vault -Sid $UserSid'),
      );
    });
  });
}

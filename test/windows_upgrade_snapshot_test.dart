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

    test('restore retires the Helper before moving the failed installation', () {
      final restore = File('windows/packaging/exe/restore_snapshot.ps1').readAsStringSync();
      final verified = restore.indexOf('Snapshot file hash mismatch');
      final helperStop = restore.indexOf(r'sc.exe stop $currentHelper');
      final helperDelete = restore.indexOf(r'sc.exe delete $currentHelper');
      final move = restore.indexOf('Move-Item -LiteralPath \$source');
      expect(restore, contains('Get-CimInstance -ClassName Win32_Service'));
      expect(restore, contains(r'$currentHelper belongs to another installation'));
      expect(restore, contains(r'sc.exe create $currentHelper binPath='));
      expect(verified, greaterThanOrEqualTo(0));
      expect(helperStop, greaterThan(verified));
      expect(helperDelete, greaterThan(helperStop));
      expect(move, greaterThan(helperDelete));
    });

    group('PowerShell snapshot execution', () {
      late Directory root;

      setUp(() => root = scratchTempDir('upgrade_snapshot'));
      tearDown(() => trashDir(root));

      final shell = Platform.isWindows ? 'powershell.exe' : 'pwsh';
      final hasShell =
          Platform.isWindows ||
          (Platform.environment['PATH'] ?? '')
              .split(':')
              .any((dir) => File(p.join(dir, shell)).existsSync());
      for (final previous in [true, false]) {
        final target = previous ? 'the previous Helper' : 'no Helper';
        test('removes a running Helper before rollback to $target', () async {
          final source = Directory(p.join(root.path, 'Portal'))
            ..createSync(recursive: true);
          File(p.join(source.path, 'PortalHelperService.exe'))
              .writeAsStringSync('failed-upgrade-helper');
          final vault = Directory(p.join(root.path, 'vault'))
            ..createSync(recursive: true);
          Directory(p.join(vault.path, 'files')).createSync();
          File(p.join(vault.path, 'uninstall.reg')).writeAsStringSync('saved');
          final service = previous
              ? 'FlClashXHelperService'
              : 'PortalHelperService';
          if (previous) {
            File(p.join(vault.path, 'service.reg')).writeAsStringSync('saved');
          }
          File(p.join(vault.path, 'COMPLETE.txt')).writeAsStringSync(
            'Source=${source.absolute.path}\nService=$service\nServicePresent=$previous\n',
          );
          File(p.join(vault.path, 'manifest.json'))
              .writeAsStringSync('{"files":[]}');

          // A fake SCM holds the installation until the Helper has both
          // stopped and been removed. The Move-Item shim performs the real
          // rename, then interrupts the unrelated registry/ACL restore work.
          final harness = File(p.join(root.path, 'restore-harness.ps1'));
          harness.writeAsStringSync(r'''
param([string]$RestoreScript, [string]$Vault)
if (-not $env:windir) { $env:windir = $Vault }
$script:helperPresent = $true
$script:helperStatus = 'Running'
$script:actions = @()
function Get-Service {
  [CmdletBinding()]
  param([string]$Name)
  if ($Name -eq 'PortalHelperService' -and $script:helperPresent) {
    return [pscustomobject]@{ Status = $script:helperStatus }
  }
  return $null
}
function Get-CimInstance {
  [CmdletBinding()]
  param([string]$ClassName, [string]$Filter)
  return [pscustomobject]@{
    PathName = '"' + (Join-Path (Split-Path $Vault -Parent) 'Portal\PortalHelperService.exe') + '"'
  }
}
function sc.exe {
  param([string]$Action, [string]$Name)
  if ($Name -ne 'PortalHelperService') { return }
  $script:actions += $Action
  if ($Action -eq 'stop') { $script:helperStatus = 'Stopped' }
  if ($Action -eq 'delete' -and $script:helperStatus -eq 'Stopped') {
    $script:helperPresent = $false
  }
}
function Move-Item {
  [CmdletBinding()]
  param([string]$LiteralPath, [string]$Destination)
  if ($script:helperPresent) {
    throw [IO.IOException]::new('Helper still holds the install directory')
  }
  Microsoft.PowerShell.Management\Move-Item -LiteralPath $LiteralPath -Destination $Destination -ErrorAction Stop
  throw 'TEST_MOVE_SUCCEEDED'
}
try {
  . $RestoreScript -Vault $Vault
  throw 'Restore unexpectedly bypassed Move-Item'
} catch {
  if ($_.Exception.Message -ne 'TEST_MOVE_SUCCEEDED') { throw }
}
if (($script:actions -join ',') -ne 'config,stop,delete') {
  throw "Unexpected Helper actions: $($script:actions -join ',')"
}
if (Test-Path -LiteralPath (Join-Path $Vault 'RESTORED.txt')) {
  throw 'Restore unexpectedly completed'
}
'helper-stopped-removed-before-move'
''');
          final result = await Process.run(shell, [
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            harness.path,
            '-RestoreScript',
            File('windows/packaging/exe/restore_snapshot.ps1').absolute.path,
            '-Vault',
            vault.absolute.path,
          ]);
          expect(result.exitCode, 0,
              reason: 'stdout: ${result.stdout}\nstderr: ${result.stderr}');
          expect('${result.stdout}', contains('helper-stopped-removed-before-move'));
          expect(source.existsSync(), isFalse);
          expect(
            source.parent.listSync().whereType<Directory>().where(
              (dir) => p.basename(dir.path).startsWith('Portal.failed-upgrade-'),
            ),
            hasLength(1),
          );
        }, skip: !hasShell);
      }

      test(
        'snapshots a same-AppId HKLM install without either Helper and with a trailing backslash',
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
            'PortalMissingCurrent_Test',
            '-PreviousServiceName',
            'PortalMissingPrevious_Test',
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
          expect(completeLines, contains('Service=PortalMissingCurrent_Test'));
          expect(completeLines, contains('ServicePresent=False'));
          expect(File(p.join(vaultPath, 'manifest.json')).existsSync(), isTrue);
          expect(File(p.join(vaultPath, 'uninstall.reg')).lengthSync(), greaterThan(0));
          for (final name in ['service.reg', 'service-config.txt', 'service-state.txt']) {
            expect(File(p.join(vaultPath, name)).existsSync(), isFalse);
          }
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

      for (final previous in [true, false]) {
        final which = previous ? 'pre-rename' : 'current';
        test('exports the $which Helper registration and SCM state', () async {
          final source = Directory(p.join(root.path, 'Portal'))..createSync();
          final vault = p.join(root.path, 'vault-previous');
          File(p.join(source.path, 'Portal.exe')).writeAsStringSync('app');
          // Use the real, read-only EventLog registration for export and SCM
          // queries. Only its ImagePath is redirected to the temporary tree.
          final harness = File(p.join(root.path, 'previous.ps1'));
          harness.writeAsStringSync(r'''
param([string]$Snapshot, [string]$Restore, [string]$Source, [string]$Vault,
      [string]$Key, [string]$Current, [string]$Previous)
function Get-ItemPropertyValue {
  [CmdletBinding()]
  param([string]$LiteralPath, [string]$Name)
  if ($LiteralPath -ne 'HKLM:\SYSTEM\CurrentControlSet\Services\EventLog' -or $Name -ne 'ImagePath') {
    throw 'Unexpected registry read'
  }
  return '"' + (Join-Path $Source 'Portal.exe') + '" --service'
}
& $Snapshot -Source $Source -Vault $Vault -UninstallKey $Key -RestoreScript $Restore `
  -LegacyKey 'Software\PortalMissingLegacy_Test' -LegacyServiceName 'PortalMissingLegacy_Test' `
  -ServiceName $Current -PreviousServiceName $Previous
exit $LASTEXITCODE
''');
          final result = await Process.run(shell, [
            '-NoProfile',
            '-NonInteractive',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            harness.path,
            File('windows/packaging/exe/upgrade_snapshot.ps1').absolute.path,
            File('windows/packaging/exe/restore_snapshot.ps1').absolute.path,
            source.absolute.path,
            Directory(vault).absolute.path,
            await _firstReadableHklmUninstallSubkey(),
            previous ? 'PortalMissingCurrent_Test' : 'EventLog',
            previous ? 'EventLog' : 'PortalMissingPrevious_Test',
          ]);
          expect(result.exitCode, 0, reason: '${result.stderr}');
          final marker = File(p.join(vault, 'COMPLETE.txt')).readAsLinesSync();
          expect(marker, contains('Service=EventLog'));
          expect(marker, contains('ServicePresent=True'));
          for (final name in ['service.reg', 'service-config.txt', 'service-state.txt']) {
            expect(File(p.join(vault, name)).lengthSync(), greaterThan(0));
          }
        }, skip: !Platform.isWindows);
      }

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
        'refuses a stale HKLM install with only an uninstaller and no Helper',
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
            '-PreviousServiceName',
            'PortalMissingPrevious_Test',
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
            contains('Registered Portal installation has no application executable'),
          );
          expect(
            File(p.join(installDir.path, 'unins000.exe')).existsSync(),
            isTrue,
          );
        },
        skip: !Platform.isWindows,
      );

      test(
        'will not overwrite an existing vault',
        () async {
          final uninstallKey = await _firstReadableHklmUninstallSubkey();
          final installDir = Directory(p.join(root.path, 'Portal'))..createSync();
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
        reason: 'the stop phase requires a hold only for an owned service',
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

    test('only confirmed Helper absence permits a service-free snapshot', () {
      expect(snapshot, isNot(contains('has no expected Helper service')));
      expect(
        snapshot,
        matches(
          RegExp(
            r'foreach \(\$name in @\(\$ServiceName, \$PreviousServiceName\)\)[\s\S]*?'
            r'sc\.exe query \$name[\s\S]*?\$LASTEXITCODE -eq 1060[\s\S]*?'
            r'GetSubKeyNames\(\) -contains \$name\) \{ throw[\s\S]*?'
            r'if \(\$LASTEXITCODE -ne 0\) \{ throw',
          ),
        ),
        reason: 'SCM errors and inaccessible or stale keys must not count as absence',
      );
      expect(snapshot, contains(r'$name belongs to another installation'));
      expect(snapshot, contains(r'$manifestFiles.path -notcontains $ExecutableName'));
      expect(snapshot, contains(r'ServicePresent=$servicePresent'));
      expect(restore, contains(r"$values['ServicePresent']"));
      expect(restore, contains('Snapshot service registration missing'));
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

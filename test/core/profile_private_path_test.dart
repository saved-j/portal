import 'dart:convert';
import 'dart:io';

import 'package:fl_clash/core/profile_private_path.dart';
import 'package:fl_clash/core/windows_powershell.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/scratch_temp.dart';

Future<Map<String, dynamic>> _acl(String path) async {
  const script = r'''
$p = $env:PORTAL_TEST_ACL_PATH
$acl = Get-Acl -LiteralPath $p
[pscustomobject]@{
  Owner = $acl.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
  Protected = $acl.AreAccessRulesProtected
  Rules = @($acl.GetAccessRules($true, $true,
    [System.Security.Principal.SecurityIdentifier]) | ForEach-Object {
      [pscustomobject]@{
        Sid = $_.IdentityReference.Value
        Rights = [int64]$_.FileSystemRights
        Inherited = $_.IsInherited
        Type = [string]$_.AccessControlType
        Inheritance = [string]$_.InheritanceFlags
      }
    })
} | ConvertTo-Json -Depth 5 -Compress
''';
  final result = await Process.run(
    'powershell.exe',
    windowsPowerShellArguments(script),
    environment: {'PORTAL_TEST_ACL_PATH': path},
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return jsonDecode('${result.stdout}') as Map<String, dynamic>;
}

Future<String> _currentSid() async {
  final result = await Process.run(
    'powershell.exe',
    windowsPowerShellArguments(
      '[System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value',
    ),
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return '${result.stdout}'.trim();
}

Future<int> _rights(String name) async {
  final result = await Process.run(
    'powershell.exe',
    windowsPowerShellArguments(
      '[int64]([System.Security.AccessControl.FileSystemRights]::$name -bor [System.Security.AccessControl.FileSystemRights]::Synchronize)',
    ),
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return int.parse('${result.stdout}'.trim());
}

Future<void> _ownerOnly(String path, bool directory) async {
  const script = r'''
$p = $env:PORTAL_TEST_ACL_PATH
$sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
$acl = Get-Acl -LiteralPath $p
$acl.SetAccessRuleProtection($true, $false)
foreach ($rule in @($acl.Access)) { [void]$acl.RemoveAccessRuleAll($rule) }
$flags = [System.Security.AccessControl.InheritanceFlags]::None
if ($env:PORTAL_TEST_ACL_DIRECTORY -eq '1') {
  $flags = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit'
}
$rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
  $sid, 'FullControl', $flags,
  [System.Security.AccessControl.PropagationFlags]::None, 'Allow')
$acl.SetOwner($sid)
$acl.AddAccessRule($rule)
Set-Acl -LiteralPath $p -AclObject $acl
''';
  final result = await Process.run(
    'powershell.exe',
    windowsPowerShellArguments(script),
    environment: {
      'PORTAL_TEST_ACL_PATH': path,
      'PORTAL_TEST_ACL_DIRECTORY': directory ? '1' : '0',
    },
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
}

Future<void> _expectPrivateAcl(String path, {required bool directory}) async {
  final acl = await _acl(path);
  final sid = await _currentSid();
  final rules = (acl['Rules'] as List).cast<Map<String, dynamic>>();
  expect(acl['Owner'], sid);
  expect(acl['Protected'], isTrue);
  expect(rules, hasLength(2));
  expect(rules.every((rule) => rule['Type'] == 'Allow'), isTrue);
  expect(rules.every((rule) => rule['Inherited'] == false), isTrue);
  final owner = rules.singleWhere((rule) => rule['Sid'] == sid);
  final system = rules.singleWhere((rule) => rule['Sid'] == 'S-1-5-18');
  expect(owner['Rights'], await _rights('FullControl'));
  expect(system['Rights'], await _rights('ReadAndExecute'));
  final inheritance = directory ? 'ContainerInherit, ObjectInherit' : 'None';
  expect(owner['Inheritance'], inheritance);
  expect(system['Inheritance'], inheritance);
}

void main() {
  group('Windows private profile ACLs', () {
    late Directory root;

    setUp(() => root = scratchTempDir('profile_acl'));
    tearDown(() => trashDir(root));

    test(
      'new files grant only the owner and read-only SYSTEM access',
      () async {
        final profile = File('${root.path}/profile.yaml');
        await profile.writeAsString('synthetic profile');
        await secureProfilePrivatePath(profile.path, directory: false);
        await _expectPrivateAcl(profile.path, directory: false);
      },
    );

    test('migrates an owner-only tree and is idempotent', () async {
      final nested = Directory('${root.path}/profiles/provider');
      await nested.create(recursive: true);
      final profile = File('${nested.parent.path}/7.yaml');
      final sibling = File('${profile.path}.xray.txt');
      await profile.writeAsString('synthetic profile');
      await sibling.writeAsString('synthetic sibling');
      await _ownerOnly(nested.parent.path, true);
      await _ownerOnly(nested.path, true);
      await _ownerOnly(profile.path, false);
      await _ownerOnly(sibling.path, false);

      await secureProfilePrivateTree(nested.parent.path);
      await secureProfilePrivateTree(nested.parent.path);

      for (final path in [
        nested.parent.path,
        nested.path,
        profile.path,
        sibling.path,
      ]) {
        await _expectPrivateAcl(path, directory: Directory(path).existsSync());
      }
      expect(await profile.readAsString(), 'synthetic profile');
      expect(await sibling.readAsString(), 'synthetic sibling');
    });

    test('creates missing storage and rejects a missing file', () async {
      final storage = Directory('${root.path}/new/profiles');
      await secureProfilePrivateTree(storage.path);
      await _expectPrivateAcl(storage.path, directory: true);

      await expectLater(
        secureProfilePrivatePath(
          '${storage.path}/missing.yaml',
          directory: false,
        ),
        throwsA(isA<FileSystemException>()),
      );
    });

    test(
      'keeps Unicode and PowerShell metacharacters in paths literal',
      () async {
        final storage = Directory(
          "${root.path}/профили 中文 & [literal] O'Brien \$portal `",
        );
        await storage.create();
        final profile = File('${storage.path}/profile.yaml');
        await profile.writeAsString('synthetic profile');

        await secureProfilePrivateTree(storage.path);
        await secureProfilePrivatePath(profile.path, directory: false);

        await _expectPrivateAcl(storage.path, directory: true);
        await _expectPrivateAcl(profile.path, directory: false);
        expect(await profile.readAsString(), 'synthetic profile');
      },
    );

    test('rejects a junction without changing its target ACL', () async {
      final storage = Directory('${root.path}/profiles');
      final outside = Directory('${root.path}/outside');
      await storage.create();
      await outside.create();
      await _ownerOnly(outside.path, true);
      final before = await _acl(outside.path);
      final result = await Process.run(
        'powershell.exe',
        windowsPowerShellArguments(
          r"$ErrorActionPreference = 'Stop'; "
          r'New-Item -ItemType Junction -Path $env:PORTAL_TEST_LINK '
          r'-Target $env:PORTAL_TEST_TARGET | Out-Null',
        ),
        environment: {
          'PORTAL_TEST_LINK': '${storage.path}/junction',
          'PORTAL_TEST_TARGET': outside.absolute.path,
        },
      );
      expect(result.exitCode, 0, reason: '${result.stderr}');

      await expectLater(
        secureProfilePrivateTree(storage.path),
        throwsA(
          isA<FileSystemException>().having(
            (error) => error.message,
            'message',
            'private Windows profile tree not verified (5)',
          ),
        ),
      );
      expect(await _acl(outside.path), before);
    });
  }, skip: Platform.isWindows ? false : 'Windows ACL integration tests');

  test('startup migrates profile ACLs before generation recovery', () {
    final bootstrap = File('lib/bootstrap.dart').readAsStringSync();
    final migration = bootstrap.indexOf(
      'secureProfilePrivateTree(await appPath.profilesPath)',
    );
    final recovery = bootstrap.indexOf(
      'recoverProfileGenerations(await appPath.profilesPath)',
    );
    expect(migration, greaterThanOrEqualTo(0));
    expect(recovery, greaterThan(migration));
  });
}

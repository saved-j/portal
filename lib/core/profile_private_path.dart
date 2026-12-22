import 'dart:io';

import 'windows_powershell.dart';

enum ProfileHostPlatform { macos, linux, windows, android, unsupported }

ProfileHostPlatform get currentProfileHost {
  if (Platform.isMacOS) return ProfileHostPlatform.macos;
  if (Platform.isLinux) return ProfileHostPlatform.linux;
  if (Platform.isWindows) return ProfileHostPlatform.windows;
  if (Platform.isAndroid) return ProfileHostPlatform.android;
  return ProfileHostPlatform.unsupported;
}

typedef PrivatePathPolicy = Future<void> Function(String path, bool directory);

/// The override is for synthetic protocol tests. It does not certify host ACLs
/// or rename and lock behavior on a different operating system.
class ProfileGenerationAdapter {
  const ProfileGenerationAdapter({
    required this.host,
    required this.securePrivatePath,
  });

  final ProfileHostPlatform host;
  final PrivatePathPolicy securePrivatePath;
}

ProfileGenerationAdapter get defaultProfileGenerationAdapter =>
    ProfileGenerationAdapter(
      host: currentProfileHost,
      securePrivatePath: (path, directory) =>
          secureProfilePrivatePath(path, directory: directory),
    );

Future<void> secureProfilePrivatePath(
  String path, {
  required bool directory,
}) async {
  if (Platform.isWindows) {
    await _secureWindows(path, directory);
    return;
  }
  if (Platform.isAndroid) {
    final canonical = await (directory ? Directory(path) : File(path))
        .resolveSymbolicLinks();
    if (!canonical.startsWith('/data/user/') &&
        !canonical.startsWith('/data/data/')) {
      throw FileSystemException(
        'profile path is not in Android app-private storage',
        path,
      );
    }
  } else if (!Platform.isMacOS && !Platform.isLinux) {
    throw UnsupportedError('private profile path: unverified platform');
  }
  final mode = directory ? '700' : '600';
  final chmod = Platform.isMacOS ? '/bin/chmod' : 'chmod';
  final result = await Process.run(chmod, [mode, path]);
  if (result.exitCode != 0 ||
      (FileStat.statSync(path).mode & 0x1FF) != int.parse(mode, radix: 8)) {
    throw FileSystemException('private profile permissions not verified', path);
  }
}

// Use SIDs, not localized account names. The interactive owner keeps full
// control. The Windows Helper runs Core as LocalSystem, which needs read-only
// access to the selected profile and its siblings. No other user or group is
// granted access. SYSTEM is already the machine's privileged service account;
// this does not make credentials available to other standard users.
const _windowsProtectFunction = r'''
function Protect-PortalPrivatePath {
  param([string]$Path, [bool]$Directory)
  $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
  $system = [System.Security.Principal.SecurityIdentifier]::new('S-1-5-18')
  if ($Directory) {
    $acl = [System.Security.AccessControl.DirectorySecurity]::new()
  } else {
    $acl = [System.Security.AccessControl.FileSecurity]::new()
  }
  $acl.SetAccessRuleProtection($true, $false)
  $flags = [System.Security.AccessControl.InheritanceFlags]::None
  if ($Directory) {
    $flags = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit'
  }
  $propagation = [System.Security.AccessControl.PropagationFlags]::None
  $ownerRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
    $sid, 'FullControl', $flags, $propagation, 'Allow')
  $systemRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
    $system, 'ReadAndExecute', $flags, $propagation, 'Allow')
  $acl.SetOwner($sid)
  $acl.AddAccessRule($ownerRule)
  $acl.AddAccessRule($systemRule)
  if ($Directory) {
    [System.IO.DirectoryInfo]::new($Path).SetAccessControl($acl)
  } else {
    [System.IO.FileInfo]::new($Path).SetAccessControl($acl)
  }
  $check = Get-Acl -LiteralPath $Path
  $owner = $check.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
  if ($owner -ne $sid.Value -or -not $check.AreAccessRulesProtected) { exit 3 }
  $rules = @($check.GetAccessRules($true, $true,
    [System.Security.Principal.SecurityIdentifier]))
  $full = [System.Security.AccessControl.FileSystemRights]::FullControl
  $read = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute -bor
    [System.Security.AccessControl.FileSystemRights]::Synchronize
  $ownerRules = @($rules | Where-Object {
    $_.IdentityReference.Value -eq $sid.Value -and
    $_.AccessControlType -eq 'Allow' -and -not $_.IsInherited -and
    $_.FileSystemRights -eq $full
  })
  $systemRules = @($rules | Where-Object {
    $_.IdentityReference.Value -eq $system.Value -and
    $_.AccessControlType -eq 'Allow' -and -not $_.IsInherited -and
    $_.FileSystemRights -eq $read
  })
  if ($rules.Count -ne 2 -or $ownerRules.Count -ne 1 -or
      $systemRules.Count -ne 1) { exit 4 }
}
''';

const _windowsAclScript =
    '$_windowsProtectFunction\n'
    r'''
$ErrorActionPreference = 'Stop'
Protect-PortalPrivatePath -Path $env:PORTAL_PRIVATE_PATH `
  -Directory ($env:PORTAL_PRIVATE_DIRECTORY -eq '1')
Write-Output 'PRIVATE_OK'
''';

// Existing protected children do not inherit a changed parent DACL. Migrate the
// complete profile tree once at startup, before recovery or Helper Core launch.
// Reparse points are rejected rather than followed outside private storage.
const _windowsTreeAclScript =
    '$_windowsProtectFunction\n'
    r'''
$ErrorActionPreference = 'Stop'
$root = $env:PORTAL_PRIVATE_PATH
Protect-PortalPrivatePath -Path $root -Directory $true
$items = @(Get-ChildItem -LiteralPath $root -Recurse -Force)
$reparse = @($items | Where-Object {
  ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
})
if ($reparse.Count -ne 0) { exit 5 }
foreach ($item in $items) {
  Protect-PortalPrivatePath -Path $item.FullName `
    -Directory ($item.PSIsContainer -eq $true)
}
Write-Output 'PRIVATE_TREE_OK'
''';

/// Builds the same ACL commands on every host, so their text and Windows
/// argument transport can be verified without changing filesystem permissions.
List<String> windowsPrivateAclArguments({required bool tree}) =>
    windowsPowerShellArguments(
      tree ? _windowsTreeAclScript : _windowsAclScript,
    );

Future<void> _secureWindows(String path, bool directory) async {
  final result = await Process.run(
    'powershell.exe',
    windowsPrivateAclArguments(tree: false),
    environment: {
      'PORTAL_PRIVATE_PATH': path,
      'PORTAL_PRIVATE_DIRECTORY': directory ? '1' : '0',
    },
  );
  if (result.exitCode != 0 || '${result.stdout}'.trim() != 'PRIVATE_OK') {
    throw FileSystemException(
      'private Windows ACL not verified (${result.exitCode})',
      path,
    );
  }
}

/// Migrates both inherited and previously owner-only files without exposing
/// profile credentials to other standard users. Safe to run again after an
/// interrupted update; every accepted path is read back and verified.
Future<void> secureProfilePrivateTree(String path) async {
  if (!Platform.isWindows) return;
  await Directory(path).create(recursive: true);
  final result = await Process.run(
    'powershell.exe',
    windowsPrivateAclArguments(tree: true),
    environment: {'PORTAL_PRIVATE_PATH': path},
  );
  if (result.exitCode != 0 || '${result.stdout}'.trim() != 'PRIVATE_TREE_OK') {
    throw FileSystemException(
      'private Windows profile tree not verified (${result.exitCode})',
      path,
    );
  }
}

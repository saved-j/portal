import 'dart:io';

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

// Use a SID, not a localized account name. Remove inherited grants, set one
// owner ACE, then read the effective DACL back before accepting private data.
const _windowsAclScript = r'''
$ErrorActionPreference = 'Stop'
$p = $env:PORTAL_PRIVATE_PATH
$sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
$acl = Get-Acl -LiteralPath $p
$acl.SetAccessRuleProtection($true, $false)
foreach ($rule in @($acl.Access)) { [void]$acl.RemoveAccessRuleAll($rule) }
$flags = [System.Security.AccessControl.InheritanceFlags]::None
if ($env:PORTAL_PRIVATE_DIRECTORY -eq '1') {
  $flags = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit'
}
$rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
  $sid, 'FullControl', $flags,
  [System.Security.AccessControl.PropagationFlags]::None, 'Allow')
$acl.SetOwner($sid)
$acl.AddAccessRule($rule)
Set-Acl -LiteralPath $p -AclObject $acl
$check = Get-Acl -LiteralPath $p
$owner = $check.GetOwner([System.Security.Principal.SecurityIdentifier]).Value
if ($owner -ne $sid.Value -or -not $check.AreAccessRulesProtected) { exit 3 }
$rules = @($check.GetAccessRules($true, $true,
  [System.Security.Principal.SecurityIdentifier]))
if ($rules.Count -ne 1 -or $rules[0].IdentityReference.Value -ne $sid.Value -or
    $rules[0].AccessControlType -ne 'Allow' -or $rules[0].IsInherited -or
    ($rules[0].FileSystemRights -band
      [System.Security.AccessControl.FileSystemRights]::FullControl) -ne
      [System.Security.AccessControl.FileSystemRights]::FullControl) { exit 4 }
Write-Output 'PRIVATE_OK'
''';

Future<void> _secureWindows(String path, bool directory) async {
  final result = await Process.run(
    'powershell.exe',
    ['-NoProfile', '-NonInteractive', '-Command', _windowsAclScript],
    environment: {
      'PORTAL_PRIVATE_PATH': path,
      'PORTAL_PRIVATE_DIRECTORY': directory ? '1' : '0',
    },
  );
  if (result.exitCode != 0 || '${result.stdout}'.trim() != 'PRIVATE_OK') {
    throw FileSystemException('owner-only Windows ACL not verified', path);
  }
}

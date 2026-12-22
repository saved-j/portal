import 'dart:convert';
import 'dart:typed_data';

import 'package:fl_clash/core/profile_private_path.dart';
import 'package:fl_clash/core/windows_powershell.dart';
import 'package:test/test.dart';

// Independent golden text: changes to quoting, interpolation, or ACL semantics
// must not silently change the script sent to Windows PowerShell.
const _expectedProtectFunction = r'''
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

const _expectedPathBody = r'''
$ErrorActionPreference = 'Stop'
Protect-PortalPrivatePath -Path $env:PORTAL_PRIVATE_PATH `
  -Directory ($env:PORTAL_PRIVATE_DIRECTORY -eq '1')
Write-Output 'PRIVATE_OK'
''';

const _expectedTreeBody = r'''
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

String _decodeCommand(String encoded) {
  final bytes = base64Decode(encoded);
  expect(bytes.length.isEven, isTrue);
  final data = ByteData.sublistView(bytes);
  return String.fromCharCodes([
    for (var i = 0; i < bytes.length; i += 2) data.getUint16(i, Endian.little),
  ]);
}

void main() {
  test(
    'PowerShell encoding is UTF-16LE without BOM, including surrogate pairs',
    () {
      expect(windowsPowerShellArguments(r'$x = "Я😀"'), [
        '-NoProfile',
        '-NonInteractive',
        '-EncodedCommand',
        'JAB4ACAAPQAgACIALwQ92ADeIgA=',
      ]);
    },
  );

  test('encoding preserves quotes, backticks, dollar signs and CRLF', () {
    const script = r'''$p = "C:\Users\Иван\中文\😀"
Write-Output $p `
  -NoEnumerate
''';
    final crlf = script.replaceAll('\n', '\r\n');
    expect(_decodeCommand(windowsPowerShellArguments(crlf).last), crlf);
  });

  for (final tree in [false, true]) {
    final label = tree ? 'tree' : 'path';

    test('$label command preserves the complete ACL script', () {
      final arguments = windowsPrivateAclArguments(tree: tree);
      // Also prints the actual runtime script if the old -Command transport
      // regresses, rather than inspecting Dart source text for dollar signs.
      if (arguments.contains('-Command')) printOnFailure(arguments.last);
      expect(arguments, hasLength(4));
      expect(arguments.take(3), [
        '-NoProfile',
        '-NonInteractive',
        '-EncodedCommand',
      ]);
      final script = _decodeCommand(arguments.last);
      printOnFailure(script);
      final body = tree ? _expectedTreeBody : _expectedPathBody;
      expect(script, '$_expectedProtectFunction\n$body');
    });

    test('$label command has one ASCII payload within the Windows limit', () {
      final arguments = windowsPrivateAclArguments(tree: tree);
      expect(arguments.last, matches(RegExp(r'^[A-Za-z0-9+/]+={0,2}$')));
      for (final argument in arguments) {
        expect(argument, isNot(contains(RegExp(r'[\s"`\x00]'))));
      }
      // No cmd.exe / shell limit applies. Include spaces and terminating NUL
      // in CreateProcessW's 32,767 UTF-16 code unit limit.
      final commandLine = ['powershell.exe', ...arguments].join(' ');
      expect(commandLine.length + 1, lessThanOrEqualTo(32767));
    });
  }
}

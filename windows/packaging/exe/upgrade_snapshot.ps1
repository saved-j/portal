param(
  [Parameter(Mandatory=$true)][string]$Source,
  [Parameter(Mandatory=$true)][string]$Vault,
  [Parameter(Mandatory=$true)][string]$UninstallKey,
  [Parameter(Mandatory=$true)][string]$LegacyKey,
  [Parameter(Mandatory=$true)][string]$ServiceName,
  [Parameter(Mandatory=$true)][string]$LegacyServiceName,
  [Parameter(Mandatory=$true)][string]$RestoreScript,
  [Parameter(Mandatory=$false)][string]$PreviousServiceName = '',
  [Parameter(Mandatory=$false)][string]$UserSid = '',
  [Parameter(Mandatory=$false)][string]$ExecutableName = 'Portal.exe'
)

$ErrorActionPreference = 'Stop'
$regExe = if ([Environment]::Is64BitProcess) {
  Join-Path $env:windir 'System32\reg.exe'
} else {
  Join-Path $env:windir 'Sysnative\reg.exe'
}

function Invoke-Quiet([scriptblock]$Command) {
  $previousErrorAction = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    & $Command *> $null
  } finally {
    $ErrorActionPreference = $previousErrorAction
  }
}

# The interactive desktop user (the one who started Setup) keeps access to the
# preserved files, even when Setup was elevated with another administrator
# account. Falls back to the identity running this script when no explorer
# owner can be resolved; never grants to Everyone or a localized name.
function Resolve-PortalUserSid([string]$Requested) {
  if (-not [string]::IsNullOrWhiteSpace($Requested)) {
    if ($Requested -notmatch '^S-1-5-21-\d+(-\d+)+$') { throw 'Invalid user SID' }
    return $Requested
  }
  foreach ($process in @(Get-CimInstance Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction SilentlyContinue)) {
    try {
      $owner = Invoke-CimMethod -InputObject $process -MethodName GetOwner -ErrorAction Stop
      if ($owner.ReturnValue -eq 0 -and $owner.User) {
        $account = [System.Security.Principal.NTAccount]::new(($owner.Domain + '\' + $owner.User))
        $sid = $account.Translate([System.Security.Principal.SecurityIdentifier]).Value
        if ($sid -match '^S-1-5-21-\d+(-\d+)+$') { return $sid }
      }
    } catch { }
  }
  $current = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  if ($current -match '^S-1-5-21-\d+(-\d+)+$') { return $current }
  return ''
}

# Adds (or replaces) one Allow FullControl rule for the user's SID on the
# exact tree: existing entries stay, no account name is used, and every item
# is read back. Only the vault and the registered install path are passed in.
function Grant-PortalUserAccess([string]$Root, [string]$Sid) {
  if (-not (Test-Path -LiteralPath $Root)) { throw "Path to grant is missing: $Root" }
  $sidValue = [System.Security.Principal.SecurityIdentifier]::new($Sid)
  $rootItem = Get-Item -LiteralPath $Root -Force
  $items = @($rootItem)
  if ($rootItem.PSIsContainer) {
    $items += @(Get-ChildItem -LiteralPath $Root -Force -Recurse)
  }
  foreach ($item in $items) {
    if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
      throw "Refusing to change access through a reparse point: $($item.FullName)"
    }
    $inherit = [System.Security.AccessControl.InheritanceFlags]::None
    if ($item.PSIsContainer) {
      $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit'
    }
    $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
      $sidValue, [System.Security.AccessControl.FileSystemRights]::FullControl,
      $inherit, [System.Security.AccessControl.PropagationFlags]::None, 'Allow')
    if ($item.PSIsContainer) {
      $info = [System.IO.DirectoryInfo]::new($item.FullName)
    } else {
      $info = [System.IO.FileInfo]::new($item.FullName)
    }
    $acl = $info.GetAccessControl()
    $acl.SetAccessRule($rule)
    $info.SetAccessControl($acl)
    $check = Get-Acl -LiteralPath $item.FullName
    $granted = @($check.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) |
      Where-Object {
        $_.IdentityReference.Value -eq $Sid -and
        $_.AccessControlType -eq 'Allow' -and
        $_.FileSystemRights -eq [System.Security.AccessControl.FileSystemRights]::FullControl
      })
    if ($granted.Count -eq 0) { throw "User access was not applied: $($item.FullName)" }
  }
}

$vaultCreated = $false
try {
  $Source = $Source.TrimEnd('\', '/')
  $Vault = $Vault.TrimEnd('\', '/')
  $sourceRoot = if ($Source) { [IO.Path]::GetPathRoot($Source) } else { $null }
  if ([string]::IsNullOrWhiteSpace($Source) -or
      ($sourceRoot -and [string]::Equals($Source, $sourceRoot.TrimEnd('\', '/'), [StringComparison]::OrdinalIgnoreCase))) {
    throw 'Install directory cannot be empty or a drive root'
  }
  if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw 'Install directory missing' }
  if ([string]::IsNullOrWhiteSpace($Vault) -or (Test-Path -LiteralPath $Vault)) { throw 'Backup destination already exists' }
  New-Item -ItemType Directory -Path $Vault -ErrorAction Stop | Out-Null
  $vaultCreated = $true
  $files = Join-Path $Vault 'files'
  New-Item -ItemType Directory -Path $files -ErrorAction Stop | Out-Null

  # Junctions and other reparse points can lead outside the registered install.
  if (((Get-Item -LiteralPath $Source -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
    throw 'Install directory contains a reparse point'
  }
  $entries = @(Get-ChildItem -LiteralPath $Source -Force -Recurse -ErrorAction Stop)
  if (@($entries | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count -ne 0) {
    throw 'Install directory contains a reparse point'
  }
  & robocopy.exe $Source $files /E /COPY:DATS /DCOPY:DAT /R:0 /W:0 /XJ /XJD /XJF |
    Out-File -LiteralPath (Join-Path $Vault 'copy.log') -Encoding UTF8
  if ($LASTEXITCODE -ge 8) { throw "Robocopy failed: $LASTEXITCODE" }

  $sourceFiles = @($entries | Where-Object { -not $_.PSIsContainer })
  $manifestFiles = @()
  foreach ($item in $sourceFiles) {
    $relative = $item.FullName.Substring($Source.Length).TrimStart('\', '/')
    $copy = Join-Path $files $relative
    if (-not (Test-Path -LiteralPath $copy -PathType Leaf)) { throw "Missing backup file: $relative" }
    if ($item.Length -ne (Get-Item -LiteralPath $copy -Force).Length) { throw "Size mismatch: $relative" }
    $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
    if ($hash -ne (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash) { throw "Hash mismatch: $relative" }
    $manifestFiles += [pscustomobject]@{ path = $relative; bytes = $item.Length; sha256 = $hash }
  }
  $backupFiles = @(Get-ChildItem -LiteralPath $files -Force -Recurse -File -ErrorAction Stop)
  if ($backupFiles.Count -ne $sourceFiles.Count) { throw 'Backup file count mismatch' }

  $uninstallPath = $null
  $legacy32Key = 'Software\WOW6432Node\' + $LegacyKey.Substring('Software\'.Length)
  foreach ($candidate in @(
    ('HKLM\' + $UninstallKey),
    ('HKLM\' + $LegacyKey),
    ('HKLM\' + $legacy32Key),
    ('HKCU\' + $LegacyKey)
  )) {
    Invoke-Quiet { & $regExe query $candidate }
    if ($LASTEXITCODE -eq 0) { $uninstallPath = $candidate; break }
  }
  if (-not $uninstallPath) { throw 'Uninstall registration missing' }
  $uninstallExport = Join-Path $Vault 'uninstall.reg'
  Invoke-Quiet { & $regExe export $uninstallPath $uninstallExport /y }
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $uninstallExport) -or
      (Get-Item -LiteralPath $uninstallExport -Force).Length -eq 0) { throw 'Uninstall registry export failed' }

  if ($uninstallPath -ne ('HKLM\' + $UninstallKey)) { $ServiceName = $LegacyServiceName }
  # Helper registration is deferred until first use. Check the current name
  # first, then the pre-rename name (0.7.84), without treating errors as absence.
  $servicePresent = $false
  foreach ($name in @($ServiceName, $PreviousServiceName)) {
    if ([string]::IsNullOrWhiteSpace($name)) { continue }
    & sc.exe query $name | Out-Null
    if ($LASTEXITCODE -eq 1060) {
      # ERROR_SERVICE_DOES_NOT_EXIST: confirm independently, without having
      # to open a possibly inaccessible service key to detect its presence.
      $services = Get-Item -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction Stop
      if ($services.GetSubKeyNames() -contains $name) { throw "Inconsistent Helper registration: $name" }
      continue
    }
    if ($LASTEXITCODE -ne 0) { throw "Cannot query Helper ${name}: $LASTEXITCODE" }
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $name
    $image = Get-ItemPropertyValue -LiteralPath $key -Name ImagePath -ErrorAction Stop
    if ($image -notmatch '^\s*"?([^"]+?\.exe)"?(?:\s|$)') { throw "Invalid Helper ImagePath: $name" }
    $exe = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Matches[1]))
    if (-not $exe.StartsWith(($Source + [IO.Path]::DirectorySeparatorChar), [StringComparison]::OrdinalIgnoreCase)) {
      throw "$name belongs to another installation"
    }
    $servicePresent = $true
    $ServiceName = $name
    break
  }
  if ($servicePresent) {
    $servicePath = 'HKLM\SYSTEM\CurrentControlSet\Services\' + $ServiceName
    $serviceExport = Join-Path $Vault 'service.reg'
    Invoke-Quiet { & $regExe export $servicePath $serviceExport /y }
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $serviceExport) -or
        (Get-Item -LiteralPath $serviceExport -Force).Length -eq 0) { throw 'Service registry export failed' }
    & sc.exe qc $ServiceName | Out-File -LiteralPath (Join-Path $Vault 'service-config.txt') -Encoding UTF8
    if ($LASTEXITCODE -ne 0) { throw 'Service configuration query failed' }
    & sc.exe queryex $ServiceName | Out-File -LiteralPath (Join-Path $Vault 'service-state.txt') -Encoding UTF8
    if ($LASTEXITCODE -ne 0) { throw 'Service state query failed' }
  } elseif ($uninstallPath -eq ('HKLM\' + $UninstallKey) -and $manifestFiles.path -notcontains $ExecutableName) {
    # Inno checked InstallLocation; don't accept a stale registration and
    # an uninstaller alone as a verified, service-free installation.
    throw 'Registered Portal installation has no application executable'
  }
  Copy-Item -LiteralPath $RestoreScript -Destination (Join-Path $Vault 'restore_snapshot.ps1') -ErrorAction Stop
  if ((Get-FileHash -LiteralPath $RestoreScript -Algorithm SHA256).Hash -ne
      (Get-FileHash -LiteralPath (Join-Path $Vault 'restore_snapshot.ps1') -Algorithm SHA256).Hash) {
    throw 'Restore script copy failed verification'
  }
  if ($uninstallPath -eq ('HKLM\' + $UninstallKey)) {
    # The 0.7.77 executable and log must not remain runnable beside 0.7.78.
    # Their verified copies are already in files; these moved copies are kept
    # separately for inspection and rollback.
    $retired = Join-Path $Vault 'retired-uninstaller'
    New-Item -ItemType Directory -Path $retired -ErrorAction Stop | Out-Null
    foreach ($item in @(Get-ChildItem -LiteralPath $Source -Force -File)) {
      if ($item.Name -match '^unins[0-9]+\.(exe|dat|msg)$') {
        Move-Item -LiteralPath $item.FullName -Destination (Join-Path $retired $item.Name) -ErrorAction Stop
      }
    }
  }
  $manifest = [pscustomobject]@{ Source = $Source; files = @($manifestFiles) }
  $manifest | ConvertTo-Json -Depth 4 |
    Set-Content -LiteralPath (Join-Path $Vault 'manifest.json') -Encoding UTF8

  # Complete the migration before COMPLETE.txt vouches for the snapshot: the
  # interactive user keeps full access to the preserved files and to the exact
  # install tree. User configuration lives outside both and is never touched.
  $UserSid = Resolve-PortalUserSid $UserSid
  if ($UserSid) {
    Grant-PortalUserAccess -Root $Vault -Sid $UserSid
    Grant-PortalUserAccess -Root $Source -Sid $UserSid
  }
  @("Source=$Source", "Files=$($sourceFiles.Count)", "UninstallKey=$uninstallPath", "Service=$ServiceName",
    "ServicePresent=$servicePresent", "UserSid=$UserSid") |
    Set-Content -LiteralPath (Join-Path $Vault 'COMPLETE.txt') -Encoding UTF8
  exit 0
} catch {
  if ($vaultCreated) {
    $_ | Out-String | Out-File -LiteralPath (Join-Path $Vault 'ERROR.txt') -Encoding UTF8 -ErrorAction SilentlyContinue
    # No payload has been written yet; put any quarantined old log back if a
    # later snapshot step failed.
    $retired = Join-Path $Vault 'retired-uninstaller'
    if (Test-Path -LiteralPath $retired) {
      foreach ($item in @(Get-ChildItem -LiteralPath $retired -File -ErrorAction SilentlyContinue)) {
        Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $Source $item.Name) -ErrorAction SilentlyContinue
      }
    }
  }
  exit 1
}

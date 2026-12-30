param([Parameter(Mandatory=$true)][string]$Vault)

$ErrorActionPreference = 'Stop'
$Vault = $Vault.TrimEnd('\', '/')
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

# Same SID rule as the snapshot: add one Allow FullControl rule for the
# recorded interactive user on the restored tree and the vault, keep every
# other entry, and read every item back.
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

$marker = Join-Path $Vault 'COMPLETE.txt'
if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) { throw 'Snapshot is not verified' }
$values = @{}
Get-Content -LiteralPath $marker | ForEach-Object {
  $parts = $_.Split('=', 2)
  if ($parts.Count -eq 2) { $values[$parts[0]] = $parts[1] }
}
$source = if ($values['Source']) { $values['Source'].TrimEnd('\', '/') } else { $null }
$service = $values['Service']
$sourceRoot = if ($source) { [IO.Path]::GetPathRoot($source) } else { $null }
if (-not $source -or -not $service -or
    ($sourceRoot -and [string]::Equals($source, $sourceRoot.TrimEnd('\', '/'), [StringComparison]::OrdinalIgnoreCase))) {
  throw 'Snapshot manifest is incomplete'
}
$files = Join-Path $Vault 'files'
$uninstall = Join-Path $Vault 'uninstall.reg'
if (-not (Test-Path -LiteralPath $files -PathType Container) -or
    -not (Test-Path -LiteralPath $uninstall -PathType Leaf)) { throw 'Snapshot contents missing' }

# Older snapshots predate ServicePresent; for those, keep using the export.
$serviceExport = Join-Path $Vault 'service.reg'
$hasServiceExport = Test-Path -LiteralPath $serviceExport -PathType Leaf
if ($values.ContainsKey('ServicePresent') -and $values['ServicePresent'] -ne $hasServiceExport.ToString()) {
  throw 'Snapshot service registration missing or inconsistent'
}

# Verify the preserved copy against the manifest before touching the install.
$manifestPath = Join-Path $Vault 'manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'Snapshot manifest missing' }
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$manifestFiles = @($manifest.files)
$backupFiles = @(Get-ChildItem -LiteralPath $files -Force -Recurse -File -ErrorAction Stop)
if ($manifestFiles.Count -ne $backupFiles.Count) { throw 'Snapshot manifest file count mismatch' }
foreach ($entry in $manifestFiles) {
  if ([string]::IsNullOrWhiteSpace($entry.path) -or $entry.path -match '(^[\\/]|(^|[\\/])\.\.([\\/]|$))') {
    throw 'Snapshot manifest has an unsafe path'
  }
  $copy = Join-Path $files ($entry.path -replace '/', '\')
  if (-not (Test-Path -LiteralPath $copy -PathType Leaf)) { throw "Snapshot file missing: $($entry.path)" }
  if ((Get-Item -LiteralPath $copy -Force).Length -ne [int64]$entry.bytes) { throw "Snapshot file size mismatch: $($entry.path)" }
  if ((Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash -ne $entry.sha256) {
    throw "Snapshot file hash mismatch: $($entry.path)"
  }
}

# Run this as administrator with Portal closed. Keep the replaced installation
# next to its original path; never delete it as part of rollback.
$suffix = Get-Date -Format 'yyyyMMddHHmmss'
$replaced = "$source.failed-upgrade-$suffix"
if (Test-Path -LiteralPath $replaced) { throw 'Rollback destination already exists' }
# The installer only touches services owned by {app}; rollback must not
# delete (or stop) a same-named service from a different installation.
$currentHelper = if ($service -in 'PortalPreHelperService', 'FlClashXPreHelperService') {
  'PortalPreHelperService'
} else { 'PortalHelperService' }
$helper = Get-Service -Name $currentHelper -ErrorAction SilentlyContinue
if ($null -ne $helper) {
  $helperInfo = Get-CimInstance -ClassName Win32_Service -Filter "Name = '$currentHelper'" -ErrorAction Stop
  $imagePath = if ($helperInfo.PathName -match '^\s*"([^"]+)"') {
    $Matches[1]
  } elseif ($helperInfo.PathName -match '^\s*(.+?\.exe)(?:\s|$)') {
    $Matches[1]
  } else { '' }
  $imagePath = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($imagePath))
  if (-not $imagePath.StartsWith(($source + [IO.Path]::DirectorySeparatorChar), [StringComparison]::OrdinalIgnoreCase)) {
    throw "$currentHelper belongs to another installation"
  }
}
if ($hasServiceExport -and $service -ne $currentHelper) {
  Invoke-Quiet { & sc.exe stop $service }
  for ($attempt = 0; $attempt -lt 50; $attempt++) {
    $svc = Get-Service -Name $service -ErrorAction SilentlyContinue
    if ($null -eq $svc -or $svc.Status -eq 'Stopped') { break }
    Start-Sleep -Milliseconds 100
  }
}

# A failed upgrade may have installed a new Helper even when COMPLETE.txt
# describes an older service. It can hold files inside $source open during the
# rename. Disable it first to prevent SCM recovery from starting it again.
if ($null -ne $helper) {
  if ($helper.Status -ne 'Stopped') {
    Invoke-Quiet { & sc.exe config $currentHelper start= disabled }
    Invoke-Quiet { & sc.exe stop $currentHelper }
    for ($attempt = 0; $attempt -lt 50; $attempt++) {
      $helper = Get-Service -Name $currentHelper -ErrorAction SilentlyContinue
      if ($null -eq $helper -or $helper.Status -eq 'Stopped') { break }
      Start-Sleep -Milliseconds 100
    }
    if ($null -ne $helper -and $helper.Status -ne 'Stopped') {
      throw "$currentHelper did not stop before rollback"
    }
  }
  Invoke-Quiet { & sc.exe delete $currentHelper }
  for ($attempt = 0; $attempt -lt 50; $attempt++) {
    $helper = Get-Service -Name $currentHelper -ErrorAction SilentlyContinue
    if ($null -eq $helper) { break }
    Start-Sleep -Milliseconds 100
  }
  if ($null -ne $helper) { throw "$currentHelper was not removed before rollback" }
}

try {
  if (Test-Path -LiteralPath $source) { Move-Item -LiteralPath $source -Destination $replaced -ErrorAction Stop }
} catch {
  # If the rename failed, the failed upgrade still owns $source. Re-register
  # its Helper best-effort so an unsuccessful rollback does not strand it.
  if ((Test-Path -LiteralPath $source) -and $null -ne $helperInfo -and
      $null -eq (Get-Service -Name $currentHelper -ErrorAction SilentlyContinue)) {
    if ($hasServiceExport -and $service -eq $currentHelper) {
      Invoke-Quiet { & $regExe import $serviceExport }
    } else {
      $startup = switch ($helperInfo.StartMode) {
        'Auto' { 'auto' }
        'Disabled' { 'disabled' }
        default { 'demand' }
      }
      Invoke-Quiet { & sc.exe create $currentHelper binPath= $helperInfo.PathName start= $startup }
    }
  }
  throw
}
New-Item -ItemType Directory -Path $source -ErrorAction Stop | Out-Null
& robocopy.exe $files $source /E /COPY:DATS /DCOPY:DAT /R:0 /W:0 /XJ /XJD /XJF |
  Out-File -LiteralPath (Join-Path $Vault 'restore-copy.log') -Encoding UTF8
if ($LASTEXITCODE -ge 8) { throw 'Restoring files failed; the previous installation remains in the snapshot' }

# The restored tree must equal the verified manifest, not just "robocopy 0".
foreach ($entry in $manifestFiles) {
  $restoredFile = Join-Path $source ($entry.path -replace '/', '\')
  if (-not (Test-Path -LiteralPath $restoredFile -PathType Leaf)) { throw "Restored file missing: $($entry.path)" }
  if ((Get-Item -LiteralPath $restoredFile -Force).Length -ne [int64]$entry.bytes) {
    throw "Restored file size mismatch: $($entry.path)"
  }
  if ((Get-FileHash -LiteralPath $restoredFile -Algorithm SHA256).Hash -ne $entry.sha256) {
    throw "Restored file hash mismatch: $($entry.path)"
  }
}
$restoredFiles = @(Get-ChildItem -LiteralPath $source -Force -Recurse -File -ErrorAction Stop)
if ($restoredFiles.Count -ne $manifestFiles.Count) { throw 'Restored file count mismatch' }

# Importing a .reg file merges values, so replace the matching registration.
# First preserve any registration written by the failed/new installation.
$uninstallKey = $values['UninstallKey']
if (-not $uninstallKey) { throw 'Snapshot has no uninstall key path' }
Invoke-Quiet { & $regExe query $uninstallKey }
if ($LASTEXITCODE -eq 0) {
  Invoke-Quiet { & $regExe export $uninstallKey (Join-Path $Vault 'replaced-uninstall.reg') /y }
  if ($LASTEXITCODE -ne 0) { throw 'Cannot preserve current uninstall registration' }
  Invoke-Quiet { & $regExe delete $uninstallKey /f }
  if ($LASTEXITCODE -ne 0) { throw 'Cannot replace current uninstall registration' }
}
Invoke-Quiet { & $regExe import $uninstall }
if ($LASTEXITCODE -ne 0) { throw 'Cannot restore uninstall registration' }

if ($hasServiceExport) {
  Invoke-Quiet { & $regExe import $serviceExport }
  if ($LASTEXITCODE -ne 0) { throw 'Cannot restore service registry configuration' }
  $config = Get-Content -LiteralPath (Join-Path $Vault 'service-config.txt') -Raw
  if ($config -match 'AUTO_START') {
    Invoke-Quiet { & sc.exe config $service start= auto }
    if ($LASTEXITCODE -ne 0) { throw 'Cannot restore service startup type' }
  }
  if ((Get-Content -LiteralPath (Join-Path $Vault 'service-state.txt') -Raw) -match 'RUNNING') {
    Invoke-Quiet { & sc.exe start $service }
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 1056) { throw 'Previous service did not restart' }
  }
}

$UserSid = $values['UserSid']
if ($UserSid -and ($UserSid -match '^S-1-5-21-\d+(-\d+)+$')) {
  Grant-PortalUserAccess -Root $source -Sid $UserSid
  Grant-PortalUserAccess -Root $Vault -Sid $UserSid
}
"Restored from $Vault; replaced installation: $replaced" |
  Set-Content -LiteralPath (Join-Path $Vault 'RESTORED.txt') -Encoding UTF8

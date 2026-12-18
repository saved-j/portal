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

# Run this as administrator with Portal closed. Keep the replaced installation
# next to its original path; never delete it as part of rollback.
Invoke-Quiet { & sc.exe stop $service }
for ($attempt = 0; $attempt -lt 50; $attempt++) {
  $svc = Get-Service -Name $service -ErrorAction SilentlyContinue
  if ($null -eq $svc -or $svc.Status -eq 'Stopped') { break }
  Start-Sleep -Milliseconds 100
}
$suffix = Get-Date -Format 'yyyyMMddHHmmss'
$replaced = "$source.failed-upgrade-$suffix"
if (Test-Path -LiteralPath $replaced) { throw 'Rollback destination already exists' }
if (Test-Path -LiteralPath $source) { Move-Item -LiteralPath $source -Destination $replaced -ErrorAction Stop }
New-Item -ItemType Directory -Path $source -ErrorAction Stop | Out-Null
& robocopy.exe $files $source /E /COPY:DATS /DCOPY:DAT /R:0 /W:0 /XJ /XJD /XJF |
  Out-File -LiteralPath (Join-Path $Vault 'restore-copy.log') -Encoding UTF8
if ($LASTEXITCODE -ge 8) { throw 'Restoring files failed; the previous installation remains in the snapshot' }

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

$serviceExport = Join-Path $Vault 'service.reg'
if (Test-Path -LiteralPath $serviceExport -PathType Leaf) {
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
"Restored from $Vault; replaced installation: $replaced" |
  Set-Content -LiteralPath (Join-Path $Vault 'RESTORED.txt') -Encoding UTF8

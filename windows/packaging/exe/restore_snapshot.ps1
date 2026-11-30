param([Parameter(Mandatory=$true)][string]$Vault)

$ErrorActionPreference = 'Stop'
$regExe = if ([Environment]::Is64BitProcess) {
  Join-Path $env:windir 'System32\reg.exe'
} else {
  Join-Path $env:windir 'Sysnative\reg.exe'
}
$marker = Join-Path $Vault 'COMPLETE.txt'
if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) { throw 'Snapshot is not verified' }
$values = @{}
Get-Content -LiteralPath $marker | ForEach-Object {
  $parts = $_.Split('=', 2)
  if ($parts.Count -eq 2) { $values[$parts[0]] = $parts[1] }
}
$source = $values['Source']
$service = $values['Service']
if (-not $source -or -not $service) { throw 'Snapshot manifest is incomplete' }
$files = Join-Path $Vault 'files'
$uninstall = Join-Path $Vault 'uninstall.reg'
if (-not (Test-Path -LiteralPath $files -PathType Container) -or
    -not (Test-Path -LiteralPath $uninstall -PathType Leaf)) { throw 'Snapshot contents missing' }

# Run this as administrator with Portal closed. Keep the replaced installation
# next to its original path; never delete it as part of rollback.
& sc.exe stop $service *> $null
$suffix = Get-Date -Format 'yyyyMMddHHmmss'
$replaced = "$source.failed-upgrade-$suffix"
if (Test-Path -LiteralPath $replaced) { throw 'Rollback destination already exists' }
if (Test-Path -LiteralPath $source) { Move-Item -LiteralPath $source -Destination $replaced -ErrorAction Stop }
New-Item -ItemType Directory -Path $source -ErrorAction Stop | Out-Null
& robocopy.exe $files $source /E /COPYALL /DCOPY:DAT /R:0 /W:0 /XJ /XJD /XJF | Out-File -LiteralPath (Join-Path $Vault 'restore-copy.log')
if ($LASTEXITCODE -ge 8) { throw 'Restoring files failed; the previous installation remains in the snapshot' }

# Importing a .reg file merges values, so replace the matching registration.
# First preserve any registration written by the failed/new installation.
$uninstallKey = $values['UninstallKey']
if (-not $uninstallKey) { throw 'Snapshot has no uninstall key path' }
& $regExe query $uninstallKey *> $null
if ($LASTEXITCODE -eq 0) {
  & $regExe export $uninstallKey (Join-Path $Vault 'replaced-uninstall.reg') /y *> $null
  if ($LASTEXITCODE -ne 0) { throw 'Cannot preserve current uninstall registration' }
  & $regExe delete $uninstallKey /f *> $null
  if ($LASTEXITCODE -ne 0) { throw 'Cannot replace current uninstall registration' }
}
& $regExe import $uninstall *> $null
if ($LASTEXITCODE -ne 0) { throw 'Cannot restore uninstall registration' }

$serviceExport = Join-Path $Vault 'service.reg'
if (Test-Path -LiteralPath $serviceExport -PathType Leaf) {
  & $regExe import $serviceExport *> $null
  if ($LASTEXITCODE -ne 0) { throw 'Cannot restore service registry configuration' }
  $config = Get-Content -LiteralPath (Join-Path $Vault 'service-config.txt') -Raw
  if ($config -match 'AUTO_START') { & sc.exe config $service start= auto *> $null }
  if ((Get-Content -LiteralPath (Join-Path $Vault 'service-state.txt') -Raw) -match 'RUNNING') {
    & sc.exe start $service *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Previous service did not restart' }
  }
}
"Restored from $Vault; replaced installation: $replaced" |
  Set-Content -LiteralPath (Join-Path $Vault 'RESTORED.txt') -Encoding UTF8

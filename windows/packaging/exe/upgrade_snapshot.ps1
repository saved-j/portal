param(
  [Parameter(Mandatory=$true)][string]$Source,
  [Parameter(Mandatory=$true)][string]$Vault,
  [Parameter(Mandatory=$true)][string]$UninstallKey,
  [Parameter(Mandatory=$true)][string]$LegacyKey,
  [Parameter(Mandatory=$true)][string]$ServiceName,
  [Parameter(Mandatory=$true)][string]$LegacyServiceName,
  [Parameter(Mandatory=$true)][string]$RestoreScript
)

$ErrorActionPreference = 'Stop'
$regExe = if ([Environment]::Is64BitProcess) {
  Join-Path $env:windir 'System32\reg.exe'
} else {
  Join-Path $env:windir 'Sysnative\reg.exe'
}
try {
  if (-not (Test-Path -LiteralPath $Source -PathType Container)) { throw 'Install directory missing' }
  if (Test-Path -LiteralPath $Vault) { throw 'Backup destination already exists' }
  New-Item -ItemType Directory -Path $Vault -ErrorAction Stop | Out-Null
  $files = Join-Path $Vault 'files'
  New-Item -ItemType Directory -Path $files -ErrorAction Stop | Out-Null

  # Junctions and other reparse points can lead outside the registered install.
  $entries = @(Get-ChildItem -LiteralPath $Source -Force -Recurse -ErrorAction Stop)
  if (@($entries | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count -ne 0) {
    throw 'Install directory contains a reparse point'
  }
  & robocopy.exe $Source $files /E /COPYALL /DCOPY:DAT /R:0 /W:0 /XJ /XJD /XJF | Out-File -LiteralPath (Join-Path $Vault 'copy.log')
  if ($LASTEXITCODE -ge 8) { throw "Robocopy failed: $LASTEXITCODE" }

  $sourceFiles = @($entries | Where-Object { -not $_.PSIsContainer })
  foreach ($item in $sourceFiles) {
    $relative = $item.FullName.Substring($Source.TrimEnd('\').Length).TrimStart('\')
    $copy = Join-Path $files $relative
    if (-not (Test-Path -LiteralPath $copy -PathType Leaf)) { throw "Missing backup file: $relative" }
    if ($item.Length -ne (Get-Item -LiteralPath $copy).Length) { throw "Size mismatch: $relative" }
    if ((Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash -ne
        (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash) { throw "Hash mismatch: $relative" }
  }
  $backupFiles = @(Get-ChildItem -LiteralPath $files -Force -Recurse -File -ErrorAction Stop)
  if ($backupFiles.Count -ne $sourceFiles.Count) { throw 'Backup file count mismatch' }

  $uninstallPath = $null
  $legacy32Key = 'Software\WOW6432Node\' + $LegacyKey.Substring('Software\'.Length)
  foreach ($candidate in @('HKLM\' + $UninstallKey, 'HKLM\' + $LegacyKey,
                            'HKLM\' + $legacy32Key, 'HKCU\' + $LegacyKey)) {
    & $regExe query $candidate *> $null
    if ($LASTEXITCODE -eq 0) { $uninstallPath = $candidate; break }
  }
  if (-not $uninstallPath) { throw 'Uninstall registration missing' }
  $uninstallExport = Join-Path $Vault 'uninstall.reg'
  & $regExe export $uninstallPath $uninstallExport /y *> $null
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $uninstallExport) -or
      (Get-Item -LiteralPath $uninstallExport).Length -eq 0) { throw 'Uninstall registry export failed' }

  if ($uninstallPath -ne ('HKLM\' + $UninstallKey)) { $ServiceName = $LegacyServiceName }
  $servicePath = 'HKLM\SYSTEM\CurrentControlSet\Services\' + $ServiceName
  & $regExe query $servicePath *> $null
  if ($LASTEXITCODE -eq 0) {
    $serviceExport = Join-Path $Vault 'service.reg'
    & $regExe export $servicePath $serviceExport /y *> $null
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $serviceExport) -or
        (Get-Item -LiteralPath $serviceExport).Length -eq 0) { throw 'Service registry export failed' }
    & sc.exe qc $ServiceName | Out-File -LiteralPath (Join-Path $Vault 'service-config.txt')
    if ($LASTEXITCODE -ne 0) { throw 'Service configuration query failed' }
    & sc.exe queryex $ServiceName | Out-File -LiteralPath (Join-Path $Vault 'service-state.txt')
    if ($LASTEXITCODE -ne 0) { throw 'Service state query failed' }
  } elseif ($uninstallPath -eq ('HKLM\' + $UninstallKey)) {
    throw 'Registered Portal installation has no expected Helper service'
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
  @("Source=$Source", "Files=$($sourceFiles.Count)", "UninstallKey=$uninstallPath", "Service=$ServiceName") |
    Set-Content -LiteralPath (Join-Path $Vault 'COMPLETE.txt') -Encoding UTF8
  exit 0
} catch {
  $_ | Out-String | Out-File -LiteralPath (Join-Path $Vault 'ERROR.txt') -ErrorAction SilentlyContinue
  # No payload has been written yet; put any quarantined old log back if a
  # later snapshot step failed.
  $retired = Join-Path $Vault 'retired-uninstaller'
  if (Test-Path -LiteralPath $retired) {
    foreach ($item in @(Get-ChildItem -LiteralPath $retired -File -ErrorAction SilentlyContinue)) {
      Copy-Item -LiteralPath $item.FullName -Destination (Join-Path $Source $item.Name) -ErrorAction SilentlyContinue
    }
  }
  exit 1
}

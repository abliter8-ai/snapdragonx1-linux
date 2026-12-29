#Requires -RunAsAdministrator
<#
  Run on the Snapdragon machine before Windows is erased.
  Copies the Qualcomm driver packages that are in use, and records what the machine is. Changes nothing.
    powershell -ExecutionPolicy Bypass -File capture.ps1 -Out D:\snapdragon-capture
#>
param([Parameter(Mandatory)][string]$Out, [string]$Prefix = 'qc')  # Prefix is for the automatic tests
$ErrorActionPreference = 'Stop'
if (Test-Path $Out) { throw "$Out already exists" }
$Out = (New-Item -ItemType Directory $Out).FullName
$system = Get-CimInstance Win32_ComputerSystem
$board = Get-CimInstance Win32_BaseBoard
$secure = try { Confirm-SecureBootUEFI } catch { $null }
[ordered]@{
    vendor = $system.Manufacturer; product_name = $system.Model; board_name = $board.Product
    product_version = (Get-CimInstance Win32_ComputerSystemProduct).Version
    processor = (Get-CimInstance Win32_Processor).Name; memory_bytes = $system.TotalPhysicalMemory
    secure_boot = $secure; bitlocker = "$((Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction SilentlyContinue).ProtectionStatus)"
} | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $Out 'device.json')
# Only packages bound to a present device, so that old versions left in the store are not mixed in.
$infs = Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.InfName -like 'oem*.inf' } | Select-Object -Expand InfName -Unique
$store = @(Get-WindowsDriver -Online)
$packages = @($store | Where-Object { $_.Driver -in $infs -and $_.OriginalFileName -match "\\$Prefix[^\\]*\.inf$" })
# Extension packages carry the DSP firmware and are not listed as a device's main driver.
$packages += @($store | Where-Object { $_.OriginalFileName -match "\\$Prefix[^\\]*_ext_[^\\]*\.inf$" })
if (-not $packages) { throw 'No Qualcomm driver packages found. Is this a Snapdragon machine?' }
foreach ($folder in ($packages | ForEach-Object { Split-Path $_.OriginalFileName } | Sort-Object -Unique)) {
    Copy-Item -Recurse $folder (Join-Path $Out (Split-Path -Leaf $folder))
}
Get-ChildItem -Recurse -File $Out | Get-FileHash -Algorithm SHA256 |
    ForEach-Object { "$($_.Hash.ToLower())  $($_.Path.Substring($Out.Length + 1).Replace('\','/'))" } |
    Set-Content -Encoding ascii (Join-Path $Out 'SHA256SUMS')
Write-Host "Saved $(@(Get-ChildItem -Directory $Out).Count) driver packages in $Out. Copy this folder to another drive or to cloud storage."

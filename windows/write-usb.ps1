#Requires -RunAsAdministrator
<#
  Makes the Ubuntu USB stick on Windows: downloads and checks the image, writes it, then reads it all back.
  ERASES the stick that you choose.
    powershell -ExecutionPolicy Bypass -File windows\write-usb.ps1                  lists the USB sticks
    powershell -ExecutionPolicy Bypass -File windows\write-usb.ps1 -DiskNumber 2    writes to one of them
  -Image writes a file you already have. -VirtualDisk and -CheckOnly are for the automatic tests.
#>
param([int]$DiskNumber = -1, [string]$Image, [switch]$VirtualDisk, [switch]$CheckOnly)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$block = 4MB

$bus = if ($VirtualDisk) { 'File Backed Virtual' } else { 'USB' }
$disks = @(Get-Disk | Where-Object { $_.BusType -eq $bus -and -not $_.IsBoot -and -not $_.IsSystem })
if ($DiskNumber -lt 0) {
    if (-not $disks) { throw 'No USB stick found.' }
    $disks | Format-Table Number, FriendlyName, SerialNumber, @{ n = 'GB'; e = { [math]::Round($_.Size / 1e9, 1) } } -AutoSize
    Write-Host 'Run this again with -DiskNumber and the number of your stick.'
    exit 0
}
$disk = $disks | Where-Object Number -eq $DiskNumber
if (-not $disk) { throw "Disk $DiskNumber is not a USB stick. Nothing was written." }

if (-not $Image) {
    $item = (Get-Content -Raw (Join-Path $PSScriptRoot '..\downloads.json') | ConvertFrom-Json).base_iso
    $folder = Join-Path $PSScriptRoot '..\downloads'
    New-Item -ItemType Directory -Force $folder | Out-Null
    $Image = Join-Path $folder $item.name
    if (-not (Test-Path $Image) -or (Get-Item $Image).Length -ne $item.size) {
        Write-Host "Downloading $($item.name) ($([math]::Round($item.size / 1e9, 1)) GB)"
        & curl.exe --fail --location --retry 5 --continue-at - --output $Image $item.url
        if ($LASTEXITCODE) { throw 'The download stopped. Run this again to continue it.' }
    }
    Write-Host 'Checking the image'
    if ((Get-FileHash -Algorithm SHA256 $Image).Hash -ne $item.sha256) { throw "The image does not match its checksum. Delete $Image and try again." }
}
$Image = (Resolve-Path $Image).Path
$size = (Get-Item $Image).Length
if ($disk.Size -lt $size) { throw 'The stick is too small.' }

if (-not ($VirtualDisk -or $CheckOnly)) {
    Write-Host "This ERASES disk $DiskNumber`: $($disk.FriendlyName), $([math]::Round($disk.Size / 1e9, 1)) GB"
    if ((Read-Host 'Type ERASE to continue') -cne 'ERASE') { throw 'Not confirmed. Nothing was written.' }
}

Add-Type -Namespace Snapkit -Name Disk -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern Microsoft.Win32.SafeHandles.SafeFileHandle CreateFile(string name, uint access, uint share, System.IntPtr security, uint disposition, uint flags, System.IntPtr template);
[System.Runtime.InteropServices.DllImport("msvcrt.dll", CallingConvention = System.Runtime.InteropServices.CallingConvention.Cdecl)]
public static extern int memcmp(byte[] a, byte[] b, System.UIntPtr count);
'@

# Remove the old partitions, so that Windows has no volume of its own open on the stick.
if (-not $CheckOnly -and $disk.PartitionStyle -ne 'RAW') { Clear-Disk -Number $DiskNumber -RemoveData -RemoveOEM -Confirm:$false }

$handle = [Snapkit.Disk]::CreateFile("\\.\PhysicalDrive$DiskNumber", [uint32]3221225472, 3, [IntPtr]::Zero, 3, [uint32]2147483648, [IntPtr]::Zero)
if ($handle.IsInvalid) { throw "Cannot open the stick (error $([Runtime.InteropServices.Marshal]::GetLastWin32Error())). Close other programs that use it." }
$stick = New-Object IO.FileStream($handle, [IO.FileAccess]::ReadWrite, 4096)
$source = [IO.File]::OpenRead($Image)
$data = New-Object byte[] $block
$back = New-Object byte[] $block

function Read-Full($stream, $buffer, $wanted) {
    $have = 0
    while ($have -lt $wanted) {
        $n = $stream.Read($buffer, $have, $wanted - $have)
        if ($n -eq 0) { break }
        $have += $n
    }
    $have
}
# Loads one block of the image into $data, filled with zeros up to a whole 4096-byte sector. Returns its length.
function Read-Image($offset) {
    [Array]::Clear($data, 0, $block)
    $null = $source.Seek($offset, 'Begin')
    $n = Read-Full $source $data ([int][math]::Min([long]$block, $size - $offset))
    [int]([math]::Ceiling($n / 4096) * 4096)
}
function Write-Block($offset) {
    $n = Read-Image $offset
    $null = $stick.Seek($offset, 'Begin')
    $stick.Write($data, 0, $n)
    $stick.Flush()
}
function Test-Block($offset) {
    $n = Read-Image $offset
    $null = $stick.Seek($offset, 'Begin')
    if ((Read-Full $stick $back $n) -ne $n -or [Snapkit.Disk]::memcmp($data, $back, [UIntPtr][uint32]$n) -ne 0) {
        throw "READ-BACK MISMATCH at byte $offset. Do not use this stick."
    }
}
function Show-Progress($text, $offset) {
    if ($clock.Elapsed.TotalSeconds -gt 5) { Write-Host "$text $([math]::Floor(100 * $offset / $size)) %"; $clock.Restart() }
}
try {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    # The first block holds the partition table. It goes last: until then Windows sees no partitions and leaves the stick alone.
    if (-not $CheckOnly) {
        for ($at = [long]$block; $at -lt $size; $at += $block) { Write-Block $at; Show-Progress 'written' $at }
    }
    Write-Host 'Reading back'
    for ($at = [long]$block; $at -lt $size; $at += $block) { Test-Block $at; Show-Progress 'checked' $at }
    if (-not $CheckOnly) { Write-Block ([long]0) }
    Test-Block ([long]0)
} finally {
    $source.Dispose()
    $stick.Dispose()
}
Write-Host 'The stick matches the image. If Windows offers to format it, choose Cancel, then remove it.'

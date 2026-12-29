# Runs on a disposable Windows machine as administrator. Uses a virtual disk in place of a USB stick.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $env:TEMP 'snapkit-test'
New-Item -ItemType Directory $work | Out-Null
$ps = (Get-Process -Id $PID).Path
function Run {
    $ErrorActionPreference = 'Continue'  # a refusal writes to stderr, which must not end this test
    $script:text = & $ps -NoProfile -ExecutionPolicy Bypass -File @args 2>&1 | Out-String
    $script:code = $LASTEXITCODE
    Write-Host $script:text
}
function Check($name, $good) { if ($good) { "ok    $name" } else { throw "FAIL  $name" } }

# An image with an odd length, larger than several blocks, that starts with a real partition table.
$image = Join-Path $work 'image.bin'
$bytes = New-Object byte[] (37MB + 2048)
(New-Object Random 1).NextBytes($bytes)
[Array]::Clear($bytes, 0, 1MB)
$bytes[450] = 7; $bytes[455] = 8; $bytes[459] = 1; $bytes[510] = 0x55; $bytes[511] = 0xAA
[IO.File]::WriteAllBytes($image, $bytes)

$vhd = Join-Path $work 'stick.vhd'
"create vdisk file=`"$vhd`" maximum=128 type=fixed`nselect vdisk file=`"$vhd`"`nattach vdisk`ncreate partition primary`nformat fs=fat32 quick`nassign" |
    Set-Content -Encoding ascii (Join-Path $work 'make.txt')
diskpart /s (Join-Path $work 'make.txt') | Out-Host
$n = (Get-Disk | Where-Object BusType -eq 'File Backed Virtual').Number
$write = Join-Path $root 'windows\write-usb.ps1'
try {
    Run $write -DiskNumber 0 -Image $image
    Check 'the system disk is refused' ($code -ne 0 -and $text -match 'is not a USB stick')
    Run $write -DiskNumber $n -Image $image
    Check 'a disk that is not USB is refused' ($code -ne 0 -and $text -match 'is not a USB stick')
    Run $write -DiskNumber $n -Image $image -VirtualDisk
    Check 'a formatted stick is written and matches' ($code -eq 0 -and $text -match 'matches the image')
    Run $write -DiskNumber $n -Image $image -VirtualDisk -CheckOnly
    Check 'a second check matches' ($code -eq 0)
    $bytes[20MB] = $bytes[20MB] -bxor 1
    [IO.File]::WriteAllBytes($image, $bytes)
    Run $write -DiskNumber $n -Image $image -VirtualDisk -CheckOnly
    Check 'one wrong bit is found' ($code -ne 0 -and $text -match 'READ-BACK')

    # Real images are larger than 2 GB, where a 32-bit number is too small.
    $large = Join-Path $work 'large.bin'
    $file = [IO.File]::Create($large)
    fsutil sparse setflag $large | Out-Null
    $file.SetLength(2200MB + 2048)
    foreach ($at in [long]0, [long]2199MB) { $null = $file.Seek($at, 'Begin'); $file.Write($bytes, 0, 1MB + 512) }
    $file.Dispose()
    $largeVhd = Join-Path $work 'large.vhdx'
    "create vdisk file=`"$largeVhd`" maximum=2300 type=expandable`nselect vdisk file=`"$largeVhd`"`nattach vdisk" |
        Set-Content -Encoding ascii (Join-Path $work 'large.txt')
    diskpart /s (Join-Path $work 'large.txt') | Out-Host
    $m = (Get-Disk | Where-Object { $_.BusType -eq 'File Backed Virtual' -and $_.Number -ne $n }).Number
    Run $write -DiskNumber $m -Image $large -VirtualDisk
    Check 'an image over 2 GB is written and matches' ($code -eq 0 -and $text -match 'matches the image')
} finally {
    if ($largeVhd) {
        "select vdisk file=`"$largeVhd`"`ndetach vdisk" | Set-Content -Encoding ascii (Join-Path $work 'drop-large.txt')
        diskpart /s (Join-Path $work 'drop-large.txt') | Out-Null
    }
    "select vdisk file=`"$vhd`"`ndetach vdisk" | Set-Content -Encoding ascii (Join-Path $work 'drop.txt')
    diskpart /s (Join-Path $work 'drop.txt') | Out-Null
}

$capture = Join-Path $root 'windows\capture.ps1'
Run $capture -Out (Join-Path $work 'none')
Check 'a machine without Qualcomm drivers is refused' ($code -ne 0 -and $text -match 'No Qualcomm')
Run $capture -Out (Join-Path $work 'saved') -Prefix '.'
Check 'driver packages are saved' ($code -eq 0 -and (Get-ChildItem -Recurse -Filter *.inf (Join-Path $work 'saved')))
$info = Get-Content -Raw (Join-Path $work 'saved\device.json') | ConvertFrom-Json
Check 'the machine is described' ($info.vendor -and $info.processor)

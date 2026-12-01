# Starhop's video sky, rendered on a Windows PC with an NVIDIA card (docs/marketing/store/video.md, the PC render).
# Run by "Render Starhop sky.bat". It finds Steam's Blender, renders the 747 frames into .\frames on the graphics card
# (run again, it picks up where it stopped), keeps the PC awake while it works, and packs the frames into
# starhop-sky-frames.zip for Nick. Windows PowerShell 5.1 or later; ASCII only, so 5.1 reads it right.
$ErrorActionPreference = 'Continue'
$kit = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $kit
$frames = Join-Path $kit 'frames'
$logPath = Join-Path $kit 'render-log.txt'
$zip = Join-Path $kit 'starhop-sky-frames.zip'
$sky = Join-Path $kit 'sky.py'
$flight = Join-Path $kit 'flight.json'
$total = 747
$host.UI.RawUI.WindowTitle = 'Starhop sky render'

function Say([string]$text, [string]$colour = 'Gray') { Write-Host $text -ForegroundColor $colour }
function Stop-WithMessage([string]$text) {
    Say ''
    Say $text 'Red'
    Say ''
    Read-Host 'Press Enter to close' | Out-Null
    exit 2
}
function Count-Frames { @(Get-ChildItem -Path $frames -Filter '*.png' -ErrorAction SilentlyContinue).Count }

Say ''
Say 'Starhop: rendering the video sky (747 frames)' 'Cyan'
Say 'Leave this window open. Run again any time to pick up where it stopped.'
Say ''

if (-not (Test-Path $sky) -or -not (Test-Path $flight)) {
    Stop-WithMessage 'sky.py or flight.json is missing. Extract the whole zip into a folder and run the .bat from there.'
}

# Blender: Steam's, in any Steam library; else the Blender Foundation installer's; else ask.
function Find-Blender {
    $libraries = @()
    foreach ($key in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam') {
        try {
            $p = Get-ItemProperty -Path $key -ErrorAction Stop
            foreach ($v in @($p.SteamPath, $p.InstallPath)) { if ($v) { $libraries += $v } }
        } catch {}
    }
    foreach ($lib in @($libraries)) {
        $vdf = Join-Path $lib 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $libraries += $m.Groups[1].Value.Replace('\\', '\')
            }
        }
    }
    $libraries += 'C:\Program Files (x86)\Steam', 'C:\Program Files\Steam', 'D:\Steam', 'D:\SteamLibrary', 'E:\SteamLibrary'
    $candidates = @()
    foreach ($lib in $libraries) { $candidates += Join-Path $lib 'steamapps\common\Blender\blender.exe' }
    $candidates += @(Get-ChildItem -Path 'C:\Program Files\Blender Foundation' -Filter 'blender.exe' -Recurse -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })
    foreach ($c in $candidates) { if ($c -and (Test-Path $c)) { return (Resolve-Path $c).Path } }
    return $null
}
$blender = Find-Blender
if (-not $blender) {
    Say 'Could not find Blender. Drag blender.exe into this window, then press Enter.' 'Yellow'
    $blender = (Read-Host 'blender.exe').Trim().Trim('"')
    if (-not (Test-Path $blender)) { Stop-WithMessage "No blender.exe at: $blender" }
}
$version = "$(& $blender --version 2>$null | Select-Object -First 1)".Trim()
Say "Blender: $blender"
Say "Version: $version"
if ($version -notmatch '^Blender 5\.3') {
    Say "Nick's Mac uses Blender 5.3. This one is different, so the frames may not match." 'Yellow'
    if ((Read-Host 'Type Y and press Enter to go on anyway') -ne 'Y') { Stop-WithMessage 'Stopped. Update Blender in Steam, then run again.' }
}

# Room: the frames are about 2.2 MB each, and the zip about the same again.
$free = (Get-PSDrive -Name (Get-Item $kit).PSDrive.Name).Free
$need = [int64](($total - (Count-Frames)) * 2.3MB + $total * 2.3MB + 1GB)
if ($free -lt $need) {
    Stop-WithMessage ("Not enough free space on this drive: {0:N1} GB free, about {1:N1} GB needed. Move the folder to a drive with more room." -f ($free / 1GB), ($need / 1GB))
}

# Keep the PC awake while this window works (the screen may still turn off). Released when it ends.
Add-Type -Namespace StarhopRender -Name Power -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint esFlags);'
[StarhopRender.Power]::SetThreadExecutionState([uint32]2147483649) | Out-Null   # ES_CONTINUOUS | ES_SYSTEM_REQUIRED

New-Item -ItemType Directory -Force -Path $frames | Out-Null
$log = New-Object System.IO.StreamWriter($logPath, $true)
$log.AutoFlush = $true
$log.WriteLine("==== $(Get-Date -Format s) $version")
$script:times = New-Object System.Collections.Generic.List[double]
$script:noGpu = $false
$stalls = 0
for ($try = 1; $try -le 30; $try++) {
    $before = Count-Frames
    if ($before -ge $total) { break }
    Say ''
    Say "Starting Blender: $before of $total frames done so far." 'Cyan'
    # A GPU driver reset or a crash ends Blender mid-frame; the loop starts it again at the first missing frame.
    & $blender -b --factory-startup -P $sky -- --flight $flight --out $frames --engine cycles --res 1080x1920 --samples 32 --skip-existing --device auto 2>&1 |
        ForEach-Object {
            $line = "$_"
            $log.WriteLine($line)
            if ($line -match '^NO_GPU') { $script:noGpu = $true }
            if ($line -match '^DEVICE (.*)') { Say "Graphics card: $($Matches[1])" 'Green' }
            elseif ($line -match '^SCENE') { Say 'Scene built. Rendering...' }
            elseif ($line -match '^FRAME (\d+) .* in ([\d.]+)s') {
                $script:times.Add([double]$Matches[2])
                $n = Count-Frames
                $recent = @($script:times | Select-Object -Last 20)
                $avg = ($recent | Measure-Object -Average).Average
                $left = [TimeSpan]::FromSeconds($avg * ($total - $n))
                Say ("Frame {0} done in {1:N0}s. {2} of {3} done, about {4}h {5:D2}m to go." -f $Matches[1], [double]$Matches[2], $n, $total, [int][math]::Floor($left.TotalHours), $left.Minutes)
            }
            elseif ($line -match '^(Error|Traceback)') { Say $line 'Red' }
        }
    if ($script:noGpu) {
        $log.Close()
        Stop-WithMessage "Blender can't see the graphics card. Update the NVIDIA driver (nvidia.com or the NVIDIA app), restart the PC, then run this again."
    }
    $after = Count-Frames
    if ($after -le $before) { $stalls++ } else { $stalls = 0 }
    if ($stalls -ge 3 -and $after -lt $total) {
        $log.Close()
        Stop-WithMessage 'Blender keeps stopping without finishing a frame. Send Nick render-log.txt from this folder.'
    }
}
$log.Close()
[StarhopRender.Power]::SetThreadExecutionState([uint32]2147483648) | Out-Null   # ES_CONTINUOUS: sleep as normal again

if ((Count-Frames) -lt $total) { Stop-WithMessage "Only $(Count-Frames) of $total frames after 30 tries. Run again, or send Nick render-log.txt." }

Say ''
Say "All $total frames are done. Packing them for Nick (a few minutes)..." 'Green'
if (Test-Path $zip) { Remove-Item $zip -Force }
& tar.exe -a -c -f $zip -C $kit frames
if (-not (Test-Path $zip)) { Compress-Archive -Path $frames -DestinationPath $zip -CompressionLevel NoCompression }
if (-not (Test-Path $zip)) { Stop-WithMessage 'The frames are done but packing them failed. Zip the frames folder by hand and send it to Nick.' }
$gb = (Get-Item $zip).Length / 1GB
Say ''
Say ('DONE. Send Nick this file: starhop-sky-frames.zip ({0:N1} GB), via Google Drive, OneDrive or whatever is easiest.' -f $gb) 'Green'
Start-Process explorer.exe -ArgumentList "/select,`"$zip`""
Read-Host 'Press Enter to close' | Out-Null

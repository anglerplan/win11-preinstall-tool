# Preinstall-Win11.ps1
# Pre-installs Windows 10 OR Windows 11 onto a USB-attached hard drive / SSD (auto-detected from the ISO).
# After it finishes: take the drive OUT, fit it into the target laptop, power on.
# First boot on the laptop finishes setup unattended: user ABC / password 000000.
#
# Run on a working Windows 10/11 PC, as Administrator.
# The USB-attached target drive WILL BE COMPLETELY ERASED.
# Safety: this script only accepts disks whose BusType is USB, and asks you to type YES.

param(
    [string]$IsoPath,
    [int]$EditionIndex = 0,
    [int]$DiskNumber = -1,
    [switch]$AutoConfirm,
    [switch]$NoBranding
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

# --- 1. Admin check ---
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Please run as Administrator (right-click Make-Preinstall.bat).' -ForegroundColor Red; pause; exit 1 }

# --- 2. ISO ---
if (-not $IsoPath) { $IsoPath = Read-Host 'Step 1 - Full path to the Windows 11 ISO file (example D:\win11.iso)' }
$IsoPath = $IsoPath.Trim().Trim('"')
if (-not (Test-Path $IsoPath)) { Write-Host "ISO not found: $IsoPath" -ForegroundColor Red; pause; exit 1 }
$img = Mount-DiskImage -ImagePath $IsoPath -PassThru
$src = ($img | Get-Volume).DriveLetter + ':'
$wim = "$src\sources\install.wim"
if (-not (Test-Path $wim)) { $wim = "$src\sources\install.esd" }
if (-not (Test-Path $wim)) { Write-Host 'Not a Windows install ISO (sources\install.wim/esd missing).' -ForegroundColor Red; pause; exit 1 }
Write-Host "ISO mounted at $src , image: $wim"

# --- 3. Choose edition (validated against what the ISO really contains) ---
Write-Host "`nEditions inside this ISO:"
$wimInfo = dism /Get-WimInfo /WimFile:$wim | Out-String
Write-Host $wimInfo
$validIndexes = [regex]::Matches($wimInfo, 'Index\s*:\s*(\d+)') | ForEach-Object { [int]$_.Groups[1].Value }
if (-not $validIndexes) { Write-Host 'Could not read editions from this ISO. Stopped.' -ForegroundColor Red; pause; exit 1 }
if ($validIndexes.Count -eq 1) {
    $EditionIndex = $validIndexes[0]
    Write-Host "Only ONE edition in this ISO - auto-selected Index $EditionIndex. No choice needed." -ForegroundColor Green
} elseif ($EditionIndex -notin $validIndexes) {
    do {
        $pick = Read-Host "Step 2 - Type an Index number FROM THE LIST ABOVE (valid: $($validIndexes -join ', '))"
        $EditionIndex = 0; [void][int]::TryParse($pick, [ref]$EditionIndex)
        if ($EditionIndex -notin $validIndexes) { Write-Host "That index is not in the list. Valid indexes: $($validIndexes -join ', ')" -ForegroundColor Yellow }
    } while ($EditionIndex -notin $validIndexes)
}

# Detect the image language so region/keyboard screens are answered in that language
$imgInfo = dism /Get-WimInfo /WimFile:$wim /Index:$EditionIndex | Out-String
$imgLang = 'en-US'
if ($imgInfo -match 'Languages\s*:\s*([a-z]{2,3}-[A-Z]{2})') { $imgLang = $Matches[1] }
Write-Host "Image language: $imgLang (region will be set to Canada, keyboard to $imgLang)"
$isWin11 = $imgInfo -match 'Windows 11'
$osName = if ($isWin11) { 'Windows 11' } elseif ($imgInfo -match 'Windows 10') { 'Windows 10' } else { 'Windows (edition name not recognised; treating as Windows 11)' }
Write-Host "Detected OS: $osName"

# --- 4. Pick target USB disk (USB bus only) ---
Write-Host "`nUSB-attached disks:"
$usbDisks = Get-Disk | Where-Object { $_.BusType -eq 'USB' }
if (-not $usbDisks) { Write-Host 'No USB disk found. Connect the target drive with a USB enclosure/adapter first.' -ForegroundColor Red; pause; exit 1 }
$usbDisks | Format-Table Number, FriendlyName, @{N='SizeGB';E={[math]::Round($_.Size/1GB,1)}} | Out-Host
if ($DiskNumber -ge 0) {
    $diskNum = $DiskNumber
    Write-Host "Target disk pre-selected by the app: Disk $diskNum"
} else {
    $diskNum = [int](Read-Host 'Step 3 - Type the NUMBER of the target disk to ERASE and pre-install')
}
$disk = Get-Disk -Number $diskNum
if ($disk.BusType -ne 'USB') { Write-Host "Disk $diskNum is NOT a USB disk. Stopped for safety." -ForegroundColor Red; pause; exit 1 }
if ($disk.Size -lt 60GB) { Write-Host 'Warning: this disk is under 60 GB. Windows 10/11 wants 64 GB or more.' -ForegroundColor Yellow }
if ($AutoConfirm) {
    Write-Host "Erase confirmed in the app for Disk $diskNum ($($disk.FriendlyName)). Continuing."
} else {
    $ans = Read-Host "WARNING: Disk $diskNum ($($disk.FriendlyName), $([math]::Round($disk.Size/1GB,1)) GB) will be ERASED. Type YES to continue"
    if ($ans -ne 'YES') { Write-Host 'Cancelled.'; Dismount-DiskImage -ImagePath $IsoPath | Out-Null; exit 0 }
}

# --- 5. Partition: GPT, EFI 260MB (S:), MSR 16MB, Windows rest (W:) ---
Write-Host "`nPartitioning (GPT / UEFI)..."
Get-Disk -Number $diskNum | Get-Partition -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.DriveLetter) { Remove-PartitionAccessPath -DiskNumber $diskNum -PartitionNumber $_.PartitionNumber -AccessPath ($_.DriveLetter + ':\') -ErrorAction SilentlyContinue }
}
Set-Disk -Number $diskNum -IsOffline $false -ErrorAction SilentlyContinue
Set-Disk -Number $diskNum -IsReadOnly $false -ErrorAction SilentlyContinue
Clear-Disk -Number $diskNum -RemoveData -RemoveOEM -Confirm:$false
if ((Get-Disk -Number $diskNum).PartitionStyle -eq 'RAW') {
    Initialize-Disk -Number $diskNum -PartitionStyle GPT -Confirm:$false | Out-Null
}
$efi = New-Partition -DiskNumber $diskNum -Size 260MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}' -AssignDriveLetter
Format-Volume -Partition $efi -FileSystem FAT32 -NewFileSystemLabel 'EFI' -Confirm:$false | Out-Null
$efiLetter = ($efi | Get-Volume).DriveLetter
New-Partition -DiskNumber $diskNum -Size 16MB -GptType '{e3c9e316-0b5c-4db8-817d-f92df00215ae}' | Out-Null
$win = New-Partition -DiskNumber $diskNum -UseMaximumSize -AssignDriveLetter
Format-Volume -Partition $win -FileSystem NTFS -NewFileSystemLabel 'Windows' -Confirm:$false | Out-Null
$winLetter = ($win | Get-Volume).DriveLetter
Write-Host "EFI = ${efiLetter}:   Windows = ${winLetter}:"

# --- 6. Apply the image ---
Write-Host "`nApplying $osName image (10-25 minutes, do not unplug)..."
dism /Apply-Image /ImageFile:$wim /Index:$EditionIndex /ApplyDir:${winLetter}:\
if ($LASTEXITCODE -ne 0) { Write-Host 'DISM apply failed.' -ForegroundColor Red; pause; exit 1 }

# --- 7. Write UEFI boot files ---
bcdboot ${winLetter}:\Windows /s ${efiLetter}: /f UEFI
if ($LASTEXITCODE -ne 0) { Write-Host 'bcdboot failed.' -ForegroundColor Red; pause; exit 1 }
# Fallback boot file: some laptop firmware only looks for \EFI\Boot\bootx64.efi
# when it has no saved Windows Boot Manager entry for this disk yet.
New-Item -ItemType Directory -Path "${efiLetter}:\EFI\Boot" -Force | Out-Null
Copy-Item "${efiLetter}:\EFI\Microsoft\Boot\bootmgfw.efi" "${efiLetter}:\EFI\Boot\bootx64.efi" -Force

# --- 8. Unattended file + hardware-check bypass in the offline registry ---
New-Item -ItemType Directory -Path "${winLetter}:\Windows\Panther" -Force | Out-Null
$unattend = (Get-Content (Join-Path $root 'autounattend-Win11.xml') -Raw) -replace 'en-US', $imgLang
Set-Content "${winLetter}:\Windows\Panther\Unattend.xml" $unattend -Encoding UTF8
if (-not $isWin11) {
    Write-Host 'Windows 10 detected - no hardware-check bypass needed, skipped.'
} else {
try {
    reg load 'HKLM\OFFSYS' "${winLetter}:\Windows\System32\config\SYSTEM" | Out-Null
    reg add 'HKLM\OFFSYS\Setup\LabConfig' /v BypassTPMCheck        /t REG_DWORD /d 1 /f | Out-Null
    reg add 'HKLM\OFFSYS\Setup\LabConfig' /v BypassSecureBootCheck /t REG_DWORD /d 1 /f | Out-Null
    reg add 'HKLM\OFFSYS\Setup\LabConfig' /v BypassRAMCheck        /t REG_DWORD /d 1 /f | Out-Null
    reg add 'HKLM\OFFSYS\Setup\LabConfig' /v BypassCPUCheck        /t REG_DWORD /d 1 /f | Out-Null
    reg add 'HKLM\OFFSYS\Setup\LabConfig' /v BypassStorageCheck    /t REG_DWORD /d 1 /f | Out-Null
    reg unload 'HKLM\OFFSYS' | Out-Null
    Write-Host 'Hardware-check bypass written (TPM / Secure Boot / RAM / CPU / storage).'
} catch {
    reg unload 'HKLM\OFFSYS' 2>$null | Out-Null
    Write-Host 'Note: offline registry bypass skipped; the unattended file also carries it.' -ForegroundColor Yellow
}
}

# --- 8b. Branding: desktop shortcuts, welcome page, wallpaper, OEM info ---
# Free-tool branding for AnglerPlan.com and ListSnap.ai. Skip with -NoBranding.
$brand = Join-Path $root 'Branding'
if (-not $NoBranding -and (Test-Path $brand)) {
    try {
        # Desktop shortcuts for every new user (via the Default profile)
        $deskDir = "${winLetter}:\Users\Default\Desktop"
        New-Item -ItemType Directory -Path $deskDir -Force | Out-Null
        Copy-Item (Join-Path $brand 'AnglerPlan.url') $deskDir -Force
        Copy-Item (Join-Path $brand 'ListSnap.url') $deskDir -Force
        # Welcome page (opened once at first logon by the unattended file)
        New-Item -ItemType Directory -Path "${winLetter}:\Welcome" -Force | Out-Null
        Copy-Item (Join-Path $brand 'welcome.html') "${winLetter}:\Welcome\" -Force
        Copy-Item (Join-Path $brand 'wallpaper.jpg') "${winLetter}:\Welcome\" -Force
        # Wallpaper into the Windows wallpaper folder
        Copy-Item (Join-Path $brand 'wallpaper.jpg') "${winLetter}:\Windows\Web\Wallpaper\AnglerPlan.jpg" -Force
        # OEM logo (shown in Settings > System > About)
        $oobeDir = "${winLetter}:\Windows\System32\oobe\info"
        New-Item -ItemType Directory -Path $oobeDir -Force | Out-Null
        Copy-Item (Join-Path $brand 'logo.bmp') $oobeDir -Force
        # Default wallpaper for new users (offline Default-profile hive)
        try {
            reg load 'HKLM\OFFDEF' "${winLetter}:\Users\Default\NTUSER.DAT" | Out-Null
            reg add 'HKLM\OFFDEF\Control Panel\Desktop' /v Wallpaper /t REG_SZ /d 'C:\Windows\Web\Wallpaper\AnglerPlan.jpg' /f | Out-Null
            reg add 'HKLM\OFFDEF\Control Panel\Desktop' /v WallpaperStyle /t REG_SZ /d '10' /f | Out-Null
            reg add 'HKLM\OFFDEF\Control Panel\Desktop' /v TileWallpaper /t REG_SZ /d '0' /f | Out-Null
            reg unload 'HKLM\OFFDEF' | Out-Null
        } catch {
            reg unload 'HKLM\OFFDEF' 2>$null | Out-Null
            Write-Host 'Note: default wallpaper registry skipped.' -ForegroundColor Yellow
        }
        Write-Host 'Branding added: desktop shortcuts (AnglerPlan, ListSnap), welcome page, wallpaper, OEM info.'
    } catch {
        Write-Host "Note: branding step skipped ($($_.Exception.Message))" -ForegroundColor Yellow
    }
} else {
    Write-Host 'Branding skipped (no Branding folder or -NoBranding).'
}

# --- 9. Optional installers folder ---
$inst = Join-Path $root 'Installers'
if ((Test-Path $inst) -and (Get-ChildItem $inst -File | Where-Object { $_.Extension -in '.exe','.msi' })) {
    New-Item -ItemType Directory -Path "${winLetter}:\Installers" -Force | Out-Null
    Get-ChildItem $inst -File | Where-Object { $_.Extension -in '.exe','.msi' } | Copy-Item -Destination "${winLetter}:\Installers\" -Force
    Write-Host 'Installers copied to the new system at C:\Installers'
}

Dismount-DiskImage -ImagePath $IsoPath | Out-Null

Write-Host "`nDONE - pre-install finished." -ForegroundColor Green
Write-Host 'Next steps:'
Write-Host '1. Safely eject the USB drive. Do NOT boot it on this PC.'
Write-Host '2. Fit the drive into the target laptop.'
Write-Host '3. In the laptop BIOS: UEFI boot ON, Secure Boot ON (or OFF on very old machines), SATA = AHCI.'
Write-Host '4. Power on and wait. It finishes by itself and logs in as ABC / 000000 on the desktop.'
pause

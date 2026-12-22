# Make-InstallUSB.ps1 - Mode B: build a bootable Windows 10/11 INSTALL USB stick.
# Plug it into the target PC, boot from USB, Setup installs unattended onto the
# PC's internal Disk 0 (which is WIPED by the unattended file), and first boot
# finishes as local admin ABC with a BLANK password.
#
# Run on a working Windows 10/11 PC, as Administrator.
# The USB stick WILL BE COMPLETELY ERASED. Safety: USB-bus disks only + YES confirm.
# FAT32 is used so every UEFI firmware can boot it; a >4 GB install.wim is
# split into .swm parts automatically (Windows Setup reads them natively).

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
if (-not $isAdmin) { Write-Host 'Please run as Administrator.' -ForegroundColor Red; pause; exit 1 }

# --- 2. ISO + edition (validated, same logic as the pre-install script) ---
if (-not $IsoPath) { $IsoPath = Read-Host 'Step 1 - Full path to the Windows 10/11 ISO file' }
$IsoPath = $IsoPath.Trim().Trim('"')
if (-not (Test-Path $IsoPath)) { Write-Host "ISO not found: $IsoPath" -ForegroundColor Red; pause; exit 1 }
$img = Mount-DiskImage -ImagePath $IsoPath -PassThru
$src = ($img | Get-Volume).DriveLetter + ':'
$wim = "$src\sources\install.wim"
if (-not (Test-Path $wim)) { $wim = "$src\sources\install.esd" }
if (-not (Test-Path $wim)) { Write-Host 'Not a Windows install ISO (sources\install.wim/esd missing).' -ForegroundColor Red; pause; exit 1 }
$wimInfo = dism /Get-WimInfo /WimFile:$wim | Out-String
$validIndexes = [regex]::Matches($wimInfo, 'Index\s*:\s*(\d+)') | ForEach-Object { [int]$_.Groups[1].Value }
if (-not $validIndexes) { Write-Host 'Could not read editions from this ISO. Stopped.' -ForegroundColor Red; pause; exit 1 }
if ($validIndexes.Count -eq 1) {
    $EditionIndex = $validIndexes[0]
    Write-Host "Only ONE edition in this ISO - auto-selected Index $EditionIndex."
} elseif ($EditionIndex -notin $validIndexes) {
    Write-Host $wimInfo
    do {
        $pick = Read-Host "Step 2 - Type an Index number FROM THE LIST (valid: $($validIndexes -join ', '))"
        $EditionIndex = 0; [void][int]::TryParse($pick, [ref]$EditionIndex)
    } while ($EditionIndex -notin $validIndexes)
}
$imgInfo = dism /Get-WimInfo /WimFile:$wim /Index:$EditionIndex | Out-String
$imgLang = 'en-US'
if ($imgInfo -match 'Languages\s*:\s*([a-z]{2,3}-[A-Z]{2})') { $imgLang = $Matches[1] }
$isWin11 = $imgInfo -match 'Windows 11'
$osName = if ($isWin11) { 'Windows 11' } elseif ($imgInfo -match 'Windows 10') { 'Windows 10' } else { 'Windows' }
Write-Host "Detected OS: $osName, language: $imgLang"

# --- 3. Pick target USB disk (USB bus only) ---
$usbDisks = Get-Disk | Where-Object { $_.BusType -eq 'USB' }
if (-not $usbDisks) { Write-Host 'No USB disk found. Plug in the USB stick first.' -ForegroundColor Red; pause; exit 1 }
$usbDisks | Format-Table Number, FriendlyName, @{N='SizeGB';E={[math]::Round($_.Size/1GB,1)}} | Out-Host
if ($DiskNumber -ge 0) { $diskNum = $DiskNumber; Write-Host "Target USB pre-selected by the app: Disk $diskNum" }
else { $diskNum = [int](Read-Host 'Step 3 - Type the NUMBER of the USB stick to ERASE') }
$disk = Get-Disk -Number $diskNum
if ($disk.BusType -ne 'USB') { Write-Host "Disk $diskNum is NOT a USB disk. Stopped for safety." -ForegroundColor Red; pause; exit 1 }
if ($disk.Size -lt 8GB) { Write-Host 'This USB stick is under 8 GB - too small for Windows install media. Stopped.' -ForegroundColor Red; pause; exit 1 }
if ($AutoConfirm) {
    Write-Host "Erase confirmed in the app for Disk $diskNum ($($disk.FriendlyName)). Continuing."
} else {
    $ans = Read-Host "WARNING: Disk $diskNum ($($disk.FriendlyName), $([math]::Round($disk.Size/1GB,1)) GB) will be ERASED. Type YES to continue"
    if ($ans -ne 'YES') { Write-Host 'Cancelled.'; Dismount-DiskImage -ImagePath $IsoPath | Out-Null; exit 0 }
}

# --- 4. Partition the stick: GPT, one FAT32 partition ---
Write-Host "`nFormatting the USB stick (FAT32, UEFI bootable)..."
Get-Disk -Number $diskNum | Get-Partition -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.DriveLetter) { Remove-PartitionAccessPath -DiskNumber $diskNum -PartitionNumber $_.PartitionNumber -AccessPath ($_.DriveLetter + ':\') -ErrorAction SilentlyContinue }
}
Set-Disk -Number $diskNum -IsOffline $false -ErrorAction SilentlyContinue
Set-Disk -Number $diskNum -IsReadOnly $false -ErrorAction SilentlyContinue
Clear-Disk -Number $diskNum -RemoveData -RemoveOEM -Confirm:$false
if ((Get-Disk -Number $diskNum).PartitionStyle -eq 'RAW') {
    Initialize-Disk -Number $diskNum -PartitionStyle GPT -Confirm:$false | Out-Null
}
$part = New-Partition -DiskNumber $diskNum -UseMaximumSize -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}' -AssignDriveLetter
Format-Volume -Partition $part -FileSystem FAT32 -NewFileSystemLabel 'WINSETUP' -Confirm:$false | Out-Null
$usb = ($part | Get-Volume).DriveLetter + ':'
Write-Host "USB stick ready at $usb"

# --- 5. Copy the ISO contents (splitting a >4 GB image for FAT32) ---
Write-Host "`nCopying install files (this takes a while)..."
robocopy $src $usb /E /XF install.wim install.esd /NJH /NJS /NDL /NP | Out-Null
$stickIndex = $EditionIndex
$wimItem = Get-Item $wim
if ($wimItem.Length -le 4000MB) {
    Copy-Item $wim "$usb\sources\" -Force
    Write-Host 'Image copied as-is (fits FAT32).'
} elseif ($wim -like '*.wim') {
    Write-Host 'install.wim is over 4 GB - splitting into .swm parts for FAT32...'
    dism /Split-Image /ImageFile:$wim /SWMFile:$usb\sources\install.swm /FileSize:3800 /CheckIntegrity
    if ($LASTEXITCODE -ne 0) { Write-Host 'DISM split failed.' -ForegroundColor Red; pause; exit 1 }
} else {
    Write-Host 'install.esd is over 4 GB - exporting to WIM, then splitting (needs ~6 GB free on this PC, takes longer)...'
    $tmpWim = "$env:TEMP\install-split.wim"
    dism /Export-Image /SourceImageFile:$wim /SourceIndex:$EditionIndex /DestinationImageFile:$tmpWim /Compress:max /CheckIntegrity
    if ($LASTEXITCODE -ne 0) { Write-Host 'DISM export failed.' -ForegroundColor Red; pause; exit 1 }
    $stickIndex = 1
    dism /Split-Image /ImageFile:$tmpWim /SWMFile:$usb\sources\install.swm /FileSize:3800 /CheckIntegrity
    Remove-Item $tmpWim -Force -ErrorAction SilentlyContinue
    if ($LASTEXITCODE -ne 0) { Write-Host 'DISM split failed.' -ForegroundColor Red; pause; exit 1 }
    Write-Host 'Note: the stick now contains ONLY the selected edition (that is what was exported).'
}

# --- 6. Unattended file for the USB: base file + windowsPE disk/edition pass ---
$unattend = (Get-Content (Join-Path $root 'autounattend-Win11.xml') -Raw) -replace 'en-US', $imgLang
$pePass = @"
  <settings pass="windowsPE">
    <component name="Microsoft-Windows-International-Core-WinPE" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <SetupUILanguage><UILanguage>$imgLang</UILanguage></SetupUILanguage>
      <InputLocale>$imgLang</InputLocale>
      <SystemLocale>en-CA</SystemLocale>
      <UILanguage>$imgLang</UILanguage>
      <UserLocale>en-CA</UserLocale>
    </component>
    <component name="Microsoft-Windows-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <DiskConfiguration>
        <Disk wcm:action="add">
          <DiskID>0</DiskID>
          <WillWipeDisk>true</WillWipeDisk>
          <CreatePartitions>
            <CreatePartition wcm:action="add"><Order>1</Order><Type>EFI</Type><Size>260</Size></CreatePartition>
            <CreatePartition wcm:action="add"><Order>2</Order><Type>MSR</Type><Size>16</Size></CreatePartition>
            <CreatePartition wcm:action="add"><Order>3</Order><Type>Primary</Type><Extend>true</Extend></CreatePartition>
          </CreatePartitions>
          <ModifyPartitions>
            <ModifyPartition wcm:action="add"><Order>1</Order><PartitionID>1</PartitionID><Format>FAT32</Format><Label>EFI</Label></ModifyPartition>
            <ModifyPartition wcm:action="add"><Order>2</Order><PartitionID>3</PartitionID><Format>NTFS</Format><Label>Windows</Label><Letter>C</Letter></ModifyPartition>
          </ModifyPartitions>
        </Disk>
        <WillShowUI>OnError</WillShowUI>
      </DiskConfiguration>
      <ImageInstall>
        <OSImage>
          <InstallFrom>
            <MetaData wcm:action="add"><Key>/IMAGE/INDEX</Key><Value>$stickIndex</Value></MetaData>
          </InstallFrom>
          <InstallTo><DiskID>0</DiskID><PartitionID>3</PartitionID></InstallTo>
          <WillShowUI>OnError</WillShowUI>
        </OSImage>
      </ImageInstall>
      <UserData><AcceptEula>true</AcceptEula></UserData>
    </component>
  </settings>
</unattend>
"@
$unattend = $unattend -replace '</unattend>', $pePass
Set-Content "$usb\autounattend.xml" $unattend -Encoding UTF8
Write-Host 'Unattended file written to the stick (wipes Disk 0 of the target PC, installs the chosen edition).'

# --- 7. Branding via $OEM$ (optional) ---
$brand = Join-Path $root 'Branding'
if (-not $NoBranding -and (Test-Path $brand)) {
    $oem1 = "$usb\sources\`$OEM`$\`$1"      # -> root of the installed Windows drive
    $oemW = "$usb\sources\`$OEM`$\`$\$"      # -> Windows folder
    New-Item -ItemType Directory -Path "$oem1\Welcome" -Force | Out-Null
    Copy-Item (Join-Path $brand 'welcome.html') "$oem1\Welcome\" -Force
    Copy-Item (Join-Path $brand 'wallpaper.jpg') "$oem1\Welcome\" -Force
    New-Item -ItemType Directory -Path "$oem1\Users\Default\Desktop" -Force | Out-Null
    Copy-Item (Join-Path $brand 'AnglerPlan.url') "$oem1\Users\Default\Desktop\" -Force
    Copy-Item (Join-Path $brand 'ListSnap.url') "$oem1\Users\Default\Desktop\" -Force
    New-Item -ItemType Directory -Path "$oemW\Web\Wallpaper" -Force | Out-Null
    Copy-Item (Join-Path $brand 'wallpaper.jpg') "$oemW\Web\Wallpaper\AnglerPlan.jpg" -Force
    New-Item -ItemType Directory -Path "$oemW\System32\oobe\info" -Force | Out-Null
    Copy-Item (Join-Path $brand 'logo.bmp') "$oemW\System32\oobe\info\" -Force
    Write-Host 'Branding added via $OEM$ (shortcuts, welcome page, wallpaper, OEM logo).'
} else {
    Write-Host 'Branding skipped (no Branding folder or -NoBranding).'
}

Dismount-DiskImage -ImagePath $IsoPath | Out-Null
Write-Host "`nDONE - install USB is ready." -ForegroundColor Green
Write-Host 'Next steps:'
Write-Host '1. Safely eject the USB stick.'
Write-Host '2. Plug it into the target PC, power on, and pick the USB stick in the boot menu (F12 / F8 / Esc, brand-dependent).'
Write-Host '3. WARNING: Setup will WIPE the target PC internal Disk 0 automatically and install by itself.'
Write-Host '4. When it lands on the desktop it is signed in as ABC - no password (blank). Set a password later if you want one.'
pause

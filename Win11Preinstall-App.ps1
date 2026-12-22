# Win11Preinstall-App.ps1 - simple window app for the Win11 pre-installer.
# Only a few choices: 1) ISO file  2) Edition  3) Target USB disk  4) Start.
# The real work is done by Preinstall-Win11.ps1 in a console window so progress is visible.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$core = Join-Path $root 'Preinstall-Win.ps1'
$coreUsb = Join-Path $root 'Make-InstallUSB.ps1'

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Windows 10 / 11 Pre-install (USB drive -> laptop)'
$form.Size = New-Object System.Drawing.Size(640, 530)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10)

function Add-Label($text, $x, $y) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Location = New-Object System.Drawing.Point($x, $y)
    $l.AutoSize = $true; $form.Controls.Add($l); return $l
}

# --- Mode selection ---
[void](Add-Label '1. What do you want to make:' 20 14)
$radPre = New-Object System.Windows.Forms.RadioButton
$radPre.Text = 'Pre-install to a USB hard drive (fit the drive into the laptop afterwards)'
$radPre.Location = New-Object System.Drawing.Point(20, 36)
$radPre.AutoSize = $true; $radPre.Checked = $true
$form.Controls.Add($radPre)
$radUsb = New-Object System.Windows.Forms.RadioButton
$radUsb.Text = 'Bootable install USB stick (boot the target PC from it; it wipes the PC Disk 0)'
$radUsb.Location = New-Object System.Drawing.Point(330, 36)
$radUsb.AutoSize = $true
$form.Controls.Add($radUsb)

# --- 1. ISO ---
[void](Add-Label '2. Select the Windows 10 or 11 ISO file:' 20 56)
$txtIso = New-Object System.Windows.Forms.TextBox
$txtIso.Location = New-Object System.Drawing.Point(20, 83)
$txtIso.Size = New-Object System.Drawing.Size(470, 26)
$txtIso.ReadOnly = $true
$form.Controls.Add($txtIso)
$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = 'Browse...'
$btnBrowse.Location = New-Object System.Drawing.Point(500, 81)
$btnBrowse.Size = New-Object System.Drawing.Size(105, 30)
$form.Controls.Add($btnBrowse)

# --- 2. Edition ---
[void](Add-Label '3. Select edition:' 20 128)
$cmbEdition = New-Object System.Windows.Forms.ComboBox
$cmbEdition.Location = New-Object System.Drawing.Point(20, 155)
$cmbEdition.Size = New-Object System.Drawing.Size(585, 26)
$cmbEdition.DropDownStyle = 'DropDownList'
$form.Controls.Add($cmbEdition)

# --- 3. Target disk ---
[void](Add-Label '4. Select the target USB drive (it will be ERASED):' 20 198)
$cmbDisk = New-Object System.Windows.Forms.ComboBox
$cmbDisk.Location = New-Object System.Drawing.Point(20, 225)
$cmbDisk.Size = New-Object System.Drawing.Size(470, 26)
$cmbDisk.DropDownStyle = 'DropDownList'
$form.Controls.Add($cmbDisk)
$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = 'Refresh'
$btnRefresh.Location = New-Object System.Drawing.Point(500, 223)
$btnRefresh.Size = New-Object System.Drawing.Size(105, 30)
$form.Controls.Add($btnRefresh)

# --- 4. Confirm + Start ---
$chk = New-Object System.Windows.Forms.CheckBox
$chk.Text = 'I understand: the selected drive will be completely erased.'
$chk.Location = New-Object System.Drawing.Point(20, 273)
$chk.AutoSize = $true
$form.Controls.Add($chk)

$chkBrand = New-Object System.Windows.Forms.CheckBox
$chkBrand.Text = 'Add AnglerPlan.com + ListSnap.ai desktop shortcuts and welcome page (free)'
$chkBrand.Location = New-Object System.Drawing.Point(20, 301)
$chkBrand.AutoSize = $true
$chkBrand.Checked = $true
$form.Controls.Add($chkBrand)

$btnStart = New-Object System.Windows.Forms.Button
$btnStart.Text = 'Start Pre-install'
$btnStart.Location = New-Object System.Drawing.Point(20, 338)
$btnStart.Size = New-Object System.Drawing.Size(585, 45)
$btnStart.BackColor = [System.Drawing.Color]::LightGreen
$btnStart.Enabled = $false
$form.Controls.Add($btnStart)

$lblStatus = Add-Label 'Ready.' 20 406
$lblStatus.ForeColor = [System.Drawing.Color]::DarkBlue

# --- state check ---
function Update-State {
    $btnStart.Enabled = ($txtIso.Text -ne '' -and $cmbEdition.SelectedIndex -ge 0 -and $cmbDisk.SelectedIndex -ge 0 -and $chk.Checked)
}
$chk.Add_CheckedChanged({ Update-State })
$cmbEdition.Add_SelectedIndexChanged({ Update-State })
$cmbDisk.Add_SelectedIndexChanged({ Update-State })

# --- disk list ---
$script:diskMap = @{}
function Load-Disks {
    $cmbDisk.Items.Clear(); $script:diskMap = @{}
    $disks = Get-Disk | Where-Object { $_.BusType -eq 'USB' }
    foreach ($d in $disks) {
        $label = "Disk $($d.Number) - $($d.FriendlyName) - $([math]::Round($d.Size/1GB,1)) GB"
        [void]$cmbDisk.Items.Add($label)
        $script:diskMap[$label] = $d.Number
    }
    if ($cmbDisk.Items.Count -eq 0) {
        $lblStatus.Text = 'No USB drive found. Connect the target drive, then click Refresh.'
    } else {
        $lblStatus.Text = "Found $($cmbDisk.Items.Count) USB drive(s). Pick the target one."
        if ($cmbDisk.Items.Count -eq 1) { $cmbDisk.SelectedIndex = 0 }
    }
    Update-State
}
$btnRefresh.Add_Click({ Load-Disks })

# --- ISO + editions ---
$script:editionMap = @{}
$btnBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'ISO files (*.iso)|*.iso'
    $dlg.Title = 'Select Windows 10 or 11 ISO'
    if ($dlg.ShowDialog() -ne 'OK') { return }
    $txtIso.Text = $dlg.FileName
    $cmbEdition.Items.Clear(); $script:editionMap = @{}
    $lblStatus.Text = 'Reading editions from the ISO...'
    $form.Refresh()
    try {
        $img = Mount-DiskImage -ImagePath $dlg.FileName -PassThru
        $src = ($img | Get-Volume).DriveLetter + ':'
        $wim = "$src\sources\install.wim"
        if (-not (Test-Path $wim)) { $wim = "$src\sources\install.esd" }
        $info = dism /Get-WimInfo /WimFile:$wim | Out-String
        $matches = [regex]::Matches($info, 'Index\s*:\s*(\d+)\s+Name\s*:\s*(.+)')
        foreach ($m in $matches) {
            $label = "$($m.Groups[1].Value) - $($m.Groups[2].Value.Trim())"
            [void]$cmbEdition.Items.Add($label)
            $script:editionMap[$label] = [int]$m.Groups[1].Value
        }
        Dismount-DiskImage -ImagePath $dlg.FileName | Out-Null
        if ($cmbEdition.Items.Count -eq 0) { throw 'No editions found in this ISO.' }
        $osGuess = ''
        if ($cmbEdition.Items[0].ToString() -match 'Windows 10') { $osGuess = 'Windows 10' }
        elseif ($cmbEdition.Items[0].ToString() -match 'Windows 11') { $osGuess = 'Windows 11' }
        if ($osGuess -ne '') { $lblStatus.Text = "Detected: $osGuess ISO." }
        if ($cmbEdition.Items.Count -eq 1) {
            $cmbEdition.SelectedIndex = 0
            $lblStatus.Text = 'This ISO has only one edition - auto-selected.'
        } else {
            $lblStatus.Text = 'Pick an edition (Pro is in the list if the ISO has it).'
        }
    } catch {
        $lblStatus.Text = "Could not read this ISO: $($_.Exception.Message)"
        $txtIso.Text = ''
    }
    Update-State
})

# --- Start ---
$btnStart.Add_Click({
    $diskLabel = $cmbDisk.SelectedItem.ToString()
    $diskNum = $script:diskMap[$diskLabel]
    $edLabel = $cmbEdition.SelectedItem.ToString()
    $edIndex = $script:editionMap[$edLabel]
    $msg = "Target drive: $diskLabel`nEdition: $edLabel`n`nThe drive will be ERASED and pre-installed. Continue?"
    $r = [System.Windows.Forms.MessageBox]::Show($msg, 'Confirm', 'YesNo', 'Warning')
    if ($r -ne 'Yes') { return }
    $useCore = if ($radUsb.Checked) { $coreUsb } else { $core }
    $args = "-NoProfile -ExecutionPolicy Bypass -File `"$useCore`" -IsoPath `"$($txtIso.Text)`" -EditionIndex $edIndex -DiskNumber $diskNum -AutoConfirm"
    if (-not $chkBrand.Checked) { $args += ' -NoBranding' }
    Start-Process powershell -Verb RunAs -ArgumentList $args
    $lblStatus.Text = 'Started in a new window. Follow that window; DONE means finished. Do not unplug the drive.'
    $btnStart.Enabled = $false
})

Load-Disks
[void]$form.ShowDialog()

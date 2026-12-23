# Windows hardware and operating system inventory. All results stay in the console.
$ErrorActionPreference = 'Stop'

function Get-InventoryClass {
    param([string]$ClassName, [string]$Filter)

    try {
        if ($Filter) {
            Get-CimInstance -ClassName $ClassName -Filter $Filter
        } else {
            Get-CimInstance -ClassName $ClassName
        }
    } catch {
        Write-Warning "Khong doc duoc ${ClassName}: $($_.Exception.Message)"
    }
}

function Write-Section {
    param([string]$Title)

    Write-Host ""
    Write-Host "=== $Title ===" -ForegroundColor Cyan
}

function Write-Field {
    param([string]$Label, [string]$Value)

    if (-not [string]::IsNullOrWhiteSpace($Value)) {
        Write-Host ('{0,-20} {1}' -f $Label, $Value.Trim())
    }
}

function Format-Size {
    param($Bytes)

    if ($null -ne $Bytes) {
        '{0:N1} GiB' -f ($Bytes / 1GB)
    }
}

$computer = Get-InventoryClass Win32_ComputerSystem
$windows = Get-InventoryClass Win32_OperatingSystem
$board = Get-InventoryClass Win32_BaseBoard
$bios = Get-InventoryClass Win32_BIOS

Write-Section 'MAY TINH VA WINDOWS'
Write-Field 'Ten may' $env:COMPUTERNAME
Write-Field 'Hang / Model' "$($computer.Manufacturer) $($computer.Model)"
Write-Field 'Windows' $windows.Caption
Write-Field 'Build' $windows.BuildNumber
Write-Field 'Kien truc' $windows.OSArchitecture
Write-Field 'Mainboard' "$($board.Manufacturer) $($board.Product)"
Write-Field 'BIOS' $bios.SMBIOSBIOSVersion

Write-Section 'VI XU LY (CPU)'
foreach ($cpu in (Get-InventoryClass Win32_Processor)) {
    Write-Field 'CPU' $cpu.Name
    Write-Field 'Nhan / luong' "$($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"
}

Write-Section 'BO NHO (RAM)'
Write-Field 'Tong RAM' (Format-Size $computer.TotalPhysicalMemory)
foreach ($module in (Get-InventoryClass Win32_PhysicalMemory)) {
    $details = @((Format-Size $module.Capacity), $module.Manufacturer, $module.PartNumber)
    if ($module.ConfiguredClockSpeed) {
        $details += "$($module.ConfiguredClockSpeed) MHz (WMI)"
    }
    Write-Field $module.DeviceLocator (($details -join ' ').Trim())
}

Write-Section 'DO HOA (GPU)'
foreach ($gpu in (Get-InventoryClass Win32_VideoController)) {
    Write-Field 'GPU' $gpu.Name
    Write-Field 'Driver' $gpu.DriverVersion
}

Write-Section 'O DIA VAT LY'
foreach ($disk in (Get-InventoryClass Win32_DiskDrive | Sort-Object Index)) {
    Write-Field "Disk $($disk.Index)" "$($disk.Model) | $(Format-Size $disk.Size)"
}

Write-Section 'DUNG LUONG O DIA WINDOWS'
foreach ($volume in (Get-InventoryClass Win32_LogicalDisk -Filter 'DriveType = 3' | Sort-Object DeviceID)) {
    Write-Field $volume.DeviceID "$(Format-Size $volume.FreeSpace) trong / $(Format-Size $volume.Size) tong"
}

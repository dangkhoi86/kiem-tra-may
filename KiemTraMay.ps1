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
        Write-Warning "Không đọc được ${ClassName}: $($_.Exception.Message)"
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

Write-Section 'MÁY TÍNH VÀ WINDOWS'
Write-Field 'Tên máy' $env:COMPUTERNAME
Write-Field 'Hãng / Mẫu máy' "$($computer.Manufacturer) $($computer.Model)"
Write-Field 'Windows' $windows.Caption
Write-Field 'Số bản dựng' $windows.BuildNumber
Write-Field 'Kiến trúc' $windows.OSArchitecture
Write-Field 'Bo mạch chủ' "$($board.Manufacturer) $($board.Product)"
Write-Field 'BIOS' $bios.SMBIOSBIOSVersion

Write-Section 'VI XỬ LÝ (CPU)'
foreach ($cpu in (Get-InventoryClass Win32_Processor)) {
    Write-Field 'CPU' $cpu.Name
    Write-Field 'Nhân / luồng' "$($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"
}

Write-Section 'BỘ NHỚ (RAM)'
Write-Field 'Tổng RAM' (Format-Size $computer.TotalPhysicalMemory)
foreach ($module in (Get-InventoryClass Win32_PhysicalMemory)) {
    $details = @((Format-Size $module.Capacity), $module.Manufacturer, $module.PartNumber)
    if ($module.ConfiguredClockSpeed) {
        $details += "$($module.ConfiguredClockSpeed) MHz (WMI)"
    }
    Write-Field $module.DeviceLocator (($details -join ' ').Trim())
}

Write-Section 'ĐỒ HỌA (GPU)'
foreach ($gpu in (Get-InventoryClass Win32_VideoController)) {
    Write-Field 'GPU' $gpu.Name
    Write-Field 'Trình điều khiển' $gpu.DriverVersion
}

Write-Section 'Ổ ĐĨA VẬT LÝ'
foreach ($disk in (Get-InventoryClass Win32_DiskDrive | Sort-Object Index)) {
    Write-Field "Ổ đĩa $($disk.Index)" "$($disk.Model) | $(Format-Size $disk.Size)"
}

Write-Section 'DUNG LƯỢNG Ổ ĐĨA WINDOWS'
foreach ($volume in (Get-InventoryClass Win32_LogicalDisk -Filter 'DriveType = 3' | Sort-Object DeviceID)) {
    Write-Field $volume.DeviceID "$(Format-Size $volume.FreeSpace) còn trống / $(Format-Size $volume.Size) tổng"
}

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

function Get-PrimaryDisplayAdapterName {
    try {
        if (-not ('ComputerInventory.DisplayDevices' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

namespace ComputerInventory
{
    public static class DisplayDevices
    {
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct DisplayDevice
        {
            public int Size;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
            public string DeviceName;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string DeviceString;
            public uint StateFlags;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string DeviceId;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string DeviceKey;
        }

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        private static extern bool EnumDisplayDevices(
            string deviceName, uint index, ref DisplayDevice device, uint flags);

        public static string GetPrimaryAdapterName()
        {
            const uint PrimaryDevice = 0x4;
            const uint MirroringDriver = 0x8;

            for (uint index = 0; ; index++)
            {
                var device = new DisplayDevice();
                device.Size = Marshal.SizeOf(typeof(DisplayDevice));
                if (!EnumDisplayDevices(null, index, ref device, 0))
                    return null;

                if ((device.StateFlags & (PrimaryDevice | MirroringDriver)) == PrimaryDevice)
                    return device.DeviceString;
            }
        }
    }
}
'@
        }
        [ComputerInventory.DisplayDevices]::GetPrimaryAdapterName()
    } catch {
        Write-Verbose "Không xác định được card của màn hình chính: $($_.Exception.Message)"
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
$videoControllers = @(Get-InventoryClass Win32_VideoController)
$virtualPciVendor = '^PCI\\VEN_(1234|1414|15AD|1AB8|1AF4|1B36|5853|80EE)&'
$virtualAdapterName = '\b(virtual|vmware|virtualbox|qxl|virtio|parallels|hyper-v|mirroring|remote display|basic render|warp|mumuplayer)\b'
$hardwareGpus = @($videoControllers | Where-Object {
    $_.PNPDeviceID -match '^(PCI|ACPI)\\' -and
    $_.PNPDeviceID -notmatch $virtualPciVendor -and
    $_.Name -notmatch $virtualAdapterName
})

if ($hardwareGpus.Count -eq 0) {
    Write-Field 'GPU' 'Windows không báo GPU phần cứng.'
} else {
    $primaryName = Get-PrimaryDisplayAdapterName
    $primaryCandidates = @($videoControllers | Where-Object {
        $primaryName -and ([string]$_.Name).Trim() -eq $primaryName.Trim()
    })
    if ($primaryCandidates.Count -eq 1 -and $hardwareGpus -contains $primaryCandidates[0]) {
        $primaryGpu = $primaryCandidates[0]
        Write-Field 'GPU màn hình chính' $primaryGpu.Name
        Write-Field 'Trình điều khiển' $primaryGpu.DriverVersion
        $hardwareGpus = @($hardwareGpus | Where-Object { $_ -ne $primaryGpu })
    } else {
        Write-Field 'Màn hình chính' 'Chưa xác định được GPU phần cứng.'
    }

    foreach ($gpu in $hardwareGpus) {
        Write-Field 'GPU phần cứng' $gpu.Name
        Write-Field 'Trình điều khiển' $gpu.DriverVersion
    }
}

Write-Section 'Ổ ĐĨA VẬT LÝ'
foreach ($disk in (Get-InventoryClass Win32_DiskDrive | Sort-Object Index)) {
    Write-Field "Ổ đĩa $($disk.Index)" "$($disk.Model) | $(Format-Size $disk.Size)"
}

Write-Section 'DUNG LƯỢNG Ổ ĐĨA WINDOWS'
foreach ($volume in (Get-InventoryClass Win32_LogicalDisk -Filter 'DriveType = 3' | Sort-Object DeviceID)) {
    Write-Field $volume.DeviceID "$(Format-Size $volume.FreeSpace) còn trống / $(Format-Size $volume.Size) tổng"
}

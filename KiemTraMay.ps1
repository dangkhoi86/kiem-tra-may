# Windows hardware and operating system inventory. All results stay in the console.
$ErrorActionPreference = 'Stop'

function Get-InventoryClass {
    param([string]$ClassName, [string]$Filter, [string]$Namespace = 'root/cimv2', [switch]$Optional)

    try {
        $query = @{ ClassName = $ClassName; Namespace = $Namespace; ErrorAction = 'Stop' }
        if ($Filter) { $query.Filter = $Filter }
        Get-CimInstance @query
    } catch {
        $message = "Không đọc được ${ClassName}: $($_.Exception.Message)"
        if ($Optional) { Write-Verbose $message } else { Write-Warning $message }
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
        Write-Host ('{0,-24} {1}' -f $Label, $Value.Trim())
    }
}

function Format-Size {
    param($Bytes)

    if ($null -ne $Bytes) {
        '{0:0.##} GiB' -f ($Bytes / 1GB)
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

function ConvertFrom-MonitorText {
    param([uint16[]]$Characters)

    (-join ($Characters | Where-Object { $_ -ne 0 } | ForEach-Object { [char]$_ })).Trim()
}

function Get-MonitorSummary {
    $identities = @{}
    $sizes = @{}
    $modes = @{}
    foreach ($monitor in (Get-InventoryClass WmiMonitorID -Namespace 'root/wmi' -Optional)) {
        if ($monitor.Active) { $identities[$monitor.InstanceName] = $monitor }
    }
    foreach ($monitor in (Get-InventoryClass WmiMonitorBasicDisplayParams -Namespace 'root/wmi' -Optional)) {
        if ($monitor.Active) { $sizes[$monitor.InstanceName] = $monitor }
    }
    foreach ($monitor in (Get-InventoryClass WmiMonitorListedSupportedSourceModes -Namespace 'root/wmi' -Optional)) {
        if ($monitor.Active) { $modes[$monitor.InstanceName] = $monitor }
    }

    $brands = @{
        ACR = 'Acer'; AOC = 'AOC'; APP = 'Apple'; AUS = 'ASUS'; AUO = 'AU Optronics'
        BNQ = 'BenQ'; BOE = 'BOE'; DEL = 'Dell'; GSM = 'LG'; HPN = 'HP'; HWP = 'HP'
        LEN = 'Lenovo'; LGD = 'LG Display'; MSI = 'MSI'; PHL = 'Philips'
        SAM = 'Samsung'; SDC = 'Samsung Display'; SNY = 'Sony'; VSC = 'ViewSonic'
    }
    $instances = (@($identities.Keys) + @($sizes.Keys) + @($modes.Keys)) | Sort-Object -Unique
    foreach ($instance in $instances) {
        $identity = $identities[$instance]
        $manufacturer = ConvertFrom-MonitorText $identity.ManufacturerName
        $model = ConvertFrom-MonitorText $identity.UserFriendlyName
        if (-not $model -and $instance -match '^DISPLAY\\([^\\]+)\\') { $model = $Matches[1] }

        $brand = if ($brands.ContainsKey($manufacturer)) { $brands[$manufacturer] } else { $manufacturer }
        $details = @(($brand, $model | Where-Object { $_ }) -join ' ')

        $mode = $null
        $listedModes = $modes[$instance]
        if ($null -ne $listedModes.PreferredMonitorSourceModeIndex -and
            $listedModes.PreferredMonitorSourceModeIndex -lt @($listedModes.MonitorSourceModes).Count) {
            $mode = $listedModes.MonitorSourceModes[$listedModes.PreferredMonitorSourceModeIndex]
        }

        $widthMm = $mode.HorizontalImageSize
        $heightMm = $mode.VerticalImageSize
        if (-not ($widthMm -and $heightMm)) {
            $widthMm = 10 * $sizes[$instance].MaxHorizontalImageSize
            $heightMm = 10 * $sizes[$instance].MaxVerticalImageSize
        }
        if ($widthMm -and $heightMm) {
            $diagonal = [Math]::Sqrt($widthMm * $widthMm + $heightMm * $heightMm) / 25.4
            $details += ('khoảng {0:0.0} inch' -f $diagonal)
        }
        if ($mode.HorizontalActivePixels -and $mode.VerticalActivePixels) {
            $details += "$($mode.HorizontalActivePixels) × $($mode.VerticalActivePixels) (ưu tiên)"
        }
        ($details | Where-Object { $_ }) -join '  |  '
    }
}

$computer = Get-InventoryClass Win32_ComputerSystem
$windows = Get-InventoryClass Win32_OperatingSystem
$board = Get-InventoryClass Win32_BaseBoard
$assetTag = Get-InventoryClass Win32_SystemEnclosure -Optional |
    ForEach-Object { ([string]$_.SMBIOSAssetTag).Trim() } |
    Where-Object { $_ -and $_ -notmatch '^(0+|none|unknown|not specified|no asset tag|default string|to be filled by o\.e\.m\.?)$' } |
    Select-Object -First 1
$computerType = switch ($computer.PCSystemType) {
    1 { 'CPU (máy bàn)' }
    2 { 'Laptop' }
    3 { 'Máy trạm' }
    default { 'Máy tính' }
}

Write-Section 'THÔNG TIN TÀI SẢN'
Write-Field 'STT' '1'
Write-Field 'Loại' $computerType
if (-not $assetTag) { $assetTag = 'Chưa có trong BIOS' }
Write-Field 'Mã tài sản' $assetTag
Write-Field 'Hãng' "$($computer.Manufacturer) $($computer.Model)"
Write-Field 'Hệ điều hành (OS)' $windows.Caption
foreach ($cpu in (Get-InventoryClass Win32_Processor)) { Write-Field 'CPU' $cpu.Name }
Write-Field 'Mainboard' "$($board.Manufacturer) $($board.Product)"

$memoryTypes = @{
    '20' = 'DDR'; '21' = 'DDR2'; '24' = 'DDR3'; '26' = 'DDR4'
    '27' = 'LPDDR'; '28' = 'LPDDR2'; '29' = 'LPDDR3'; '30' = 'LPDDR4'
    '34' = 'DDR5'; '35' = 'LPDDR5'
}
$installedMemory = 0
foreach ($module in (Get-InventoryClass Win32_PhysicalMemory)) {
    $installedMemory += $module.Capacity
    $memoryType = $memoryTypes[[string]$module.SMBIOSMemoryType]
    $details = @($module.Manufacturer, (Format-Size $module.Capacity), $memoryType)
    Write-Field 'RAM' (($details | Where-Object { $_ }) -join ' ')
}
if (-not $installedMemory) { $installedMemory = $computer.TotalPhysicalMemory }
if ($installedMemory) { Write-Field 'Tổng RAM' (Format-Size $installedMemory) }

$videoControllers = @(Get-InventoryClass Win32_VideoController)
$virtualPciVendor = '^PCI\\VEN_(1234|1414|15AD|1AB8|1AF4|1B36|5853|80EE)&'
$virtualAdapterName = '\b(virtual|vmware|virtualbox|qxl|virtio|parallels|hyper-v|mirroring|remote display|basic render|warp|mumuplayer)\b'
$hardwareGpus = @($videoControllers | Where-Object {
    $_.PNPDeviceID -match '^(PCI|ACPI)\\' -and
    $_.PNPDeviceID -notmatch $virtualPciVendor -and
    $_.Name -notmatch $virtualAdapterName
})

if ($hardwareGpus.Count -eq 0) {
    Write-Field 'GPU (VGA)' 'Windows không báo GPU phần cứng.'
} else {
    $primaryName = Get-PrimaryDisplayAdapterName
    $primaryCandidates = @($videoControllers | Where-Object {
        $primaryName -and ([string]$_.Name).Trim() -eq $primaryName.Trim()
    })
    if ($primaryCandidates.Count -eq 1 -and $hardwareGpus -contains $primaryCandidates[0]) {
        $primaryGpu = $primaryCandidates[0]
        Write-Field 'GPU (VGA)' "$($primaryGpu.Name) (màn hình chính)"
        $hardwareGpus = @($hardwareGpus | Where-Object { $_ -ne $primaryGpu })
    }
    foreach ($gpu in $hardwareGpus) {
        Write-Field 'GPU (VGA)' $gpu.Name
    }
}

try {
    $physicalDisks = @(Get-PhysicalDisk -ErrorAction Stop)
} catch {
    $physicalDisks = @()
    Write-Verbose $_.Exception.Message
}
if (-not $physicalDisks.Count) {
    $physicalDisks = @(Get-InventoryClass Win32_DiskDrive | Sort-Object Index)
}
foreach ($disk in $physicalDisks) {
    $model = if ($disk.FriendlyName) { $disk.FriendlyName } else { $disk.Model }
    $size = if ($disk.Size) { '{0:0} GB' -f ($disk.Size / 1e9) }
    $details = @($model, $size)
    if ($disk.MediaType -in 'SSD', 'HDD', 'SCM') { $details += $disk.MediaType }
    if ($disk.BusType -and $disk.BusType -notin 'Unknown', 'Unspecified') { $details += $disk.BusType }
    Write-Field 'Ổ cứng (SSD / NVMe)' (($details | Where-Object { $_ }) -join '  |  ')
}

$monitorNumber = 0
foreach ($monitor in (Get-MonitorSummary)) {
    if ([string]::IsNullOrWhiteSpace($monitor)) { continue }
    $monitorNumber++
    Write-Field "Màn hình $monitorNumber" $monitor
}
if (-not $monitorNumber) {
    Write-Field 'Màn hình' 'Windows chưa cung cấp thông số màn hình.'
}

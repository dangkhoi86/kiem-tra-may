# Keep the inventory source compatible with Windows PowerShell's -File mode.
$url = 'https://raw.githubusercontent.com/dangkhoi86/kiem-tra-may/main/KiemTraMay.ps1'
$inventorySource = Invoke-RestMethod -Uri $url -ErrorAction Stop
& ([scriptblock]::Create($inventorySource.TrimStart([char]0xFEFF)))

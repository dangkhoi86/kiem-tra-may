# Keep the inventory source compatible with Windows PowerShell's -File mode.
$url = 'https://raw.githubusercontent.com/dangkhoi86/kiem-tra-may/e4d0c94ad416880722d247537fed558b4984fd5b/KiemTraMay.ps1'
$inventorySource = Invoke-RestMethod -Uri $url -ErrorAction Stop
& ([scriptblock]::Create($inventorySource.TrimStart([char]0xFEFF)))


Install-Module ps2exe

$embedFiles = @(
    "Conn.rdp"
    ".philh_myftp_biz\philh_myftp_biz.psm1"
    ".philh_myftp_biz\src\CredMgr.cs"
    ".philh_myftp_biz\src\User.psm1"
)

$embedMap = @{}
foreach ($file in $embedFiles) {
    $embedMap["%TEMP%\RDPSC\$file"] = Join-Path $PSScriptRoot $file
}

Invoke-ps2exe `
    -inputFile "$PSScriptRoot\run.ps1" `
    -outputFile "$PSScriptRoot\run.exe" `
    -embedFiles $embedMap


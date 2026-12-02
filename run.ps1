if (-not $PSScriptRoot) {
    $PSScriptRoot = Join-Path $env:TEMP "RDPSC"
}
Import-Module "$PSScriptRoot\.philh_myftp_biz\philh_myftp_biz.psm1" -Force
Add-Type -AssemblyName Microsoft.VisualBasic

$HostName = [Microsoft.VisualBasic.Interaction]::InputBox(
    "Enter the address of the remote computer:",
    "RDP Shadow Client",
    "philh.myftp.biz"
)

$Target        = "TERMSRV/$HostName"
$RdpFile       = "$PSScriptRoot\Conn.rdp"

$Cred = $philh_myftp_biz.CredMgr::GetCred($Target)
if (-not $Cred) {

    $InputCred = Get-Credential -Message "Enter Credentials for $Target"

    $philh_myftp_biz.CredMgr::SaveCred(
        $Target, 
        $InputCred.UserName, 
        $InputCred.GetNetworkCredential().Password
    )
    $Cred = $philh_myftp_biz.CredMgr::GetCred($Target)

}

$Session = $philh_myftp_biz.User.'Get-Quser'($HostName) `
    | Where-Object UserName -like $Cred.UserName `
    | Select-Object -First 1

$MstscArgs = @(
    "/v:$HostName"
)

if ($Session -and $Session.State -ne 'Disc') {
    Write-Host "Shadowing Session $($Session.Id) ..."
    $MstscArgs += @(
        "/shadow:" + $Session.Id
        "/control"
        "/noConsentPrompt"
    )
} else {
    Write-Host "Starting Session ..."
    $MstscArgs += $RdpFile
}

reg.exe `
    add "HKLM\Software\Policies\Microsoft\Windows NT\Terminal Services\Client" `
    /v RedirectionWarningDialogVersion `
    /t REG_DWORD `
    /d 1 `
    /f

Start-Process "mstsc.exe" -ArgumentList $MstscArgs

Import-Module "$PSScriptRoot\.philh_myftp_biz\philh_myftp_biz.psm1" -Force

$HostName      = "philh.myftp.biz"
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

$env:SSH_TEMP_PASS       = $Cred.Password
$env:SSH_ASKPASS         = "$PSScriptRoot\askpass.cmd"
$env:SSH_ASKPASS_REQUIRE = "force"
$env:DISPLAY             = "dummy:0"

try {
    $RemoteOutput = ssh.exe `
        '-o' 'ConnectTimeout=10' `
        ($Cred.UserName+'@'+$HostName) `
        'qwinsta'
} finally {
    Remove-Item Env:\SSH_TEMP_PASS -ErrorAction SilentlyContinue
    Remove-Item Env:\SSH_ASKPASS -ErrorAction SilentlyContinue
    Remove-Item Env:\SSH_ASKPASS_REQUIRE -ErrorAction SilentlyContinue
    Remove-Item Env:\DISPLAY -ErrorAction SilentlyContinue
}

$MstscArgs = @()

$ActiveLine = $RemoteOutput | Select-String '\bActive\b' | Select-Object -First 1

if ($ActiveLine -and ($ActiveLine -match '\s+(\d+)\s+Active')) {
    $SessionId = $Matches[1]
    Write-Host "Shadowing Session $SessionId ..."
    $MstscArgs += @(
        "/v:$HostName"
        "/shadow:$SessionId"
        "/control"
        "/noConsentPrompt"
    )
} else {
    Write-Host "Starting Session ..."
    $MstscArgs += $RdpFile
}

Start-Process "mstsc.exe" -ArgumentList $MstscArgs

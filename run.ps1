
$HostName = "philh.myftp.biz"
$User     = "Administrator"
$RdpFile  = "$PSScriptRoot\Conn.rdp"

# Run qwinsta remotely via SSH and filter for an Active session
$RemoteOutput = ssh.exe `
    '-o' 'BatchMode=yes' `
    '-o' 'ConnectTimeout=5' `
    "$User@$HostName" `
    'qwinsta'

$ActiveLine = $RemoteOutput | Select-String "\bActive\b" | Select-Object -First 1

$MstscArgs = @()

if ($ActiveLine -and ($ActiveLine -match '\s+(\d+)\s+Active')) {
    # Extract the numeric Session ID from the qwinsta output
    $SessionId = $Matches[1]
    Write-Host "Active session found (ID: $SessionId). Shadowing..."
    $MstscArgs += @(
        "/v:$HostName"
        "/shadow:$SessionId"
        "/control"
        "/noConsentPrompt"
    )
} else {
    Write-Host "No active session found. Launching standard RDP..."
    $MstscArgs += $RdpFile
}

Start-Process "mstsc.exe" -ArgumentList $MstscArgs


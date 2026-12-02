$HostName = "philh.myftp.biz"
$Target   = "TERMSRV/$HostName"
$RdpFile  = "$PSScriptRoot\Conn.rdp"

if (-not ("CredManager" -as [type])) {
    Add-Type -Path "$PSScriptRoot\CredManager.cs"
}

# 2. Read existing RDP credential or prompt & save if missing
$Cred = [CredManager]::GetCred($Target)

if (-not $Cred -or [string]::IsNullOrEmpty($Cred.UserName)) {
    Write-Host "No saved RDP credentials found for $Target."
    $InputCred = Get-Credential -Message "Enter Active Directory credentials for $HostName (e.g. DOMAIN\User)"
    if (-not $InputCred) { exit 1 }

    $User = $InputCred.UserName
    $Pass = $InputCred.GetNetworkCredential().Password

    if ([CredManager]::SaveCred($Target, $User, $Pass)) {
        Write-Host "Saved credentials to Windows Credential Manager ($Target)."
    } else {
        Write-Warning "Failed to save credentials to Credential Manager."
    }
    $Cred = [CredManager]::GetCred($Target)
}

$User = $Cred.UserName
$Pass = $Cred.Password

# 3. Create a temporary SSH_ASKPASS helper script to supply the password non-interactively
$AskPassScript = Join-Path $env:TEMP "ssh_askpass_$([guid]::NewGuid().ToString('N')).cmd"
# Escape percent signs for batch file safety
$EscapedPass = $Pass -replace '%', '%%'
Set-Content -Path $AskPassScript -Value "@echo off`r`necho $EscapedPass" -Encoding ASCII

$env:SSH_ASKPASS = $AskPassScript
$env:SSH_ASKPASS_REQUIRE = "force"
$env:DISPLAY = "dummy:0"

try {
    $RemoteOutput = ssh.exe `
        '-o' 'ConnectTimeout=10' `
        "$User@$HostName" `
        'qwinsta'
    $SshExitCode = $LASTEXITCODE
} finally {
    # Immediately clean up the temporary askpass script and env vars
    Remove-Item -Path $AskPassScript -Force -ErrorAction SilentlyContinue
    Remove-Item Env:\SSH_ASKPASS -ErrorAction SilentlyContinue
    Remove-Item Env:\SSH_ASKPASS_REQUIRE -ErrorAction SilentlyContinue
    Remove-Item Env:\DISPLAY -ErrorAction SilentlyContinue
}

# 4. Launch Shadow RDP if an active session exists, otherwise launch standard .rdp
$MstscArgs = @()

if ($SshExitCode -ne 0) {
    Write-Warning "SSH connection failed (exit code $SshExitCode). Falling back to standard RDP..."
    $MstscArgs += "`"$RdpFile`""
} else {
    $ActiveLine = $RemoteOutput | Select-String '\bActive\b' | Select-Object -First 1

    if ($ActiveLine -and ($ActiveLine -match '\s+(\d+)\s+Active')) {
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
        $MstscArgs += "`"$RdpFile`""
    }
}

Start-Process "mstsc.exe" -ArgumentList $MstscArgs


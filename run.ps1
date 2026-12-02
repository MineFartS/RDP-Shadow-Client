$HostName      = "philh.myftp.biz"
$Target        = "TERMSRV/$HostName"
$RdpFile       = "$PSScriptRoot\Conn.rdp"
$AskPassScript = "$PSScriptRoot\askpass.cmd"

$ClassName = "CredManager_$([guid]::NewGuid().ToString('N'))"
$CSharpCode = (Get-Content "$PSScriptRoot\CredManager.cs" -Raw) -replace '\bCredManager\b', $ClassName
Add-Type -TypeDefinition $CSharpCode
$CredMgr = [type]$ClassName

# 2. Read existing RDP credential or prompt & save if missing
$Cred = $CredMgr::GetCred($Target)

if (-not $Cred) {
    Write-Host "No saved RDP credentials found for $Target."
    $InputCred = Get-Credential -Message "Enter Active Directory credentials for $HostName (e.g. DOMAIN\User)"
    if (-not $InputCred) { exit 1 }

    $User = $InputCred.UserName
    $Pass = $InputCred.GetNetworkCredential().Password

    if ($CredMgr::SaveCred($Target, $User, $Pass)) {
        Write-Host "Saved credentials to Windows Credential Manager ($Target)."
    } else {
        Write-Warning "Failed to save credentials to Credential Manager."
    }
    $Cred = $CredMgr::GetCred($Target)
}

$User = $Cred.UserName

# 3. Supply password via permanent askpass.cmd and transient environment variable
$env:SSH_TEMP_PASS       = $Cred.Password
$env:SSH_ASKPASS         = $AskPassScript
$env:SSH_ASKPASS_REQUIRE = "force"
$env:DISPLAY             = "dummy:0"

try {
    $RemoteOutput = ssh.exe `
        '-o' 'ConnectTimeout=10' `
        "$User@$HostName" `
        'qwinsta'
    $SshExitCode = $LASTEXITCODE
} finally {
    Remove-Item Env:\SSH_TEMP_PASS -ErrorAction SilentlyContinue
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

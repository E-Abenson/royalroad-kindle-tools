#requires -Version 5.1
<#
Dropbox Test Uploader: one-time Windows authorization and Kindle config transfer.
Dropbox refresh tokens stay in this Windows user's LocalAppData folder.
The transfer page is temporary and intended only for trusted private Wi-Fi.
#>
$ErrorActionPreference = 'Stop'
$AppKey = 'qvov9nlzw9d19u9'
$Destination = '/Kindle tests'
$ConfigDirectory = Join-Path $env:LOCALAPPDATA 'E-Abenson\Dropbox-Test-Uploader'
$ConfigPath = Join-Path $ConfigDirectory 'dropbox-uploader.conf'
$CrLf = [string][char]13 + [string][char]10

function ConvertTo-Base64Url {
    param([byte[]]$Bytes)
    [Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

function Encode-FormValue {
    param([string]$Value)
    [Uri]::EscapeDataString($Value)
}

function Test-ExistingConfig {
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        return $false
    }
    try {
        $lines = [IO.File]::ReadAllLines($ConfigPath)
        return ($lines.Count -ge 3 -and
                $lines[0] -eq $AppKey -and
                $lines[1].Length -ge 20 -and
                $lines[1].IndexOfAny([char[]]@([char]10, [char]13)) -lt 0 -and
                $lines[2].StartsWith('/'))
    }
    catch {
        return $false
    }
}

function Set-ConfigPermissions {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $directoryGrant = '{0}:(OI)(CI)F' -f $identity
    $fileGrant = '{0}:(F)' -f $identity
    $icacls = Join-Path $env:SystemRoot 'System32\icacls.exe'
    & $icacls $ConfigDirectory '/inheritance:r' '/grant:r' $directoryGrant '/Q' | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw 'Windows could not restrict the Dropbox configuration folder to your account.'
    }
    & $icacls $ConfigPath '/inheritance:r' '/grant:r' $fileGrant '/Q' | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw 'Windows could not restrict the saved Dropbox configuration to your account.'
    }
}

function New-DropboxConfig {
    Write-Host ''
    Write-Host 'Opening Dropbox in your normal Windows browser...' -ForegroundColor Cyan
    Write-Host 'Sign in there and approve the Dropbox Test Uploader.' -ForegroundColor Cyan

    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $verifierBytes = New-Object byte[] 32
        $rng.GetBytes($verifierBytes)
        $verifier = ConvertTo-Base64Url $verifierBytes
    }
    finally {
        $rng.Dispose()
    }

    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $challenge = ConvertTo-Base64Url ($sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verifier)))
    }
    finally {
        $sha.Dispose()
    }

    $parameters = [ordered]@{
        client_id = $AppKey
        response_type = 'code'
        token_access_type = 'offline'
        code_challenge = $challenge
        code_challenge_method = 'S256'
        scope = 'files.content.write'
    }
    $query = foreach ($entry in $parameters.GetEnumerator()) {
        (Encode-FormValue ([string]$entry.Key)) + '=' + (Encode-FormValue ([string]$entry.Value))
    }
    $authUrl = 'https://www.dropbox.com/oauth2/authorize?' + ($query -join '&')
    Start-Process $authUrl

    Write-Host ''
    Write-Host 'After approval, Dropbox displays a one-time authorization code.' -ForegroundColor Yellow
    $authorizationCode = (Read-Host 'Paste the code from the browser here').Trim()
    if ([string]::IsNullOrWhiteSpace($authorizationCode)) {
        throw 'No authorization code was entered.'
    }

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $form = @(
        'code=' + (Encode-FormValue $authorizationCode)
        'grant_type=authorization_code'
        'client_id=' + (Encode-FormValue $AppKey)
        'code_verifier=' + (Encode-FormValue $verifier)
    ) -join '&'

    Write-Host 'Exchanging the one-time code with Dropbox...' -ForegroundColor Cyan
    $tokenResponse = Invoke-RestMethod -Uri 'https://api.dropbox.com/oauth2/token' -Method Post -ContentType 'application/x-www-form-urlencoded' -Body $form -TimeoutSec 60
    $refreshToken = [string]$tokenResponse.refresh_token
    if ($refreshToken.Length -lt 20 -or $refreshToken.Contains([string][char]10) -or $refreshToken.Contains([string][char]13)) {
        throw 'Dropbox did not return a valid refresh token. Check the app settings and try again.'
    }

    New-Item -ItemType Directory -Path $ConfigDirectory -Force | Out-Null
    $configText = @($AppKey, $refreshToken, $Destination) -join [Environment]::NewLine
    $configText += [Environment]::NewLine
    $temporaryPath = $ConfigPath + '.new'
    [IO.File]::WriteAllText($temporaryPath, $configText, ([System.Text.UTF8Encoding]::new($false)))
    Move-Item -LiteralPath $temporaryPath -Destination $ConfigPath -Force
    Set-ConfigPermissions
    Write-Host 'Dropbox authorization saved privately on this PC.' -ForegroundColor Green
}

function Get-PrivateLanIPv4 {
    $addresses = @()
    foreach ($adapter in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($adapter.OperationalStatus -ne [Net.NetworkInformation.OperationalStatus]::Up) {
            continue
        }
        foreach ($unicast in $adapter.GetIPProperties().UnicastAddresses) {
            $address = $unicast.Address
            if ($address.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) {
                continue
            }
            $value = $address.ToString()
            if ($value -match '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)') {
                $addresses += $value
            }
        }
    }
    @($addresses | Sort-Object -Unique)
}

function Read-HttpRequest {
    param([IO.Stream]$Stream)

    $headerBytes = New-Object 'System.Collections.Generic.List[byte]'
    while ($headerBytes.Count -lt 8192) {
        $nextByte = $Stream.ReadByte()
        if ($nextByte -lt 0) {
            return $null
        }
        [void]$headerBytes.Add([byte]$nextByte)
        $count = $headerBytes.Count
        if ($count -ge 4 -and
            $headerBytes[$count - 4] -eq 13 -and
            $headerBytes[$count - 3] -eq 10 -and
            $headerBytes[$count - 2] -eq 13 -and
            $headerBytes[$count - 1] -eq 10) {
            break
        }
    }

    if ($headerBytes.Count -ge 8192) {
        return $null
    }

    $headerText = [Text.Encoding]::ASCII.GetString($headerBytes.ToArray())
    $headerText = $headerText.Substring(0, $headerText.Length - 4)
    $headerLines = $headerText -split [regex]::Escape($script:CrLf)
    $requestParts = $headerLines[0].Split(' ')
    if ($requestParts.Count -lt 2) {
        return $null
    }

    $contentLength = 0
    foreach ($line in ($headerLines | Select-Object -Skip 1)) {
        if ($line -match '^Content-Length:\s*(\d+)') {
            $contentLength = [int]$Matches[1]
        }
    }
    if ($contentLength -gt 2048) {
        return $null
    }

    $bodyBytes = New-Object byte[] $contentLength
    $offset = 0
    while ($offset -lt $contentLength) {
        $readCount = $Stream.Read($bodyBytes, $offset, $contentLength - $offset)
        if ($readCount -le 0) {
            return $null
        }
        $offset += $readCount
    }

    [pscustomobject]@{
        Method = $requestParts[0]
        Target = $requestParts[1]
        Body = [Text.Encoding]::UTF8.GetString($bodyBytes)
    }
}

function Send-HttpResponse {
    param(
        [IO.Stream]$Stream,
        [int]$Status,
        [string]$Reason,
        [string]$ContentType,
        [byte[]]$Body,
        [string]$ExtraHeader = ''
    )

    $headerText = 'HTTP/1.1 ' + $Status + ' ' + $Reason + $script:CrLf +
        'Content-Type: ' + $ContentType + $script:CrLf +
        'Content-Length: ' + $Body.Length + $script:CrLf +
        'Cache-Control: no-store' + $script:CrLf +
        'Connection: close' + $script:CrLf
    if (-not [string]::IsNullOrWhiteSpace($ExtraHeader)) {
        $headerText += $ExtraHeader + $script:CrLf
    }
    $headerText += $script:CrLf
    $headerBytes = [Text.Encoding]::ASCII.GetBytes($headerText)
    $Stream.Write($headerBytes, 0, $headerBytes.Length)
    if ($Body.Length -gt 0) {
        $Stream.Write($Body, 0, $Body.Length)
    }
    $Stream.Flush()
}

function Send-TransferPage {
    param([IO.Stream]$Stream, [string]$Message = '')

    $messageHtml = ''
    if (-not [string]::IsNullOrWhiteSpace($Message)) {
        $messageHtml = '<p class="error">' + $Message + '</p>'
    }
    $html = @'
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Dropbox Kindle Setup</title>
<style>
body{font-family:Arial,sans-serif;margin:24px;line-height:1.5;color:#222}
main{max-width:440px;margin:auto}
input{font-size:24px;width:150px;padding:10px}
button{font-size:18px;padding:12px 18px;margin-top:14px}
.error{color:#a00;font-weight:bold}
</style>
</head>
<body>
<main>
<h2>Dropbox Kindle Setup</h2>
<p>Enter the six-digit transfer PIN shown in the PowerShell window on your PC.</p>
<form method="post" action="/dropbox-uploader.txt">
<label for="pin">Transfer PIN</label><br>
<input id="pin" name="pin" type="text" inputmode="numeric" pattern="[0-9]{6}" maxlength="6" autocomplete="off" required>
<br><button type="submit">Download Kindle configuration</button>
</form>
<p>The file contains your private Dropbox refresh token. Use this page only on your trusted home Wi-Fi.</p>
</main>
</body>
</html>
'@
    $html = $html.Replace('</form>', $messageHtml + '</form>')
    Send-HttpResponse -Stream $Stream -Status 200 -Reason 'OK' -ContentType 'text/html; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($html))
}

function Start-OneTimeConfigTransfer {
    $addresses = @(Get-PrivateLanIPv4)
    if ($addresses.Count -eq 0) {
        throw 'No private Wi-Fi/LAN IPv4 address was found. Connect the PC and Kindle to the same private network, then run this helper again.'
    }

    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $pinBytes = New-Object byte[] 4
        $rng.GetBytes($pinBytes)
        $pinNumber = [BitConverter]::ToUInt32($pinBytes, 0) % 1000000
        $pin = $pinNumber.ToString('D6')
    }
    finally {
        $rng.Dispose()
    }

    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Any, 0)
    $listener.Start()
    $port = ([Net.IPEndPoint]$listener.LocalEndpoint).Port
    $deadline = [DateTime]::UtcNow.AddMinutes(5)
    $attempts = 0
    $downloaded = $false

    try {
        Write-Host ''
        Write-Host 'TEMPORARY KINDLE TRANSFER' -ForegroundColor Cyan
        Write-Host 'On the Kindle, open one of these addresses in its Browser:'
        foreach ($address in $addresses) {
            Write-Host ('  http://' + $address + ':' + $port + '/') -ForegroundColor Yellow
        }
        Write-Host ('Transfer PIN: ' + $pin) -ForegroundColor Yellow
        Write-Host 'Enter the PIN on the Kindle page and tap Download.'
        Write-Host 'This one-use page closes after one download or five minutes.'
        Write-Host 'Use only a trusted private Wi-Fi network, never public Wi-Fi.'
        Write-Host ''
        Write-Host 'Waiting for the Kindle to download the configuration...'

        while ([DateTime]::UtcNow -lt $deadline -and -not $downloaded -and $attempts -lt 5) {
            if (-not $listener.Pending()) {
                Start-Sleep -Milliseconds 250
                continue
            }

            $client = $listener.AcceptTcpClient()
            try {
                $client.ReceiveTimeout = 5000
                $client.SendTimeout = 5000
                $stream = $client.GetStream()
                $request = Read-HttpRequest -Stream $stream
                if ($null -eq $request) {
                    continue
                }

                if ($request.Method -eq 'GET' -and $request.Target -eq '/') {
                    Send-TransferPage -Stream $stream
                    continue
                }

                if ($request.Method -eq 'POST' -and $request.Target -eq '/dropbox-uploader.txt') {
                    $submittedPin = ''
                    foreach ($field in ($request.Body -split '&')) {
                        if ($field.StartsWith('pin=')) {
                            $submittedPin = [Uri]::UnescapeDataString($field.Substring(4).Replace('+', ' '))
                            break
                        }
                    }

                    if ($submittedPin -cne $pin) {
                        $attempts++
                        if ($attempts -ge 5) {
                            $html = '<!doctype html><html><body><h2>Transfer closed</h2><p>Too many incorrect PIN attempts. Run the PC helper again.</p></body></html>'
                            Send-HttpResponse -Stream $stream -Status 403 -Reason 'Forbidden' -ContentType 'text/html; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($html))
                            break
                        }
                        Send-TransferPage -Stream $stream -Message 'That PIN did not match. Please try again.'
                        continue
                    }

                    $fileBytes = [IO.File]::ReadAllBytes($ConfigPath)
                    Send-HttpResponse -Stream $stream -Status 200 -Reason 'OK' -ContentType 'text/plain; charset=utf-8' -Body $fileBytes -ExtraHeader 'Content-Disposition: attachment; filename="dropbox-uploader.txt"'
                    $downloaded = $true
                    Write-Host 'The Kindle text configuration file was sent.' -ForegroundColor Green
                    continue
                }

                $notFound = [Text.Encoding]::ASCII.GetBytes('Not found')
                Send-HttpResponse -Stream $stream -Status 404 -Reason 'Not Found' -ContentType 'text/plain; charset=utf-8' -Body $notFound
            }
            catch {
                Write-Host ('A transfer request failed: ' + $_.Exception.Message) -ForegroundColor DarkYellow
            }
            finally {
                $client.Close()
            }
        }
    }
    finally {
        $listener.Stop()
    }

    if (-not $downloaded) {
        Write-Warning 'The Kindle did not download the configuration before the temporary transfer page closed. The protected PC copy is still saved; run this helper again to retry the transfer.'
    }
    return $downloaded
}

try {
    New-Item -ItemType Directory -Path $ConfigDirectory -Force | Out-Null
    if (Test-ExistingConfig) {
        Write-Host 'A previously authorized Dropbox configuration was found. Reusing it; no new sign-in is needed.' -ForegroundColor Green
    }
    else {
        New-DropboxConfig
    }

    $transferCompleted = Start-OneTimeConfigTransfer
    if ($transferCompleted) {
        Write-Host ''
        Write-Host 'PC authorization and local transfer are complete.' -ForegroundColor Green
        Write-Host 'Now run the private importer at Documents/.royalroadtools/dropbox-uploader/Dropbox-Setup.sh to import the downloaded file.'
    }
}
catch {
    Write-Host ''
    Write-Host ('Dropbox PC setup failed: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}

param(
    [Parameter(Mandatory = $true)]
    [string]$Label,
    [ValidateSet('codex', 'claude', 'agy')]
    [string]$Agent = 'codex',
    [switch]$RequireTranscript,
    [switch]$EmitAllowJson,
    [string]$Distribution = 'NixOS',
    [string]$WslUser = 'nemo',
    [string]$NotifyExecutable = '/home/nemo/.nix-profile/bin/agent-notify',
    [string]$UrlFile = '/home/nemo/.config/contacts/serverchan/xyz',
    [string]$CcConnectProject = 'codex-openai',
    [string]$WecomUseridFile = '/home/nemo/.config/contacts/wecom/xyz',
    [string]$CcConnectBin = '/home/nemo/.nix-profile/bin/cc-connect'
)

$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)

function Quote-NativeArgument([string]$Value) {
    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') { return $Value }
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    return '"' + [regex]::Replace($escaped, '(\\+)$', '$1$1') + '"'
}

try {
    $reader = [IO.StreamReader]::new([Console]::OpenStandardInput(), $utf8)
    $payload = $reader.ReadToEnd()

    $arguments = @(
        '-d', $Distribution, '-u', $WslUser, '--exec', $NotifyExecutable,
        'notify', $Label, '--agent', $Agent, '--url-file', $UrlFile
    )
    if ($RequireTranscript) {
        $arguments += '--require-transcript'
    }
    if ($CcConnectProject -and $WecomUseridFile) {
        $arguments += @(
            '--cc-connect-project', $CcConnectProject,
            '--wecom-userid-file', $WecomUseridFile,
            '--cc-connect-bin', $CcConnectBin
        )
    }

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = Join-Path $env:WINDIR 'System32\wsl.exe'
    $start.Arguments = ($arguments | ForEach-Object { Quote-NativeArgument $_ }) -join ' '
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = $utf8
    $start.StandardErrorEncoding = $utf8

    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        [void]$process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $bytes = $utf8.GetBytes($payload)
        $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $process.StandardInput.BaseStream.Close()
        if (-not $process.WaitForExit(15000)) {
            $process.Kill()
            $process.WaitForExit()
            throw 'WSL notification timed out'
        }
        [void]$stdout.GetAwaiter().GetResult()
        $errorOutput = $stderr.GetAwaiter().GetResult().Trim()
        if ($process.ExitCode -ne 0) {
            throw "WSL notification exited with code $($process.ExitCode): $errorOutput"
        }
    } finally {
        $process.Dispose()
    }
} catch {
    try {
        $logDir = Join-Path $env:USERPROFILE '.config\agent-notify'
        [IO.Directory]::CreateDirectory($logDir) | Out-Null
        $message = (Get-Date -Format o) + ' ' + $Label + ' ' + $_.Exception.Message + [Environment]::NewLine
        [IO.File]::AppendAllText((Join-Path $logDir 'notify-wsl.log'), $message, $utf8)
    } catch { }
}

if ($EmitAllowJson) {
    [Console]::Out.WriteLine('{"decision":"allow"}')
}
exit 0

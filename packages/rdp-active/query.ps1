param([int]$Quiet = 0)

$ErrorActionPreference = "Stop"
$rows = & qwinsta.exe
if ($LASTEXITCODE -ne 0) { exit 2 }

$sessionIds = @(foreach ($row in $rows) {
    if ($row -match "^\s*>?rdp-tcp#\S+\s+.+?\s+(\d+)\s+Active\b") {
        [int]$Matches[1]
    }
})
if ($sessionIds.Count -eq 0) { "inactive"; return }
if ($Quiet) { "active"; return }

try {
    Add-Type -Namespace Rdp -Name Session -MemberDefinition @"
[DllImport("wtsapi32.dll", ExactSpelling = true)]
public static extern bool WTSQuerySessionInformationW(IntPtr server, int sessionId, int field, out IntPtr buffer, out int size);
[DllImport("wtsapi32.dll", ExactSpelling = true)]
public static extern void WTSFreeMemory(IntPtr buffer);
[DllImport("winsta.dll", ExactSpelling = true)]
public static extern byte WinStationQueryInformationW(IntPtr server, int sessionId, int field, [Out] byte[] buffer, int size, out int used);
"@
} catch {
    foreach ($id in $sessionIds) { "active unknown client (session $id)" }
    return
}

function Get-ClientName([int]$sessionId) {
    $buffer = [IntPtr]::Zero
    $size = 0
    $wtsClientName = 10
    if ([Rdp.Session]::WTSQuerySessionInformationW([IntPtr]::Zero, $sessionId, $wtsClientName, [ref]$buffer, [ref]$size)) {
        try {
            [Runtime.InteropServices.Marshal]::PtrToStringUni($buffer) -replace "\p{Cc}", ""
        } finally {
            [Rdp.Session]::WTSFreeMemory($buffer)
        }
    }
}

function Get-ClientAddress([int]$sessionId) {
    # WINSTATIONREMOTEADDRESS (MS-TSTS 2.2.2.37) holds the live transport peer.
    $bytes = [byte[]]::new(32)
    $used = 0
    $winStationRemoteAddress = 29
    try {
        $ok = [Rdp.Session]::WinStationQueryInformationW([IntPtr]::Zero, $sessionId, $winStationRemoteAddress, $bytes, $bytes.Length, [ref]$used)
    } catch {
        return
    }
    if (!$ok -or $used -ne $bytes.Length) { return }
    switch ([Net.Sockets.AddressFamily][BitConverter]::ToUInt16($bytes, 0)) {
        InterNetwork   { $ip = [ipaddress]::new([byte[]]$bytes[8..11]) }
        InterNetworkV6 {
            $scope = [BitConverter]::ToUInt32($bytes, 28)
            $ip = [ipaddress]::new([byte[]]$bytes[12..27], $scope)
        }
        default { return }
    }
    if (!$ip.Equals([ipaddress]::Any) -and !$ip.Equals([ipaddress]::IPv6Any)) {
        $ip.IPAddressToString
    }
}

foreach ($id in $sessionIds) {
    $name = Get-ClientName $id
    $address = Get-ClientAddress $id
    if ([string]::IsNullOrWhiteSpace($name)) { $name = "unknown client" }
    if ($address) { "active $name ($address)" } else { "active $name" }
}

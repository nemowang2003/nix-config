param([int]$Quiet = 0, [string]$Scope = "any", [int]$MaxIdle = 300)

$ErrorActionPreference = "Stop"

Add-Type -Namespace Rdp -Name Session -MemberDefinition @"
[DllImport("wtsapi32.dll", ExactSpelling = true, SetLastError = true)]
public static extern bool WTSEnumerateSessionsW(IntPtr server, int reserved, int version, out IntPtr buffer, out int count);
[DllImport("wtsapi32.dll", ExactSpelling = true, SetLastError = true)]
public static extern bool WTSQuerySessionInformationW(IntPtr server, int sessionId, int field, out IntPtr buffer, out int size);
[DllImport("wtsapi32.dll", ExactSpelling = true)]
public static extern void WTSFreeMemory(IntPtr buffer);
[DllImport("winsta.dll", ExactSpelling = true)]
public static extern byte WinStationQueryInformationW(IntPtr server, int sessionId, int field, [Out] byte[] buffer, int size, out int used);

[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
public struct SessionInfo {
    public int SessionId;
    public string Station;
    public int State;
}

// WTSINFOEXW level 1, up to CurrentTime. The nested struct preserves alignment.
[StructLayout(LayoutKind.Sequential)]
public struct InfoEx {
    public int Level;
    public Level1 Data;
}
[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
public struct Level1 {
    public int SessionId, State, Flags;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 33)] public string Station;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 21)] public string UserName;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 18)] public string Domain;
    public long LogonTime, ConnectTime, DisconnectTime, LastInputTime, CurrentTime;
}

public static SessionInfo[] Enumerate() {
    IntPtr buffer;
    int count;
    if (!WTSEnumerateSessionsW(IntPtr.Zero, 0, 1, out buffer, out count))
        throw new System.ComponentModel.Win32Exception();
    try {
        var sessions = new SessionInfo[count];
        int size = Marshal.SizeOf(typeof(SessionInfo));
        for (int i = 0; i < count; i++)
            sessions[i] = (SessionInfo)Marshal.PtrToStructure(IntPtr.Add(buffer, i * size), typeof(SessionInfo));
        return sessions;
    } finally {
        WTSFreeMemory(buffer);
    }
}

public static Level1 GetInfo(int sessionId) {
    const int WTSSessionInfoEx = 25;
    IntPtr buffer;
    int size;
    if (!WTSQuerySessionInformationW(IntPtr.Zero, sessionId, WTSSessionInfoEx, out buffer, out size))
        throw new System.ComponentModel.Win32Exception();
    try {
        if (size < Marshal.SizeOf(typeof(InfoEx)) || Marshal.ReadInt32(buffer) != 1)
            throw new InvalidOperationException("Unexpected WTSINFOEX layout");
        return ((InfoEx)Marshal.PtrToStructure(buffer, typeof(InfoEx))).Data;
    } finally {
        WTSFreeMemory(buffer);
    }
}
"@

function Test-DesktopActive($info, [int]$seconds) {
    # WTSActive = 0, WTS_SESSIONSTATE_LOCK = 0, WTS_SESSIONSTATE_UNLOCK = 1.
    if ($info.State -ne 0 -or !$info.UserName -or $info.Flags -eq 0) { return $false }
    if ($info.Flags -ne 1 -or $info.LastInputTime -le 0 -or $info.CurrentTime -lt $info.LastInputTime) {
        throw "Unknown lock state or input time for session $($info.SessionId)"
    }
    ($info.CurrentTime - $info.LastInputTime) -le ([long]$seconds * [TimeSpan]::TicksPerSecond)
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

function Format-RdpClient([int]$id) {
    $name = Get-ClientName $id
    $address = Get-ClientAddress $id
    if ([string]::IsNullOrWhiteSpace($name)) { $name = "unknown client" }
    if ($address) { "$name ($address)" } else { $name }
}

$found = $false
foreach ($session in [Rdp.Session]::Enumerate()) {
    if ($session.State -ne 0) { continue }
    if ($session.Station -eq "console") { $kind = "local" }
    elseif ($session.Station -like "rdp-tcp#*") { $kind = "rdp" }
    else { continue }
    if ($Scope -ne "any" -and $Scope -ne $kind) { continue }

    $info = [Rdp.Session]::GetInfo($session.SessionId)
    # A desktop can move between RDP and the console during the query.
    if ($info.Station -ne $session.Station -or !(Test-DesktopActive $info $MaxIdle)) { continue }
    if ($Quiet) { "active"; return }
    $found = $true
    if ($kind -eq "local") { "active local" }
    else { "active rdp $(Format-RdpClient $session.SessionId)" }
}
if (!$found) { "inactive" }

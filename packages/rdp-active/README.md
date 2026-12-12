# rdp-active

Check whether Windows currently has an active RDP transport. It uses
`qwinsta` and requires an `rdp-tcp#...` session in the `Active` state.

A disconnected RDP session does not count. Windows retains the user session and
stale `LogonType=10` records after the transport is gone, so neither is a valid
activity signal. WSL mirrored networking does not expose Windows sockets in the
Linux socket table, so Linux-side `ss` or `/proc/net/tcp` cannot replace the
Windows query.

```sh
rdp-active          # e.g. active LAPTOP (192.0.2.10)
rdp-active --quiet  # exit status only
```

Each active session gets one line with the client name and the remote IP address
Windows sees for that connection. An unavailable name appears as `unknown client`.
An unavailable address is omitted. With no active RDP sessions, the output is
`inactive`.

Exit status:

- `0`: an active RDP session exists
- `1`: no active RDP session exists
- `2`: the check could not run or returned unexpected output

The tool requires WSL Windows interop and `powershell.exe` in `PATH`.

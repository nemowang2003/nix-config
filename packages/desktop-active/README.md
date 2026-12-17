# desktop-active

Check Windows desktop activity from WSL. A desktop counts when a user is
connected, the desktop is unlocked, and its last input was at most 300 seconds
(5 minutes) ago. The same limit applies to local and RDP desktops.

```sh
desktop-active                  # check both kinds of desktop
desktop-active --local          # physical console only
desktop-active --rdp            # RDP only
desktop-active --max-idle 60    # at most one minute since input
desktop-active --quiet          # exit status only, skip RDP client lookup
```

Pass a positive integer in seconds to `--max-idle`. Output is one line per
matching desktop, such as `active local` or `active rdp LAPTOP (192.0.2.10)`.
RDP client names and addresses are best effort.

- Exit 0 means at least one desktop matches.
- Exit 1 prints `inactive` when none match.
- Exit 2 indicates invalid arguments or a failed check.

The probe uses Windows session state and input timestamps from
[WTSINFOEX](https://learn.microsoft.com/en-us/windows/win32/api/wtsapi32/ns-wtsapi32-wtsinfoex_level1_w).
Running PowerShell from WSL or typing in an incoming SSH session does not
itself count as desktop input. Someone reading a document without interacting
can exceed the idle limit.

Requires WSL Windows interop and `powershell.exe` in `PATH`.

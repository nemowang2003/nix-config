{lib, ...}: {
  my.agents.context = lib.mkAfter [
    ''
      ## dt-w01 host notes (NixOS WSL)

      This host runs NixOS on WSL. Use powershell.exe to run Windows commands
      instead of cmd.exe. Do not pass -NoProfile to powershell.exe: the user's
      profile sets the output encoding to UTF-8 so Chinese and other non-ASCII
      text is transmitted correctly. The profile automatically skips interactive
      decorations when output is redirected.

      To create symlinks, use PowerShell's
      `[NativeLinks]::CreateSymbolicLink($source, $dest, 3)`.
    ''
  ];
}

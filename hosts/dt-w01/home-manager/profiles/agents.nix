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

  home.file.".gemini/config/AGENTS.md".text = lib.mkAfter ''
    When running Windows executables (such as `powershell.exe`) via `run_command`,
    always redirect stdin from `/dev/null` (e.g. `powershell.exe -Command '...' < /dev/null`):
    `run_command` allocates a PTY without terminal query replies, which causes WSL
    ConPTY initialization to hang unless stdin is redirected.
  '';
}

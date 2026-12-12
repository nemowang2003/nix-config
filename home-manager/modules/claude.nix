{lib, ...}: {
  options.my.claude.home-directories = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    readOnly = true;
    description = "Absolute Claude config directories that may own a replyable session, for notification and relay consumers. The Claude Code profile registers every directory it creates.";
  };
}

.[$flavor] as $palette
| def color($name): $palette.colors[$name].hex;
  def tint($name; $weight):
    $palette.colors[$name].rgb as $foreground
    | $palette.colors.base.rgb as $background
    | ["r", "g", "b"]
    | map(. as $channel
        | (($foreground[$channel] * $weight + $background[$channel] * (100 - $weight)) / 100 | floor))
    | "rgb(\(.[0]),\(.[1]),\(.[2]))";
  # Align Claude Code with AGY's Tokyo Catppuccin theme: preserve native
  # translucent terminal chrome (no opaque user/sidebar blocks or loud borders)
  # while mirroring Catppuccin accents, diff tints, and legible muted text.
  {
    name: "Tokyo Catppuccin \($palette.name)",
    base: (if $palette.dark then "dark-ansi" else "light-ansi" end),
    overrides: {
      claude: color("teal"),
      claudeShimmer: color("sky"),
      inactive: color("overlay2"),
      inactiveShimmer: color("subtext0"),
      suggestion: color("blue"),
      planMode: color("blue"),
      permission: color("peach"),
      permissionShimmer: color("yellow"),
      remember: color("teal"),
      success: color("green"),
      error: color("red"),
      warning: color("yellow"),
      warningShimmer: color("peach"),
      merged: color("mauve"),
      autoAccept: color("green"),
      ide: color("blue"),
      fastMode: color("peach"),
      fastModeShimmer: color("yellow"),
      effortUltra: color("mauve"),
      diffAdded: (if $palette.dark then "#213a2b" else tint("green"; 14) end),
      diffAddedDimmed: (if $palette.dark then "#213a2b" else tint("green"; 10) end),
      diffAddedWord: (if $palette.dark then "#2f523d" else tint("green"; 26) end),
      diffRemoved: (if $palette.dark then "#4a221d" else tint("red"; 14) end),
      diffRemovedDimmed: (if $palette.dark then "#4a221d" else tint("red"; 10) end),
      diffRemovedWord: (if $palette.dark then "#68302a" else tint("red"; 26) end),
      selectionBg: color("surface1"),
      rate_limit_fill: color("green"),
      rate_limit_empty: color("surface1"),
      briefLabelYou: color("blue"),
      briefLabelClaude: color("teal"),
      red_FOR_SUBAGENTS_ONLY: color("red"),
      blue_FOR_SUBAGENTS_ONLY: color("blue"),
      green_FOR_SUBAGENTS_ONLY: color("green"),
      yellow_FOR_SUBAGENTS_ONLY: color("yellow"),
      purple_FOR_SUBAGENTS_ONLY: color("mauve"),
      orange_FOR_SUBAGENTS_ONLY: color("peach"),
      pink_FOR_SUBAGENTS_ONLY: color("pink"),
      cyan_FOR_SUBAGENTS_ONLY: color("teal")
    }
  }

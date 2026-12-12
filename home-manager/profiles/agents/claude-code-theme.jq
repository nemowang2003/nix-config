.[$flavor] as $palette
| def color($name): $palette.colors[$name].hex;
  def tint($name; $weight):
    $palette.colors[$name].rgb as $foreground
    | $palette.colors.base.rgb as $background
    | ["r", "g", "b"]
    | map(. as $channel
        | (($foreground[$channel] * $weight + $background[$channel] * (100 - $weight)) / 100 | floor))
    | "rgb(\(.[0]),\(.[1]),\(.[2]))";
  {
    name: "Catppuccin \($palette.name)",
    base: (if $palette.dark then "dark" else "light" end),
    overrides: {
      claude: color("mauve"),
      claudeShimmer: color("pink"),
      text: color("text"),
      inverseText: color("base"),
      inactive: color("subtext0"),
      inactiveShimmer: color("subtext1"),
      subtle: color("overlay0"),
      suggestion: color("blue"),
      permission: color("sapphire"),
      permissionShimmer: color("sky"),
      remember: color("teal"),
      success: color("green"),
      error: color("red"),
      warning: color("yellow"),
      warningShimmer: color("peach"),
      merged: color("mauve"),
      promptBorder: color("lavender"),
      promptBorderShimmer: color("mauve"),
      planMode: color("blue"),
      autoAccept: color("green"),
      bashBorder: color("peach"),
      ide: color("sapphire"),
      fastMode: color("yellow"),
      fastModeShimmer: color("rosewater"),
      effortUltra: color("flamingo"),
      diffAdded: tint("green"; 15),
      diffRemoved: tint("red"; 15),
      diffAddedDimmed: tint("green"; 8),
      diffRemovedDimmed: tint("red"; 8),
      diffAddedWord: tint("green"; 30),
      diffRemovedWord: tint("red"; 30),
      userMessageBackground: color("surface0"),
      userMessageBackgroundHover: color("surface1"),
      bashMessageBackgroundColor: color("mantle"),
      memoryBackgroundColor: tint("teal"; 10),
      selectionBg: color("surface2"),
      composerSidebarBackground: color("mantle"),
      rate_limit_fill: color("mauve"),
      rate_limit_empty: color("surface1"),
      briefLabelYou: color("blue"),
      briefLabelClaude: color("mauve"),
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

.[$flavor] as $palette
| def color($name): $palette.colors[$name].hex;
  def tint($name; $weight):
    $palette.colors[$name].rgb as $foreground
    | $palette.colors.base.rgb as $background
    | ["r", "g", "b"]
    | map(. as $channel
        | (($foreground[$channel] * $weight + $background[$channel] * (100 - $weight)) / 100 | floor))
    | "rgb(\(.[0]),\(.[1]),\(.[2]))";
  # Inherit Tokyo Night's prompt/task/border/fg chrome, clear `bg` to strip the
  # dark inline-code pill on translucent wallpapers, and apply Catppuccin accents
  # plus Catppuccin Chroma/code syntax highlighting.
  {
    name: "Tokyo Catppuccin \($palette.name)",
    base: (if $palette.dark then "tokyo night" else "light" end),
    light: ($palette.dark | not),
    paintScreen: false,
    chromaStyle: "catppuccin-\($flavor)",
    colors: {
      bg: "none",
      accent: color("green"),
      agentFg: color("teal"),
      toolFg: color("peach"),
      warningFg: color("yellow"),
      errorFg: color("red"),
      linkFg: color("blue"),
      mutedFg: color("overlay2"),
      dimFg: color("overlay1"),
      lineNumFg: color("overlay1"),
      addFg: color("green"),
      addBg: (if $palette.dark then "#213a2b" else tint("green"; 14) end),
      addWordBg: (if $palette.dark then "#2f523d" else tint("green"; 26) end),
      removeFg: color("red"),
      removeBg: (if $palette.dark then "#4a221d" else tint("red"; 14) end),
      removeWordBg: (if $palette.dark then "#68302a" else tint("red"; 26) end),
      hoverBg: color("mantle"),
      searchBg: color("surface1"),
      searchActiveBg: color("peach")
    },
    code: {
      keyword: color("mauve"),
      string: color("green"),
      comment: color("overlay2"),
      number: color("peach"),
      type: color("yellow"),
      func: color("blue"),
      atom: color("peach"),
      variable: color("text"),
      builtin: color("red"),
      operator: color("teal"),
      meta: color("peach"),
      property: color("blue"),
      tag: color("blue")
    }
  }

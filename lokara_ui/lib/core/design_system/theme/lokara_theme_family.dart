/// The 10 unmistakable color families of LOKARA's Global Theme Engine.
/// Combined with [LokaraThemeMode] (Light / Dark), they produce exactly
/// 20 visually distinct appearances.
enum LokaraThemeFamily {
  pureViolet('Pure Violet', 'Obsidian / Violet'),
  ivoryIndigo('Ivory Indigo', 'Off White / Indigo'),
  emeraldForest('Emerald Forest', 'Emerald Green'),
  royalSapphire('Royal Sapphire', 'Royal Blue'),
  imperialGold('Imperial Gold', 'Golden Yellow'),
  crimsonRuby('Crimson Ruby', 'Scarlet / Ruby'),
  arcticCyan('Arctic Cyan', 'Glacier Teal / Cyan'),
  volcanicSunset('Volcanic Sunset', 'Tangerine / Terracotta'),
  orchidMagenta('Orchid Magenta', 'Fuchsia / Berry'),
  botanicalCitrus('Botanical Citrus', 'Chartreuse / Olive Lime');

  const LokaraThemeFamily(this.displayName, this.subtitle);
  final String displayName;
  final String subtitle;
}

/// Strictly two visual modes (Light / Dark toggle).
/// Deep Black / AMOLED / Black Mode are permanently prohibited.
enum LokaraThemeMode {
  light('Light'),
  dark('Dark');

  const LokaraThemeMode(this.label);
  final String label;

  LokaraThemeMode get toggled => this == LokaraThemeMode.light
      ? LokaraThemeMode.dark
      : LokaraThemeMode.light;
}

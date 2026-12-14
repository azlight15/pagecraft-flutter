import 'package:material_ui/material_ui.dart';

class PcTheme {
  final String name;
  final String seedKey;
  final Brightness brightness;
  final ColorScheme colorScheme;
  final Color bg;
  final Color panel;
  final Color panel2;
  final Color panel3;
  final Color border;
  final Color text;
  final Color muted;
  final Color accent;
  final Color accent2;
  final Color onAccent;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color stage;
  final Color danger;
  final Color ok;

  const PcTheme({
    required this.name,
    required this.seedKey,
    required this.brightness,
    required this.colorScheme,
    required this.bg,
    required this.panel,
    required this.panel2,
    required this.panel3,
    required this.border,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accent2,
    required this.onAccent,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.stage,
    required this.danger,
    required this.ok,
  });

  static const Map<String, ({String label, Color color})> seedPresets = {
    'indigo': (label: 'MD3 靛蓝', color: Color(0xFF4F46E5)),
    'amber': (label: '暖棕琥珀', color: Color(0xFFD99A52)),
    'teal': (label: '青绿薄荷', color: Color(0xFF0D9488)),
    'rose': (label: '莓果粉红', color: Color(0xFFE11D48)),
  };

  factory PcTheme.fromSeed({
    required Brightness brightness,
    String seedKey = 'indigo',
  }) {
    final safeKey = seedPresets.containsKey(seedKey) ? seedKey : 'indigo';
    final seed = seedPresets[safeKey]!.color;
    final cs = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final isDark = brightness == Brightness.dark;
    return PcTheme(
      name: isDark ? 'dark' : 'light',
      seedKey: safeKey,
      brightness: brightness,
      colorScheme: cs,
      bg: cs.surface,
      panel: cs.surfaceContainerLow,
      panel2: cs.surfaceContainer,
      panel3: cs.surfaceContainerHigh,
      border: cs.outlineVariant,
      text: cs.onSurface,
      muted: cs.onSurfaceVariant,
      accent: cs.primary,
      accent2: cs.secondary,
      onAccent: cs.onPrimary,
      primaryContainer: cs.primaryContainer,
      onPrimaryContainer: cs.onPrimaryContainer,
      stage: isDark ? cs.surfaceContainerLowest : cs.surfaceContainerHighest,
      danger: cs.error,
      ok: isDark ? const Color(0xFF63B98D) : const Color(0xFF2E7D5B),
    );
  }

  static final dark = PcTheme.fromSeed(brightness: Brightness.dark, seedKey: 'indigo');
  static final light = PcTheme.fromSeed(brightness: Brightness.light, seedKey: 'indigo');

  bool get isDark => brightness == Brightness.dark;
}

const Map<String, Color> _namedCssColors = {
  'black': Color(0xFF000000),
  'white': Color(0xFFFFFFFF),
  'red': Color(0xFFFF0000),
  'green': Color(0xFF008000),
  'blue': Color(0xFF0000FF),
  'yellow': Color(0xFFFFFF00),
  'orange': Color(0xFFFFA500),
  'purple': Color(0xFF800080),
  'pink': Color(0xFFFFC0CB),
  'cyan': Color(0xFF00FFFF),
  'gray': Color(0xFF808080),
  'grey': Color(0xFF808080),
  'silver': Color(0xFFC0C0C0),
  'navy': Color(0xFF000080),
  'teal': Color(0xFF008080),
  'indigo': Color(0xFF4B0082),
};

Color parseCssColor(String raw, Color fallback) {
  final s = raw.trim().toLowerCase();
  if (s.isEmpty || s == 'transparent') return Colors.transparent;
  final named = _namedCssColors[s];
  if (named != null) return named;
  if (s.startsWith('#')) {
    final hex = s.substring(1);
    if (hex.length == 3) {
      final r = int.tryParse(hex[0] * 2, radix: 16);
      final g = int.tryParse(hex[1] * 2, radix: 16);
      final b = int.tryParse(hex[2] * 2, radix: 16);
      if (r != null && g != null && b != null) return Color.fromARGB(255, r, g, b);
    } else if (hex.length == 6) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) return Color(0xFF000000 | v);
    } else if (hex.length == 8) {
      final r = int.tryParse(hex.substring(0, 2), radix: 16);
      final g = int.tryParse(hex.substring(2, 4), radix: 16);
      final b = int.tryParse(hex.substring(4, 6), radix: 16);
      final a = int.tryParse(hex.substring(6, 8), radix: 16);
      if (r != null && g != null && b != null && a != null) {
        return Color.fromARGB(a, r, g, b);
      }
    }
  }
  final rgbMatch = RegExp(r'^rgba?\(([^)]+)\)$').firstMatch(s);
  if (rgbMatch != null) {
    final parts = rgbMatch.group(1)!.split(',').map((e) => e.trim()).toList();
    if (parts.length == 3 || parts.length == 4) {
      final r = int.tryParse(parts[0]);
      final g = int.tryParse(parts[1]);
      final b = int.tryParse(parts[2]);
      final a = parts.length == 4 ? double.tryParse(parts[3]) : 1.0;
      if (r != null && g != null && b != null && a != null) {
        return Color.fromARGB(
          (a.clamp(0.0, 1.0) * 255).round(),
          r.clamp(0, 255),
          g.clamp(0, 255),
          b.clamp(0, 255),
        );
      }
    }
  }
  return fallback;
}

int colorChan(double v) => (v * 255.0).round().clamp(0, 255);

String colorToHex(Color c) {
  if (colorChan(c.a) == 0) return 'transparent';
  final r = colorChan(c.r).toRadixString(16).padLeft(2, '0');
  final g = colorChan(c.g).toRadixString(16).padLeft(2, '0');
  final b = colorChan(c.b).toRadixString(16).padLeft(2, '0');
  return '#$r$g$b';
}

import 'package:material_ui/material_ui.dart';

class PcTheme {
  final String name;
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
  final Color stage;
  final Color danger;
  final Color ok;

  const PcTheme({
    required this.name,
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
    required this.stage,
    required this.danger,
    required this.ok,
  });

  static const dark = PcTheme(
    name: 'dark',
    bg: Color(0xFF0B0A09),
    panel: Color(0xFF14110F),
    panel2: Color(0xFF1D1916),
    panel3: Color(0xFF272119),
    border: Color(0xFF2F2924),
    text: Color(0xFFECE6DD),
    muted: Color(0xFF9B9086),
    accent: Color(0xFFD99A52),
    accent2: Color(0xFFE7B273),
    onAccent: Color(0xFF241A10),
    stage: Color(0xFF100E0C),
    danger: Color(0xFFE0705F),
    ok: Color(0xFF63B98D),
  );

  static const light = PcTheme(
    name: 'light',
    bg: Color(0xFFF7F4F0),
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFF5F1EC),
    panel3: Color(0xFFEAE4DC),
    border: Color(0xFFE2DBD1),
    text: Color(0xFF2E2925),
    muted: Color(0xFF8B8177),
    accent: Color(0xFFB5712E),
    accent2: Color(0xFFC98237),
    onAccent: Color(0xFFFFFFFF),
    stage: Color(0xFFEFEBE5),
    danger: Color(0xFFC2483C),
    ok: Color(0xFF3F9D6D),
  );

  bool get isDark => name == 'dark';
}

Color parseCssColor(String raw, Color fallback) {
  final s = raw.trim();
  if (s.isEmpty || s.toLowerCase() == 'transparent') return Colors.transparent;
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

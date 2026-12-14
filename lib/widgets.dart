import 'package:material_ui/material_ui.dart';
import 'theme.dart';

class PcButton extends StatefulWidget {
  final String text;
  final PcTheme theme;
  final bool primary;
  final bool active;
  final VoidCallback? onPressed;
  final double height;
  final EdgeInsetsGeometry padding;

  const PcButton({
    super.key,
    required this.text,
    required this.theme,
    this.primary = false,
    this.active = false,
    this.onPressed,
    this.height = 30,
    this.padding = const EdgeInsets.symmetric(horizontal: 11),
  });

  @override
  State<PcButton> createState() => _PcButtonState();
}

class _PcButtonState extends State<PcButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    Color bg;
    Color fg;
    Color bd;
    if (widget.primary) {
      bg = _hover ? Color.alphaBlend(t.onAccent.withValues(alpha: 0.08), t.accent) : t.accent;
      fg = t.onAccent;
      bd = bg;
    } else if (widget.active) {
      bg = _hover ? Color.alphaBlend(t.onPrimaryContainer.withValues(alpha: 0.08), t.primaryContainer) : t.primaryContainer;
      fg = t.onPrimaryContainer;
      bd = t.primaryContainer;
    } else {
      bg = _hover ? t.panel3 : t.panel2;
      fg = _hover ? t.accent : t.text;
      bd = _hover ? t.accent.withValues(alpha: 0.65) : t.border;
    }

    final enabled = widget.onPressed != null;
    final radius = (widget.primary || widget.active) ? 18.0 : 10.0;
    return Material(
      color: enabled ? bg : t.panel2.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: (widget.primary || widget.active)
            ? BorderSide.none
            : BorderSide(color: enabled ? bd : t.border.withValues(alpha: 0.5), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onPressed,
        onHover: (v) => setState(() => _hover = v),
        splashColor: t.accent.withValues(alpha: 0.16),
        hoverColor: t.accent.withValues(alpha: 0.06),
        child: Container(
          height: widget.height,
          padding: widget.padding,
          alignment: Alignment.center,
          child: Text(
            widget.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: enabled ? fg : t.muted.withValues(alpha: 0.6),
              fontWeight: widget.primary || widget.active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class PcInput extends StatefulWidget {
  final PcTheme theme;
  final String value;
  final ValueChanged<String> onChanged;
  final int maxLines;
  final TextAlign textAlign;
  final String hint;
  final bool borderless;

  const PcInput({
    super.key,
    required this.theme,
    required this.value,
    required this.onChanged,
    this.maxLines = 1,
    this.textAlign = TextAlign.start,
    this.hint = '',
    this.borderless = false,
  });

  @override
  State<PcInput> createState() => _PcInputState();
}

class _PcInputState extends State<PcInput> {
  late TextEditingController _ctrl;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.value);
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(covariant PcInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.value != _ctrl.text) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9, vertical: widget.maxLines > 1 ? 6 : 0),
      height: widget.maxLines > 1 ? null : 30,
      alignment: widget.maxLines > 1 ? Alignment.topLeft : Alignment.centerLeft,
      decoration: widget.borderless
          ? null
          : BoxDecoration(
              color: t.panel2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _focus.hasFocus ? t.accent : t.border,
                width: _focus.hasFocus ? 1.5 : 1,
              ),
            ),
      child: TextField(
        controller: _ctrl,
        focusNode: _focus,
        maxLines: widget.maxLines,
        textAlign: widget.textAlign,
        style: TextStyle(fontSize: 12.5, color: t.text),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: widget.hint,
          hintStyle: TextStyle(color: t.muted, fontSize: 12.5),
          contentPadding: EdgeInsets.zero,
        ),
        onChanged: widget.onChanged,
      ),
    );
  }
}

class PcNumber extends StatelessWidget {
  final PcTheme theme;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  const PcNumber({
    super.key,
    required this.theme,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: t.panel2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: PcInput(
              theme: t,
              value: value.toString(),
              borderless: true,
              onChanged: (s) {
                final v = int.tryParse(s.trim());
                if (v != null) onChanged(v.clamp(min, max));
              },
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              InkWell(
                onTap: () => onChanged((value + 1).clamp(min, max)),
                child: Icon(Icons.keyboard_arrow_up_rounded, size: 14, color: t.muted),
              ),
              InkWell(
                onTap: () => onChanged((value - 1).clamp(min, max)),
                child: Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: t.muted),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class PcSelect extends StatelessWidget {
  final PcTheme theme;
  final String value;
  final List<String> items;
  final Map<String, String>? labels;
  final ValueChanged<String> onChanged;

  const PcSelect({
    super.key,
    required this.theme,
    required this.value,
    required this.items,
    this.labels,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final display = labels?[value] ?? value;
    return PopupMenuButton<String>(
      onSelected: onChanged,
      color: t.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: t.border),
      ),
      itemBuilder: (_) => items
          .map(
            (it) => PopupMenuItem<String>(
              value: it,
              height: 32,
              child: Text(
                labels?[it] ?? it,
                style: TextStyle(fontSize: 12.5, color: it == value ? t.accent : t.text),
              ),
            ),
          )
          .toList(),
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: t.panel2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                display,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: t.text),
              ),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: t.muted),
          ],
        ),
      ),
    );
  }
}

class PcSegmented extends StatelessWidget {
  final PcTheme theme;
  final List<String> items;
  final int index;
  final ValueChanged<int> onChanged;

  const PcSegmented({
    super.key,
    required this.theme,
    required this.items,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Container(
      height: 30,
      decoration: BoxDecoration(
        color: t.panel2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Container(width: 1, height: 18, color: t.border),
            Material(
              color: i == index ? t.primaryContainer : Colors.transparent,
              child: InkWell(
                onTap: () => onChanged(i),
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  child: Text(
                    items[i],
                    style: TextStyle(
                      fontSize: 12,
                      color: i == index ? t.onPrimaryContainer : t.text,
                      fontWeight: i == index ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<Color?> showPcColorDialog(BuildContext context, PcTheme theme, Color initial) async {
  const presets = [
    Color(0xFF0F172A), Color(0xFF111827), Color(0xFF374151), Color(0xFF6B7280),
    Color(0xFF9CA3AF), Color(0xFFE5E7EB), Color(0xFFF3F4F6), Color(0xFFFFFFFF),
    Color(0xFF2563EB), Color(0xFF4F8CFF), Color(0xFF0EA5E9), Color(0xFF10B981),
    Color(0xFFD99A52), Color(0xFFF59E0B), Color(0xFFEF4444), Color(0xFF8B5CF6),
  ];
  var isTransparent = colorChan(initial.a) == 0;
  var cur = isTransparent ? Colors.white : initial;

  return showDialog<Color>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        backgroundColor: theme.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: theme.border),
        ),
        title: Text('选择颜色', style: TextStyle(fontSize: 14, color: theme.text)),
        content: SizedBox(
          width: 296,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 30,
                    decoration: BoxDecoration(
                      color: cur,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: theme.border),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PcInput(
                      theme: theme,
                      value: colorToHex(cur),
                      hint: '#RRGGBB',
                      onChanged: (s) {
                        final parsed = parseCssColor(s, Colors.transparent);
                        if (s.trim().toLowerCase() == 'transparent') {
                          setSt(() => isTransparent = true);
                        } else if (colorChan(parsed.a) != 0) {
                          setSt(() {
                            isTransparent = false;
                            cur = parsed;
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presets
                    .map(
                      (c) => GestureDetector(
                        onTap: () => setSt(() {
                          isTransparent = false;
                          cur = c;
                        }),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: cur.toARGB32() == c.toARGB32() ? theme.accent : theme.border,
                              width: cur.toARGB32() == c.toARGB32() ? 2 : 1,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              for (final ch in [
                ('R', colorChan(cur.r), (int v) => cur = cur.withValues(alpha: 1.0, red: v / 255.0)),
                ('G', colorChan(cur.g), (int v) => cur = cur.withValues(alpha: 1.0, green: v / 255.0)),
                ('B', colorChan(cur.b), (int v) => cur = cur.withValues(alpha: 1.0, blue: v / 255.0)),
              ])
                Row(
                  children: [
                    SizedBox(width: 18, child: Text(ch.$1, style: TextStyle(color: theme.muted, fontSize: 12))),
                    Expanded(
                      child: Slider(
                        value: ch.$2.toDouble(),
                        min: 0,
                        max: 255,
                        activeColor: theme.accent,
                        onChanged: (d) => setSt(() {
                          isTransparent = false;
                          ch.$3(d.round());
                        }),
                      ),
                    ),
                    SizedBox(width: 30, child: Text('${ch.$2}', style: TextStyle(color: theme.text, fontSize: 12))),
                  ],
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, Colors.transparent),
            child: Text('透明', style: TextStyle(color: theme.muted)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('取消', style: TextStyle(color: theme.muted))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, isTransparent ? Colors.transparent : cur),
            child: Text('确定', style: TextStyle(color: theme.accent)),
          ),
        ],
      ),
    ),
  );
}

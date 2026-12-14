import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'catalog.dart';
import 'model.dart';
import 'theme.dart';
import 'widgets.dart';

class PropsPanel extends StatelessWidget {
  final PcTheme theme;
  final double width;
  final Comp? comp;
  final ProjectModel project;
  final PageModel page;
  final void Function(String key, dynamic value) onChanged;
  final void Function(String key, dynamic value) onPagePropChanged;
  final ValueChanged<String> onPageNameChanged;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onDuplicate;
  final VoidCallback onResetStyle;
  final VoidCallback onToggleHide;
  final VoidCallback onToggleLock;
  final VoidCallback? onSelectParent;
  final VoidCallback onDelete;
  final VoidCallback? onAddColumn;
  final VoidCallback? onRemoveColumn;
  final VoidCallback? onReverseColumns;

  const PropsPanel({
    super.key,
    required this.theme,
    this.width = 320,
    required this.comp,
    required this.project,
    required this.page,
    required this.onChanged,
    required this.onPagePropChanged,
    required this.onPageNameChanged,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDuplicate,
    required this.onResetStyle,
    required this.onToggleHide,
    required this.onToggleLock,
    this.onSelectParent,
    required this.onDelete,
    this.onAddColumn,
    this.onRemoveColumn,
    this.onReverseColumns,
  });

  static const Map<String, String> _alignLabels = {'left': '左对齐', 'center': '居中', 'right': '右对齐'};
  static const Map<String, String> _weightLabels = {'300': '细体', '400': '常规', '600': '半粗', '700': '粗体'};
  static const Map<String, String> _shadowLabels = {'none': '无', 'sm': '小', 'md': '中', 'lg': '大'};
  static const Map<String, String> _dirLabels = {'row': '横向', 'column': '纵向'};

  Map<String, String>? _labelsFor(String key) {
    switch (key) {
      case 'align':
        return _alignLabels;
      case 'fontWeight':
        return _weightLabels;
      case 'shadow':
        return _shadowLabels;
      case 'direction':
        return _dirLabels;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final c = comp;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(left: BorderSide(color: t.border)),
      ),
      child: c == null || c.type == 'page'
          ? _buildPageSettings(context)
          : _buildContent(context, c),
    );
  }

  Widget _buildPageSettings(BuildContext context) {
    final t = theme;
    final rawBg = page.doc.s('bg', '#ffffff');
    final colBg = parseCssColor(rawBg, Colors.white);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
          child: Row(
            children: [
              Icon(Icons.web_asset_rounded, size: 16, color: t.accent),
              const SizedBox(width: 6),
              Text('页面设置', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.text)),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey('page_${page.id}'),
            padding: const EdgeInsets.all(12),
            children: [
              _sectionTitle('当前页面'),
              const SizedBox(height: 8),
              Text('页面名称', style: TextStyle(fontSize: 12, color: t.muted)),
              const SizedBox(height: 5),
              PcInput(
                theme: t,
                value: page.name,
                onChanged: onPageNameChanged,
              ),

              const SizedBox(height: 12),
              Text('页面背景色', style: TextStyle(fontSize: 12, color: t.muted)),
              const SizedBox(height: 5),
              Row(
                children: [
                  GestureDetector(
                    onTap: () async {
                      final picked = await showPcColorDialog(context, t, colBg);
                      if (picked != null) {
                        onPagePropChanged('bg', colorToHex(picked));
                      }
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: colorChan(colBg.a) == 0 ? t.panel2 : colBg,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: t.border),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: PcInput(
                      theme: t,
                      value: rawBg,
                      onChanged: (v) => onPagePropChanged('bg', v),
                    ),
                  ),
                  const SizedBox(width: 6),
                  PcButton(
                    text: '白',
                    theme: t,
                    onPressed: () => onPagePropChanged('bg', '#ffffff'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text('页面描述 (SEO)', style: TextStyle(fontSize: 12, color: t.muted)),
              const SizedBox(height: 5),
              PcInput(
                theme: t,
                value: page.doc.s('description', ''),
                maxLines: 2,
                hint: '导出 HTML 时的 meta description',
                onChanged: (v) => onPagePropChanged('description', v),
              ),
              const SizedBox(height: 12),
              Text('内容最大宽度', style: TextStyle(fontSize: 12, color: t.muted)),
              const SizedBox(height: 5),
              PcInput(
                theme: t,
                value: page.doc.s('maxWidth', '1080px'),
                hint: '例如 1080px / 960px / 100%',
                onChanged: (v) => onPagePropChanged('maxWidth', v),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final preset in const ['1080px', '960px', '768px', '100%']) ...[
                    if (preset != '1080px') const SizedBox(width: 4),
                    Expanded(
                      child: PcButton(
                        text: preset,
                        theme: t,
                        height: 24,
                        padding: EdgeInsets.zero,
                        active: page.doc.s('maxWidth', '1080px').trim() == preset,
                        onPressed: () => onPagePropChanged('maxWidth', preset),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Text('自定义 CSS（导出时注入）', style: TextStyle(fontSize: 12, color: t.muted)),
              const SizedBox(height: 5),
              PcInput(
                theme: t,
                value: page.doc.s('customCss', ''),
                maxLines: 3,
                hint: '例如：h2 { letter-spacing: 1px; }',
                onChanged: (v) => onPagePropChanged('customCss', v),
              ),
              const SizedBox(height: 20),
              Text(
                '提示：点击画布中的组件可编辑组件属性；双击文本、列表项或表格单元格可原地修改。',
                style: TextStyle(fontSize: 12, color: t.muted, height: 1.6),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context, Comp c) {
    final t = theme;
    final td = Catalog.byKey(c.type);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
          child: Row(
            children: [
              Icon(Catalog.iconOf(c.type), size: 16, color: t.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  Catalog.labelOf(c.type),
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.text),
                ),
              ),
              if (onSelectParent != null) ...[
                _iconAction('↰', '选中父级容器 (Alt+↑)', onSelectParent!),
                const SizedBox(width: 3),
              ],
              _iconAction('↑', '上移一层 (Ctrl+↑)', onMoveUp),
              const SizedBox(width: 3),
              _iconAction('↓', '下移一层 (Ctrl+↓)', onMoveDown),
              const SizedBox(width: 3),
              _iconAction('⧉', '复制组件 (Ctrl+D)', onDuplicate),
              const SizedBox(width: 3),
              _iconAction('↺', '重置默认样式', onResetStyle),
              const SizedBox(width: 3),
              _iconAction(
                c.p['hidden'] == true ? '👁' : '◌',
                c.p['hidden'] == true ? '取消隐藏' : '隐藏组件 (预览和导出时不显示)',
                onToggleHide,
              ),
              const SizedBox(width: 3),
              _iconAction(
                c.p['locked'] == true ? '🔒' : '🔓',
                c.p['locked'] == true ? '解锁组件' : '锁定组件 (防误拖/防误删)',
                onToggleLock,
              ),
              const SizedBox(width: 3),
              _iconAction('✕', '删除组件 (Delete)', onDelete, danger: true),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey(c.id),
            padding: const EdgeInsets.all(12),
            children: [
              if (page.doc.children.any((ch) => ch.id == c.id)) ...[
                _sectionTitle('自由画布坐标与尺寸'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('X', style: TextStyle(fontSize: 11.5, color: t.muted)),
                          const SizedBox(height: 4),
                          PcNumber(
                            theme: t,
                            value: c.n('x', 24).round(),
                            min: 0,
                            max: 2400,
                            onChanged: (v) => onChanged('x', v.toDouble()),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Y', style: TextStyle(fontSize: 11.5, color: t.muted)),
                          const SizedBox(height: 4),
                          PcNumber(
                            theme: t,
                            value: c.n('y', 24).round(),
                            min: 0,
                            max: 4000,
                            onChanged: (v) => onChanged('y', v.toDouble()),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('宽度', style: TextStyle(fontSize: 11.5, color: t.muted)),
                          const SizedBox(height: 4),
                          PcNumber(
                            theme: t,
                            value: c.n('freeW', 280).round(),
                            min: 48,
                            max: 1600,
                            onChanged: (v) => onChanged('freeW', v.toDouble()),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('高度', style: TextStyle(fontSize: 11.5, color: t.muted)),
                          const SizedBox(height: 4),
                          PcNumber(
                            theme: t,
                            value: c.n('freeH', 80).round(),
                            min: 28,
                            max: 1600,
                            onChanged: (v) => onChanged('freeH', v.toDouble()),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              if (c.type == 'table') ...[
                _sectionTitle('表格行列快捷操作'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: PcButton(
                        text: '+ 加一行',
                        theme: t,
                        onPressed: () {
                          final headers = c.listStr('header');
                          final rows = c.tableRows('rows');
                          final cols = headers.isNotEmpty
                              ? headers.length
                              : (rows.isNotEmpty ? rows.first.length : 3);
                          rows.add(List<String>.generate(cols, (i) => '数据${i + 1}'));
                          onChanged('rows', rows);
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: PcButton(
                        text: '- 删末行',
                        theme: t,
                        onPressed: c.tableRows('rows').isNotEmpty
                            ? () {
                                final rows = c.tableRows('rows');
                                rows.removeLast();
                                onChanged('rows', rows);
                              }
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: PcButton(
                        text: '+ 加一列',
                        theme: t,
                        onPressed: () {
                          final headers = c.listStr('header');
                          headers.add('列${headers.length + 1}');
                          onChanged('header', headers);
                          final rows = c.tableRows('rows');
                          for (final r in rows) {
                            while (r.length < headers.length) {
                              r.add('-');
                            }
                          }
                          onChanged('rows', rows);
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: PcButton(
                        text: '- 删末列',
                        theme: t,
                        onPressed: c.listStr('header').length > 1
                            ? () {
                                final headers = c.listStr('header');
                                headers.removeLast();
                                onChanged('header', headers);
                                final rows = c.tableRows('rows');
                                for (final r in rows) {
                                  if (r.length > headers.length) {
                                    r.removeRange(headers.length, r.length);
                                  }
                                }
                                onChanged('rows', rows);
                              }
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              if (c.type == 'columns') ...[
                _sectionTitle('分栏列数 (${c.children.length} 列)'),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: PcButton(
                        text: '+ 增加一列',
                        theme: t,
                        onPressed: onAddColumn,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PcButton(
                        text: '- 减少一列',
                        theme: t,
                        onPressed: c.children.length > 1 ? onRemoveColumn : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: PcButton(
                        text: '⇄ 反转',
                        theme: t,
                        onPressed: c.children.length > 1 ? onReverseColumns : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              if (td != null && td.content.isNotEmpty) ...[
                _sectionTitle('内容属性'),
                const SizedBox(height: 8),
                for (final prop in td.content) ...[
                  _buildPropRow(context, c, prop),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 8),
              ],
              if (td != null && td.common.isNotEmpty) ...[
                _sectionTitle('样式属性'),
                const SizedBox(height: 8),
                for (final key in td.common)
                  if (Catalog.common.containsKey(key)) ...[
                    _buildPropRow(context, c, Catalog.common[key]!),
                    const SizedBox(height: 10),
                  ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _iconAction(String text, String tip, VoidCallback onTap, {bool danger = false}) {
    final t = theme;
    return Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: t.panel2,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: t.border),
          ),
          child: Text(
            text,
            style: TextStyle(fontSize: 12, color: danger ? t.danger : t.text),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: theme.muted),
    );
  }

  Widget _buildPropRow(BuildContext context, Comp c, PropDef prop) {
    final t = theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(prop.label, style: TextStyle(fontSize: 12, color: t.muted)),
        const SizedBox(height: 5),
        _buildEditor(context, c, prop),
      ],
    );
  }

  Widget _buildEditor(BuildContext context, Comp c, PropDef prop) {
    final t = theme;
    switch (prop.kind) {
      case PropKind.text:
        if ((c.type == 'image' || c.type == 'video') && prop.key == 'src') {
          return Row(
            children: [
              Expanded(
                child: PcInput(
                  theme: t,
                  value: c.s(prop.key),
                  hint: '输入 URL 或选择本地文件',
                  onChanged: (v) => onChanged(prop.key, v),
                ),
              ),
              const SizedBox(width: 6),
              PcButton(
                text: '选择',
                theme: t,
                onPressed: () async {
                  final res = await FilePicker.platform.pickFiles(
                    type: c.type == 'image' ? FileType.image : FileType.video,
                  );
                  final path = res?.files.single.path;
                  if (path != null && path.isNotEmpty) {
                    onChanged(prop.key, path);
                  }
                },
              ),
              if (c.s(prop.key).isNotEmpty) ...[
                const SizedBox(width: 4),
                PcButton(
                  text: '✕',
                  theme: t,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () => onChanged(prop.key, ''),
                ),
              ],
            ],
          );
        }
        if (prop.key == 'width') {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PcInput(
                theme: t,
                value: c.s(prop.key),
                onChanged: (v) => onChanged(prop.key, v),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  for (final preset in const ['100%', '50%', 'auto', '320px']) ...[
                    if (preset != '100%') const SizedBox(width: 4),
                    Expanded(
                      child: PcButton(
                        text: preset,
                        theme: t,
                        height: 24,
                        padding: EdgeInsets.zero,
                        active: c.s(prop.key).trim().toLowerCase() == preset,
                        onPressed: () => onChanged(prop.key, preset),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          );
        }
        return PcInput(
          theme: t,
          value: c.s(prop.key),
          onChanged: (v) => onChanged(prop.key, v),
        );

      case PropKind.textarea:
        return PcInput(
          theme: t,
          value: c.s(prop.key),
          maxLines: 3,
          onChanged: (v) => onChanged(prop.key, v),
        );

      case PropKind.number:
        return PcNumber(
          theme: t,
          value: c.n(prop.key, prop.min.toDouble()).round().clamp(prop.min, prop.max),
          min: prop.min,
          max: prop.max,
          onChanged: (v) => onChanged(prop.key, v.toDouble()),
        );

      case PropKind.range:
        final val = c.n(prop.key, prop.min.toDouble()).round().clamp(prop.min, prop.max);
        return Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                ),
                child: Slider(
                  value: val.toDouble(),
                  min: prop.min.toDouble(),
                  max: prop.max.toDouble(),
                  activeColor: t.accent,
                  inactiveColor: t.panel3,
                  onChanged: (d) => onChanged(prop.key, d.roundToDouble()),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 48,
              child: PcInput(
                theme: t,
                value: val.toString(),
                textAlign: TextAlign.center,
                onChanged: (s) {
                  final parsed = int.tryParse(s.trim());
                  if (parsed != null) {
                    onChanged(prop.key, parsed.clamp(prop.min, prop.max).toDouble());
                  }
                },
              ),
            ),
          ],
        );

      case PropKind.select:
        final defVal = prop.key == 'fontWeight'
            ? '400'
            : (prop.key == 'lineHeight' ? '1.6' : (prop.options.isNotEmpty ? prop.options.first : ''));
        final cur = c.s(prop.key, defVal);
        return PcSelect(
          theme: t,
          value: cur,
          items: prop.options,
          labels: _labelsFor(prop.key),
          onChanged: (v) => onChanged(prop.key, v),
        );

      case PropKind.color:
        final raw = c.s(prop.key, 'transparent');
        final col = parseCssColor(raw, Colors.transparent);
        return Row(
          children: [
            GestureDetector(
              onTap: () async {
                final picked = await showPcColorDialog(context, t, col);
                if (picked != null) {
                  onChanged(prop.key, colorToHex(picked));
                }
              },
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: colorChan(col.a) == 0 ? t.panel2 : col,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: t.border),
                ),
                child: colorChan(col.a) == 0
                    ? Center(child: Icon(Icons.block_rounded, size: 14, color: t.muted))
                    : null,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: PcInput(
                theme: t,
                value: raw,
                onChanged: (v) => onChanged(prop.key, v),
              ),
            ),
            const SizedBox(width: 6),
            PcButton(
              text: '无',
              theme: t,
              onPressed: () => onChanged(prop.key, 'transparent'),
            ),
          ],
        );

      case PropKind.lines:
        return PcInput(
          theme: t,
          value: c.listStr(prop.key).join('\n'),
          maxLines: 4,
          onChanged: (v) => onChanged(
            prop.key,
            v.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
          ),
        );

      case PropKind.pipe:
        return PcInput(
          theme: t,
          value: c.listStr(prop.key).join(' | '),
          onChanged: (v) => onChanged(
            prop.key,
            v.split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
          ),
        );

      case PropKind.cells:
        final text = c.tableRows(prop.key).map((r) => r.join(' | ')).join('\n');
        return PcInput(
          theme: t,
          value: text,
          maxLines: 4,
          onChanged: (v) {
            final rows = v
                .split('\n')
                .where((line) => line.trim().isNotEmpty)
                .map((line) => line.split('|').map((cell) => cell.trim()).toList())
                .toList();
            onChanged(prop.key, rows);
          },
        );

      case PropKind.link:
        final mode = c.s('linkMode', 'external');
        final pageIds = project.pages.map((p) => p.id).toList();
        final pageLabels = {for (final p in project.pages) p.id: p.name};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PcSegmented(
              theme: t,
              items: const ['外部链接', '项目页面'],
              index: mode == 'internal' ? 1 : 0,
              onChanged: (idx) => onChanged('linkMode', idx == 1 ? 'internal' : 'external'),
            ),
            const SizedBox(height: 6),
            if (mode == 'internal') ...[
              PcSelect(
                theme: t,
                value: pageIds.contains(c.s('linkPage')) ? c.s('linkPage') : '',
                items: pageIds,
                labels: {
                  ...pageLabels,
                  '': '请选择目标页面…',
                },
                onChanged: (v) => onChanged('linkPage', v),
              ),
              if (c.s('linkPage').isNotEmpty && !pageIds.contains(c.s('linkPage'))) ...[
                const SizedBox(height: 4),
                Text(
                  '原目标页面已不存在，请重新选择',
                  style: TextStyle(fontSize: 11.5, color: t.danger),
                ),
              ],
            ]
            else
              PcInput(
                theme: t,
                value: c.s('href', '#'),
                hint: 'https://...',
                onChanged: (v) => onChanged('href', v),
              ),
          ],
        );
    }
  }
}

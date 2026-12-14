import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'catalog.dart';
import 'model.dart';
import 'theme.dart';

class DragPayload {
  final String? paletteType;
  final String? compId;

  const DragPayload.fromPalette(this.paletteType) : compId = null;
  const DragPayload.fromCanvas(this.compId) : paletteType = null;
}

class CanvasArea extends StatefulWidget {
  final PcTheme theme;
  final PageModel page;
  final String? selectedId;
  final String device; // 'desktop' | 'tablet' | 'mobile'
  final double zoom;
  final bool showGuides;
  final ValueChanged<String?> onSelect;
  final ValueChanged<String>? onQuickAdd;
  final void Function(DragPayload payload, String targetParentId, int index) onDropItem;
  final void Function(String compId, String path, String value) onUpdatePath;
  final void Function(String compId, double x, double y, double w, double h)? onUpdateFreeRect;
  final void Function(DragPayload payload, double x, double y)? onDropFree;
  final void Function(String action, String? compId) onContextAction;

  const CanvasArea({
    super.key,
    required this.theme,
    required this.page,
    required this.selectedId,
    required this.device,
    this.zoom = 1.0,
    this.showGuides = false,
    required this.onSelect,
    this.onQuickAdd,
    required this.onDropItem,
    required this.onUpdatePath,
    this.onUpdateFreeRect,
    this.onDropFree,
    required this.onContextAction,
  });

  @override
  State<CanvasArea> createState() => _CanvasAreaState();
}

class _CanvasAreaState extends State<CanvasArea> {
  String? _hoveredId;
  String? _editingId;
  String _editingPath = 'text';
  String? _freeActiveId;
  double _freeX = 0;
  double _freeY = 0;
  double _freeW = 0;
  double _freeH = 0;
  final GlobalKey _freeStageKey = GlobalKey();
  final TextEditingController _inlineCtrl = TextEditingController();
  late final FocusNode _inlineFocus;

  @override
  void initState() {
    super.initState();
    _inlineFocus = FocusNode(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
          _cancelInline();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );
    _inlineFocus.addListener(() {
      if (!_inlineFocus.hasFocus && _editingId != null) {
        _commitInline();
      }
    });
  }

  @override
  void didUpdateWidget(covariant CanvasArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.id != widget.page.id || !identical(oldWidget.page.doc, widget.page.doc)) {
      _editingId = null;
      _freeActiveId = null;
    } else if (_editingId != null) {
      final ed = widget.page.doc.find(_editingId!);
      if (ed == null || ed.p['hidden'] == true || _hasLockedAncestor(_editingId!)) {
        _editingId = null;
      }
    }
  }

  bool _hasLockedAncestor(String compId) {
    Comp? cur = widget.page.doc.find(compId);
    while (cur != null) {
      if (cur.p['locked'] == true) return true;
      if (cur.id == widget.page.doc.id) break;
      cur = widget.page.doc.parentOf(cur.id);
    }
    return false;
  }

  @override
  void dispose() {
    _inlineCtrl.dispose();
    _inlineFocus.dispose();
    super.dispose();
  }

  static String? _defaultInlinePath(Comp c) {
    switch (c.type) {
      case 'heading':
      case 'text':
      case 'button':
        return 'text';
      case 'navbar':
        return 'logo';
      case 'input':
      case 'textarea':
        return 'placeholder';
      default:
        return null;
    }
  }

  static String _readPath(Comp c, String path) {
    final parts = path.split('.');
    if (parts[0] == 'items' || parts[0] == 'header') {
      final list = c.listStr(parts[0]);
      final idx = int.tryParse(parts.length > 1 ? parts[1] : '') ?? -1;
      if (idx >= 0 && idx < list.length) return list[idx];
      return '';
    }
    if (parts[0] == 'rows') {
      final rows = c.tableRows('rows');
      final r = int.tryParse(parts.length > 1 ? parts[1] : '') ?? -1;
      final col = int.tryParse(parts.length > 2 ? parts[2] : '') ?? -1;
      if (r >= 0 && r < rows.length && col >= 0 && col < rows[r].length) {
        return rows[r][col];
      }
      return '';
    }
    return c.s(parts[0]);
  }

  void _startInlinePath(Comp c, String path) {
    if (_hasLockedAncestor(c.id) || c.p['hidden'] == true) return;
    if (_editingId != null && (_editingId != c.id || _editingPath != path)) {
      _commitInline();
    }
    setState(() {
      _editingId = c.id;
      _editingPath = path;
      _inlineCtrl.text = _readPath(c, path);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inlineFocus.requestFocus();
    });
  }

  void _commitInline() {
    final id = _editingId;
    if (id == null) return;
    final path = _editingPath;
    final val = _inlineCtrl.text;
    setState(() => _editingId = null);
    widget.onUpdatePath(id, path, val);
  }

  void _cancelInline() {
    if (_editingId == null) return;
    setState(() => _editingId = null);
  }

  double _stageMaxWidth() {
    switch (widget.device) {
      case 'tablet':
        return 768;
      case 'mobile':
        return 390;
      default:
        final raw = widget.page.doc.s('maxWidth', '1080px').trim().toLowerCase();
        if (raw == '100%') return 1440;
        if (raw.endsWith('px')) {
          return double.tryParse(raw.substring(0, raw.length - 2)) ?? 1080;
        }
        return double.tryParse(raw) ?? 1080;
    }
  }

  void _showCtxMenu(BuildContext context, Offset globalPos, Comp? comp) {
    final t = widget.theme;
    if (comp != null) {
      widget.onSelect(comp.id);
    }
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(globalPos.dx, globalPos.dy, globalPos.dx + 1, globalPos.dy + 1),
      color: t.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: t.border),
      ),
      items: [
        if (comp != null) ...[
          _menuItem('up', '上移一层', Icons.arrow_upward_rounded, t),
          _menuItem('down', '下移一层', Icons.arrow_downward_rounded, t),
          _menuItem('top', '移至顶部', Icons.vertical_align_top_rounded, t),
          _menuItem('bottom', '移至底部', Icons.vertical_align_bottom_rounded, t),
          const PopupMenuDivider(height: 8),
          _menuItem('dup', '复制组件 (Ctrl+D)', Icons.control_point_duplicate_rounded, t),
          _menuItem('copy', '复制到剪贴板 (Ctrl+C)', Icons.content_copy_rounded, t),
          _menuItem('send_to_page', '复制到其他页面…', Icons.drive_file_move_outline, t),
          _menuItem('sync_all_pages', '同步添加到所有其他页面', Icons.library_add_outlined, t),
          _menuItem('copy_style', '复制样式', Icons.format_paint_outlined, t),
          _menuItem('paste_style', '粘贴样式', Icons.format_color_fill_rounded, t),
          _menuItem('wrap_card', '用卡片包裹', Icons.crop_landscape_rounded, t),
          if ((comp.type == 'card' || comp.type == 'group') && comp.children.isNotEmpty)
            _menuItem('unwrap', '解散容器(保留子组件)', Icons.unfold_less_rounded, t),
          _menuItem(
            'toggle_hide',
            comp.p['hidden'] == true ? '取消隐藏' : '隐藏组件',
            comp.p['hidden'] == true ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            t,
          ),
          _menuItem(
            'toggle_lock',
            comp.p['locked'] == true ? '解锁组件' : '锁定组件',
            comp.p['locked'] == true ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
            t,
          ),
        ],
        _menuItem('paste', '粘贴组件 (Ctrl+V)', Icons.content_paste_rounded, t),
        if (comp != null) _menuItem('delete', '删除组件 (Delete)', Icons.delete_outline_rounded, t, danger: true),
        const PopupMenuDivider(height: 8),
        _menuItem('clear', '清空当前页', Icons.cleaning_services_outlined, t, danger: true),
        const PopupMenuDivider(height: 8),
        _menuItem('preview', '预览', Icons.visibility_outlined, t),
        _menuItem('export', '导出当前页 HTML…', Icons.code_rounded, t),
      ],
    ).then((val) {
      if (!mounted) return;
      if (val != null) {
        widget.onContextAction(val, comp?.id);
      }
    });
  }

  PopupMenuItem<String> _menuItem(String value, String label, IconData icon, PcTheme t, {bool danger = false}) {
    final c = danger ? t.danger : t.text;
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      child: Row(
        children: [
          Icon(icon, size: 15, color: c),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(fontSize: 12.5, color: c)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final maxW = _stageMaxWidth();

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        _commitInline();
        FocusManager.instance.primaryFocus?.unfocus();
        widget.onSelect(null);
      },
      onSecondaryTapDown: (d) => _showCtxMenu(context, d.globalPosition, null),
      child: Container(
        color: t.stage,
        alignment: Alignment.topCenter,
        child: LayoutBuilder(
          builder: (context, viewport) {
            final availW = (viewport.maxWidth - 48).clamp(160.0, maxW);
            var freeStageH = 640.0;
            for (final ch in widget.page.doc.children) {
              final cy = _freeActiveId == ch.id ? _freeY : ch.n('y', 24);
              final chH = _freeActiveId == ch.id ? _freeH : ch.n('freeH', Catalog.defaultFreeSize(ch).$2);
              if (cy + chH + 80 > freeStageH) freeStageH = cy + chH + 80;
            }
            final stage = AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: availW,
              constraints: BoxConstraints(minHeight: freeStageH),
              decoration: BoxDecoration(
                color: parseCssColor(widget.page.doc.s('bg', '#ffffff'), Colors.white),
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: t.isDark ? 0.45 : 0.10),
                    blurRadius: 24,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: _buildFreeStage(availW, freeStageH),
            );
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: (viewport.maxWidth - 48).clamp(0.0, double.infinity)),
                  child: Center(
                    child: Align(
                      alignment: Alignment.topCenter,
                      widthFactor: widget.zoom,
                      heightFactor: widget.zoom,
                      child: Transform.scale(
                        scale: widget.zoom,
                        alignment: Alignment.topCenter,
                        child: stage,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  double _snapFree(double v) => widget.showGuides ? (v / 8.0).round() * 8.0 : v.roundToDouble();

  Widget _buildFreeStage(double stageW, double stageH) {
    final t = widget.theme;
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) {
        final box = _freeStageKey.currentContext?.findRenderObject() as RenderBox?;
        var x = 32.0;
        var y = 32.0;
        if (box != null) {
          final local = box.globalToLocal(details.offset);
          var itemW = 280.0;
          if (details.data.paletteType != null) {
            itemW = Catalog.defaultFreeSize(Catalog.create(details.data.paletteType!)).$1;
          } else if (details.data.compId != null) {
            final existing = widget.page.doc.find(details.data.compId!);
            if (existing != null) {
              itemW = existing.n('freeW', Catalog.defaultFreeSize(existing).$1);
            }
          }
          final maxDropX = (stageW - itemW.clamp(48.0, stageW.clamp(48.0, 2400.0))).clamp(0.0, double.infinity);
          x = _snapFree(local.dx.clamp(0.0, maxDropX)).clamp(0.0, maxDropX);
          y = _snapFree(local.dy.clamp(0.0, (stageH - 40).clamp(0.0, double.infinity)));
        }
        widget.onDropFree?.call(details.data, x, y);
      },
      builder: (context, candidates, _) {
        final draggingOver = candidates.isNotEmpty;
        return SizedBox(
          key: _freeStageKey,
          width: stageW,
          height: stageH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (widget.showGuides || draggingOver)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _FreeGridPainter(
                        color: (draggingOver ? t.accent : const Color(0xFF9CA3AF)).withValues(alpha: draggingOver ? 0.35 : 0.25),
                      ),
                    ),
                  ),
                ),
              if (widget.page.doc.children.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: _buildEmptyDropZone(widget.page.doc.id, isPageRoot: true),
                ),
              for (final ch in widget.page.doc.children) _buildFreeformWrapper(ch, stageW, stageH),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFreeformWrapper(Comp c, double stageW, double stageH) {
    final t = widget.theme;
    final defSize = Catalog.defaultFreeSize(c);
    final isActive = _freeActiveId == c.id;
    final maxStageW = stageW.clamp(48.0, 2400.0);
    final rawW = isActive ? _freeW : c.n('freeW', defSize.$1);
    final w = rawW.clamp(48.0, maxStageW);
    final maxStageX = (stageW - w).clamp(0.0, double.infinity);
    final rawX = isActive ? _freeX : c.n('x', 24);
    final x = rawX.clamp(0.0, maxStageX);
    final y = isActive ? _freeY : c.n('y', 24);
    final h = isActive ? _freeH : c.n('freeH', defSize.$2);
    final isSel = widget.selectedId == c.id;
    final isHov = _hoveredId == c.id;
    final isLocked = _hasLockedAncestor(c.id);
    final isHidden = c.p['hidden'] == true;

    final body = CompRenderer(
      comp: c,
      theme: t,
      showGuides: widget.showGuides,
      editingId: _editingId,
      editingPath: _editingPath,
      inlineCtrl: _inlineCtrl,
      inlineFocus: _inlineFocus,
      onCommitInline: _commitInline,
      onStartInlinePath: (comp, path) {
        widget.onSelect(comp.id);
        _startInlinePath(comp, path);
      },
      renderContainerChild: (child) => _buildCompWrapper(child),
      renderEmptyContainer: (container) => _buildEmptyDropZone(container.id),
      renderDropSlot: (parentId, idx) => _buildDropSlot(parentId, idx),
    );

    Widget resizeHandle({
      required Alignment alignment,
      required MouseCursor cursor,
      required void Function(DragUpdateDetails d) onDrag,
    }) {
      return Align(
        alignment: alignment,
        child: Transform.translate(
          offset: Offset(
            alignment.x == 0 ? 0 : (alignment.x < 0 ? -5 : 5),
            alignment.y == 0 ? 0 : (alignment.y < 0 ? -5 : 5),
          ),
          child: MouseRegion(
            cursor: cursor,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) {
                setState(() {
                  _freeActiveId = c.id;
                  _freeX = x;
                  _freeY = y;
                  _freeW = w;
                  _freeH = h;
                });
                widget.onSelect(c.id);
              },
              onPanUpdate: (d) => setState(() => onDrag(d)),
              onPanEnd: (_) {
                final maxX = (stageW - 48.0).clamp(0.0, double.infinity);
                final fx = _snapFree(_freeX).clamp(0.0, maxX);
                final fy = _snapFree(_freeY).clamp(0.0, 4000.0);
                final maxW = (stageW - fx).clamp(48.0, 2400.0);
                final fw = _snapFree(_freeW).clamp(48.0, maxW);
                final fh = _snapFree(_freeH).clamp(28.0, 2400.0);
                setState(() => _freeActiveId = null);
                widget.onUpdateFreeRect?.call(c.id, fx, fy, fw, fh);
              },
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: t.accent, width: 1.8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 3,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Positioned(
      left: x,
      top: y,
      width: w,
      height: h,
      child: MouseRegion(
        cursor: (!isLocked && !isHidden && _editingId != c.id) ? SystemMouseCursors.move : MouseCursor.defer,
        onEnter: (_) => setState(() => _hoveredId = c.id),
        onExit: (_) {
          if (_hoveredId == c.id) setState(() => _hoveredId = null);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_editingId != null && _editingId != c.id) {
              _commitInline();
            }
            if (_editingId != c.id) {
              FocusManager.instance.primaryFocus?.unfocus();
            }
            widget.onSelect(c.id);
          },
          onDoubleTap: () {
            if (isLocked || isHidden) return;
            final path = _defaultInlinePath(c);
            if (path != null) {
              widget.onSelect(c.id);
              _startInlinePath(c, path);
            }
          },
          onSecondaryTapDown: (d) => _showCtxMenu(context, d.globalPosition, c),
          onPanStart: (isLocked || isHidden || _editingId == c.id)
              ? null
              : (_) {
                  setState(() {
                    _freeActiveId = c.id;
                    _freeX = x;
                    _freeY = y;
                    _freeW = w;
                    _freeH = h;
                  });
                  widget.onSelect(c.id);
                },
          onPanUpdate: (isLocked || isHidden || _editingId == c.id)
              ? null
              : (d) {
                  setState(() {
                    final maxX = (stageW - _freeW).clamp(0.0, double.infinity);
                    _freeX = (_freeX + d.delta.dx).clamp(0.0, maxX);
                    _freeY = (_freeY + d.delta.dy).clamp(0.0, 4000.0);
                  });
                },
          onPanEnd: (isLocked || isHidden || _editingId == c.id)
              ? null
              : (_) {
                  final maxX = (stageW - w).clamp(0.0, double.infinity);
                  final fx = _snapFree(_freeX).clamp(0.0, maxX);
                  final fy = _snapFree(_freeY).clamp(0.0, 4000.0);
                  setState(() => _freeActiveId = null);
                  widget.onUpdateFreeRect?.call(c.id, fx, fy, w, h);
                },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: isSel
                          ? t.accent
                          : (isHov ? t.accent.withValues(alpha: 0.55) : Colors.transparent),
                      width: isSel ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  clipBehavior: Clip.hardEdge,
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: isHidden ? Opacity(opacity: 0.35, child: body) : body,
                  ),
                ),
              ),
              if (isSel)
                Positioned(
                  top: -21,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: t.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${Catalog.labelOf(c.type)} · ${x.round()},${y.round()} · ${w.round()}×${h.round()}${isHidden ? ' · 已隐藏' : ''}${isLocked ? ' · 已锁定' : ''}',
                      style: TextStyle(fontSize: 10.5, color: t.onAccent, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              if (isSel && !isLocked && !isHidden) ...[
                resizeHandle(
                  alignment: Alignment.topLeft,
                  cursor: SystemMouseCursors.resizeUpLeftDownRight,
                  onDrag: (d) {
                    final rightEdge = (_freeX + _freeW).clamp(48.0, maxStageW);
                    final bottomEdge = (_freeY + _freeH).clamp(28.0, 4000.0);
                    final nextW = (_freeW - d.delta.dx).clamp(48.0, rightEdge);
                    final nextH = (_freeH - d.delta.dy).clamp(28.0, bottomEdge);
                    _freeX = rightEdge - nextW;
                    _freeY = bottomEdge - nextH;
                    _freeW = nextW;
                    _freeH = nextH;
                  },
                ),
                resizeHandle(
                  alignment: Alignment.topCenter,
                  cursor: SystemMouseCursors.resizeUpDown,
                  onDrag: (d) {
                    final bottomEdge = (_freeY + _freeH).clamp(28.0, 4000.0);
                    final nextH = (_freeH - d.delta.dy).clamp(28.0, bottomEdge);
                    _freeY = bottomEdge - nextH;
                    _freeH = nextH;
                  },
                ),
                resizeHandle(
                  alignment: Alignment.topRight,
                  cursor: SystemMouseCursors.resizeUpRightDownLeft,
                  onDrag: (d) {
                    final maxW = (stageW - _freeX).clamp(48.0, maxStageW);
                    final bottomEdge = (_freeY + _freeH).clamp(28.0, 4000.0);
                    final nextW = (_freeW + d.delta.dx).clamp(48.0, maxW);
                    final nextH = (_freeH - d.delta.dy).clamp(28.0, bottomEdge);
                    _freeW = nextW;
                    _freeY = bottomEdge - nextH;
                    _freeH = nextH;
                  },
                ),
                resizeHandle(
                  alignment: Alignment.centerRight,
                  cursor: SystemMouseCursors.resizeLeftRight,
                  onDrag: (d) {
                    final maxW = (stageW - _freeX).clamp(48.0, maxStageW);
                    _freeW = (_freeW + d.delta.dx).clamp(48.0, maxW);
                  },
                ),
                resizeHandle(
                  alignment: Alignment.bottomRight,
                  cursor: SystemMouseCursors.resizeUpLeftDownRight,
                  onDrag: (d) {
                    final maxW = (stageW - _freeX).clamp(48.0, maxStageW);
                    _freeW = (_freeW + d.delta.dx).clamp(48.0, maxW);
                    _freeH = (_freeH + d.delta.dy).clamp(28.0, 2400.0);
                  },
                ),
                resizeHandle(
                  alignment: Alignment.bottomCenter,
                  cursor: SystemMouseCursors.resizeUpDown,
                  onDrag: (d) => _freeH = (_freeH + d.delta.dy).clamp(28.0, 2400.0),
                ),
                resizeHandle(
                  alignment: Alignment.bottomLeft,
                  cursor: SystemMouseCursors.resizeUpRightDownLeft,
                  onDrag: (d) {
                    final rightEdge = (_freeX + _freeW).clamp(48.0, maxStageW);
                    final nextW = (_freeW - d.delta.dx).clamp(48.0, rightEdge);
                    _freeX = rightEdge - nextW;
                    _freeW = nextW;
                    _freeH = (_freeH + d.delta.dy).clamp(28.0, 2400.0);
                  },
                ),
                resizeHandle(
                  alignment: Alignment.centerLeft,
                  cursor: SystemMouseCursors.resizeLeftRight,
                  onDrag: (d) {
                    final rightEdge = (_freeX + _freeW).clamp(48.0, maxStageW);
                    final nextW = (_freeW - d.delta.dx).clamp(48.0, rightEdge);
                    _freeX = rightEdge - nextW;
                    _freeW = nextW;
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyDropZone(String parentId, {bool isPageRoot = false}) {
    final t = widget.theme;
    final parentLocked = _hasLockedAncestor(parentId);
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) => !parentLocked && d.data.compId != parentId,
      onAcceptWithDetails: (details) {
        widget.onDropItem(details.data, parentId, 0);
      },
      builder: (context, candidates, rejected) {
        final active = candidates.isNotEmpty;
        return Container(
          height: isPageRoot ? 280 : 64,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? t.accent.withValues(alpha: 0.10) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? t.accent : const Color(0xFFD1D5DB),
              style: BorderStyle.solid,
              width: active ? 2 : 1,
            ),
          ),
          child: isPageRoot
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '从左侧拖拽组件到此处，或点击下方快速添加',
                      style: TextStyle(
                        fontSize: 13,
                        color: active ? t.accent : const Color(0xFF9CA3AF),
                      ),
                    ),
                    if (widget.onQuickAdd != null) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final item in const [
                            ('navbar', '导航栏'),
                            ('heading', '标题'),
                            ('text', '段落'),
                            ('button', '按钮'),
                            ('card', '卡片'),
                            ('columns', '分栏'),
                          ])
                            OutlinedButton(
                              onPressed: () => widget.onQuickAdd!(item.$1),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: t.accent,
                                side: BorderSide(color: t.border),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text('+ ${item.$2}', style: const TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
                    ],
                  ],
                )
              : Text(
                  '拖入组件',
                  style: TextStyle(
                    fontSize: 13,
                    color: active ? t.accent : const Color(0xFF9CA3AF),
                  ),
                ),
        );
      },
    );
  }

  List<Widget> _buildChildrenList(Comp parent) {
    final list = <Widget>[];
    for (var i = 0; i < parent.children.length; i++) {
      list.add(_buildDropSlot(parent.id, i));
      list.add(_buildCompWrapper(parent.children[i]));
    }
    list.add(_buildDropSlot(parent.id, parent.children.length));
    return list;
  }

  Widget _buildDropSlot(String parentId, int index) {
    final t = widget.theme;
    final parentLocked = _hasLockedAncestor(parentId);
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) => !parentLocked && d.data.compId != parentId,
      onAcceptWithDetails: (d) => widget.onDropItem(d.data, parentId, index),
      builder: (context, candidates, rejected) {
        final active = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          height: active ? 18 : 6,
          margin: const EdgeInsets.symmetric(vertical: 1),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? t.accent.withValues(alpha: 0.18) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: active ? Border.all(color: t.accent, width: 1.5) : null,
          ),
          child: active
              ? Container(
                  width: 48,
                  height: 3,
                  decoration: BoxDecoration(
                    color: t.accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _buildCompWrapper(Comp c) {
    final t = widget.theme;
    final isSel = widget.selectedId == c.id;
    final isHov = _hoveredId == c.id;

    final body = CompRenderer(
      comp: c,
      theme: t,
      showGuides: widget.showGuides,
      editingId: _editingId,
      editingPath: _editingPath,
      inlineCtrl: _inlineCtrl,
      inlineFocus: _inlineFocus,
      onCommitInline: _commitInline,
      onStartInlinePath: (comp, path) {
        widget.onSelect(comp.id);
        _startInlinePath(comp, path);
      },
      renderContainerChild: (child) => _buildCompWrapper(child),
      renderEmptyContainer: (container) => _buildEmptyDropZone(container.id),
      renderDropSlot: (parentId, idx) => _buildDropSlot(parentId, idx),
    );

    final wrapped = MouseRegion(
      onEnter: (_) => setState(() => _hoveredId = c.id),
      onExit: (_) {
        if (_hoveredId == c.id) setState(() => _hoveredId = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_editingId != null && _editingId != c.id) {
            _commitInline();
          }
          if (_editingId != c.id) {
            FocusManager.instance.primaryFocus?.unfocus();
          }
          widget.onSelect(c.id);
        },
        onDoubleTap: () {
          if (_hasLockedAncestor(c.id) || c.p['hidden'] == true) return;
          final path = _defaultInlinePath(c);
          if (path != null) {
            widget.onSelect(c.id);
            _startInlinePath(c, path);
          }
        },
        onSecondaryTapDown: (d) => _showCtxMenu(context, d.globalPosition, c),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: isSel
                      ? t.accent
                      : (isHov ? t.accent.withValues(alpha: 0.55) : Colors.transparent),
                  width: isSel ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(4),
              ),
              child: c.p['hidden'] == true ? Opacity(opacity: 0.35, child: body) : body,
            ),
            if (isSel)
              Positioned(
                top: -18,
                left: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: t.accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${Catalog.labelOf(c.type)}${c.p['hidden'] == true ? ' · 已隐藏' : ''}${c.p['locked'] == true ? ' · 已锁定' : ''}',
                    style: TextStyle(fontSize: 10.5, color: t.onAccent, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    return Draggable<DragPayload>(
      maxSimultaneousDrags: (_hasLockedAncestor(c.id) || c.p['hidden'] == true) ? 0 : 1,
      data: DragPayload.fromCanvas(c.id),
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: t.panel,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: t.accent),
          ),
          child: Text(Catalog.labelOf(c.type), style: TextStyle(fontSize: 12, color: t.text)),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: wrapped),
      child: wrapped,
    );
  }
}

class CompRenderer extends StatelessWidget {
  final Comp comp;
  final PcTheme theme;
  final bool previewMode;
  final bool showGuides;
  final String? editingId;
  final String? editingPath;
  final TextEditingController? inlineCtrl;
  final FocusNode? inlineFocus;
  final VoidCallback? onCommitInline;
  final void Function(Comp comp, String path)? onStartInlinePath;
  final Widget Function(Comp child)? renderContainerChild;
  final Widget Function(Comp container)? renderEmptyContainer;
  final Widget Function(String parentId, int idx)? renderDropSlot;
  final ValueChanged<String>? onNavigatePage;

  const CompRenderer({
    super.key,
    required this.comp,
    required this.theme,
    this.previewMode = false,
    this.showGuides = false,
    this.editingId,
    this.editingPath,
    this.inlineCtrl,
    this.inlineFocus,
    this.onCommitInline,
    this.onStartInlinePath,
    this.renderContainerChild,
    this.renderEmptyContainer,
    this.renderDropSlot,
    this.onNavigatePage,
  });

  static TextAlign parseAlign(String s) {
    switch (s) {
      case 'center':
        return TextAlign.center;
      case 'right':
        return TextAlign.right;
      default:
        return TextAlign.left;
    }
  }

  static FontWeight parseWeight(String s) {
    switch (s) {
      case '300':
        return FontWeight.w300;
      case '600':
        return FontWeight.w600;
      case '700':
        return FontWeight.w700;
      default:
        return FontWeight.w400;
    }
  }

  static bool _isSafeLocalPath(String path) {
    if (path.isEmpty) return false;
    if (path.startsWith(r'\\') || path.startsWith('//')) return false;
    if (path.startsWith(r'\\.\') || path.startsWith(r'\\?\')) return false;
    return File(path).isAbsolute;
  }

  static String? _resolveExternalTarget(String rawTarget, {bool checkFileExists = true}) {
    final target = rawTarget.trim();
    if (target.isEmpty) return null;
    final uri = Uri.tryParse(target);
    if (uri != null) {
      final scheme = uri.scheme.toLowerCase();
      if ((scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty) {
        return uri.toString();
      }
      if (scheme == 'mailto' && uri.path.isNotEmpty) {
        return uri.toString();
      }
      if (scheme == 'file') {
        try {
          final fp = uri.toFilePath(windows: Platform.isWindows);
          if (_isSafeLocalPath(fp) && (!checkFileExists || File(fp).existsSync())) {
            return fp;
          }
        } catch (_) {
          return null;
        }
        return null;
      }
    }
    if (_isSafeLocalPath(target) && (!checkFileExists || File(target).existsSync())) {
      return target;
    }
    return null;
  }

  static void _launchExternal(String rawTarget) {
    final safeTarget = _resolveExternalTarget(rawTarget, checkFileExists: true);
    if (safeTarget == null) return;
    if (Platform.isWindows) {
      Process.run('rundll32', ['url.dll,FileProtocolHandler', safeTarget]);
    } else if (Platform.isMacOS) {
      Process.run('open', [safeTarget]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [safeTarget]);
    }
  }

  static List<BoxShadow> parseShadow(String k) {
    switch (k) {
      case 'sm':
        return [BoxShadow(color: const Color(0xFF101828).withValues(alpha: 0.10), blurRadius: 3, offset: const Offset(0, 1))];
      case 'md':
        return [BoxShadow(color: const Color(0xFF101828).withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4))];
      case 'lg':
        return [BoxShadow(color: const Color(0xFF101828).withValues(alpha: 0.18), blurRadius: 32, offset: const Offset(0, 14))];
      default:
        return const [];
    }
  }

  double? _parseWidth(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty || s == '100%') return double.infinity;
    if (s == 'auto') return null;
    if (s.endsWith('px')) {
      return double.tryParse(s.substring(0, s.length - 2));
    }
    return double.tryParse(s);
  }

  Alignment _boxAlignment() {
    switch (comp.s('align', 'left')) {
      case 'center':
        return Alignment.center;
      case 'right':
        return Alignment.centerRight;
      default:
        return Alignment.centerLeft;
    }
  }

  Widget _wrapWidth(Widget child, {String def = '100%'}) {
    final raw = comp.s('width', def).trim().toLowerCase();
    final boxAlign = _boxAlignment();
    if (raw.endsWith('%') && raw != '100%') {
      final pct = double.tryParse(raw.substring(0, raw.length - 1));
      if (pct != null && pct > 0) {
        return FractionallySizedBox(
          alignment: boxAlign,
          widthFactor: (pct / 100).clamp(0.05, 1.0),
          child: child,
        );
      }
    }
    final w = _parseWidth(raw);
    if (w == null) {
      return Align(alignment: boxAlign, child: child);
    }
    if (w == double.infinity) {
      return SizedBox(width: double.infinity, child: child);
    }
    return Align(
      alignment: boxAlign,
      child: SizedBox(width: w, child: child),
    );
  }

  bool _isEditingPath(String path) =>
      !previewMode && editingId == comp.id && editingPath == path && inlineCtrl != null;

  Widget _inlineField(TextStyle style, {TextAlign align = TextAlign.left, int? maxLines = 1}) {
    return TextField(
      controller: inlineCtrl,
      focusNode: inlineFocus,
      maxLines: maxLines,
      textAlign: align,
      style: style,
      decoration: const InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero),
      onSubmitted: (_) => onCommitInline?.call(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = comp;
    if (previewMode && c.p['hidden'] == true) {
      return const SizedBox.shrink();
    }
    final pad = c.n('padding', 0);
    final rad = c.n('radius', 0);
    final bg = parseCssColor(c.s('bg', 'transparent'), Colors.transparent);
    final bd = parseCssColor(c.s('border', 'transparent'), Colors.transparent);
    final shadow = parseShadow(c.s('shadow', 'none'));

    switch (c.type) {
      case 'heading':
      case 'text':
        final isHeading = c.type == 'heading';
        final style = TextStyle(
          fontSize: c.n('fontSize', isHeading ? 30 : 16),
          fontWeight: parseWeight(c.s('fontWeight', isHeading ? '700' : '400')),
          color: parseCssColor(c.s('color', isHeading ? '#111827' : '#4b5563'), const Color(0xFF111827)),
          height: c.n('lineHeight', 1.6),
        );
        final align = parseAlign(c.s('align', 'left'));
        return _wrapWidth(
          Container(
            padding: EdgeInsets.all(pad),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(rad),
              boxShadow: shadow,
            ),
            child: _isEditingPath('text')
                ? _inlineField(style, align: align, maxLines: null)
                : Text(c.s('text'), textAlign: align, style: style),
          ),
        );

      case 'image':
        final src = c.s('src').trim();
        Widget img;
        if (src.startsWith('data:image/') && src.contains(',')) {
          try {
            final b64 = src.substring(src.indexOf(',') + 1);
            img = Image.memory(
              base64Decode(b64),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _imgPlaceholder(c.s('alt', '图片加载失败')),
            );
          } catch (_) {
            img = _imgPlaceholder(c.s('alt', '图片格式无效'));
          }
        } else if (src.startsWith('http://') || src.startsWith('https://')) {
          img = Image.network(
            src,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _imgPlaceholder(c.s('alt', '图片加载失败')),
          );
        } else if (src.isNotEmpty) {
          img = Image.file(
            File(src),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _imgPlaceholder(c.s('alt', '图片加载失败')),
          );
        } else {
          img = _imgPlaceholder('图片占位（在右侧设置图片地址或选择本地图片）');
        }
        final imgH = _parseWidth(c.s('height', 'auto'));
        return _wrapWidth(
          Padding(
            padding: EdgeInsets.all(pad),
            child: Container(
              height: imgH != null && imgH.isFinite ? imgH : null,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(rad),
                boxShadow: shadow,
              ),
              clipBehavior: Clip.antiAlias,
              child: imgH != null && imgH.isFinite ? SizedBox.expand(child: img) : img,
            ),
          ),
        );

      case 'button':
        final bPad = c.n('padding', 11);
        final btnStyle = TextStyle(
          fontSize: c.n('fontSize', 15),
          fontWeight: parseWeight(c.s('fontWeight', '600')),
          color: parseCssColor(c.s('color', '#ffffff'), Colors.white),
        );
        final btn = Container(
          padding: EdgeInsets.symmetric(horizontal: bPad * 2, vertical: bPad),
          decoration: BoxDecoration(
            color: parseCssColor(c.s('bg', '#2563eb'), const Color(0xFF2563EB)),
            borderRadius: BorderRadius.circular(c.n('radius', 8)),
            boxShadow: parseShadow(c.s('shadow', 'sm')),
          ),
          child: _isEditingPath('text')
              ? IntrinsicWidth(child: _inlineField(btnStyle))
              : Text(c.s('text', '按钮'), textAlign: TextAlign.center, style: btnStyle),
        );
        final wrappedBtn = _wrapWidth(btn, def: 'auto');
        if (previewMode) {
          final mode = c.s('linkMode', 'external');
          final linkPage = c.s('linkPage');
          final href = c.s('href', '#').trim();
          if (mode == 'internal' && linkPage.isNotEmpty) {
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => onNavigatePage?.call(linkPage),
                child: wrappedBtn,
              ),
            );
          }
          if (mode == 'external' && (href.startsWith('http://') || href.startsWith('https://') || href.startsWith('mailto:'))) {
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _launchExternal(href),
                child: wrappedBtn,
              ),
            );
          }
        }
        return wrappedBtn;

      case 'input':
      case 'textarea':
        final isArea = c.type == 'textarea';
        final fg = parseCssColor(c.s('color', '#111827'), const Color(0xFF111827));
        final fs = c.n('fontSize', 14);
        return _wrapWidth(
          Container(
            height: isArea ? c.n('height', 90) : null,
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: c.n('padding', 10)),
            decoration: BoxDecoration(
              color: parseCssColor(c.s('bg', '#ffffff'), Colors.white),
              border: Border.all(color: parseCssColor(c.s('border', '#d1d5db'), const Color(0xFFD1D5DB))),
              borderRadius: BorderRadius.circular(c.n('radius', 8)),
            ),
            child: previewMode
                ? TextFormField(
                    key: ValueKey('prev_tf_${c.id}_${c.s('value')}'),
                    initialValue: c.s('value'),
                    maxLines: isArea ? null : 1,
                    style: TextStyle(fontSize: fs, color: fg),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: c.s('placeholder', '请输入内容'),
                      hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                    ),
                  )
                : (_isEditingPath('placeholder')
                    ? _inlineField(TextStyle(fontSize: fs, color: fg))
                    : Text(
                        c.s('value').isNotEmpty ? c.s('value') : c.s('placeholder', '请输入内容'),
                        style: TextStyle(
                          fontSize: fs,
                          color: c.s('value').isNotEmpty ? fg : const Color(0xFF9CA3AF),
                        ),
                      )),
          ),
        );

      case 'select':
        final opts = c.listStr('options');
        final sel = c.s('value').isNotEmpty ? c.s('value') : (opts.isNotEmpty ? opts.first : '请选择');
        final fg = parseCssColor(c.s('color', '#111827'), const Color(0xFF111827));
        final fs = c.n('fontSize', 14);
        return _wrapWidth(
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: previewMode ? 2 : c.n('padding', 10)),
            decoration: BoxDecoration(
              color: parseCssColor(c.s('bg', '#ffffff'), Colors.white),
              border: Border.all(color: parseCssColor(c.s('border', '#d1d5db'), const Color(0xFFD1D5DB))),
              borderRadius: BorderRadius.circular(c.n('radius', 8)),
            ),
            child: previewMode && opts.isNotEmpty
                ? _PreviewSelect(key: ValueKey('prev_sel_${c.id}'), options: opts, initial: sel, fontSize: fs, color: fg)
                : Row(
                    children: [
                      Expanded(
                        child: Text(sel, style: TextStyle(fontSize: fs, color: fg)),
                      ),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: Color(0xFF6B7280)),
                    ],
                  ),
          ),
        );

      case 'columns':
        final gap = c.n('gap', 16);
        final kids = c.children;
        return _wrapWidth(
          LayoutBuilder(
            builder: (context, constraints) {
              final isCol = c.s('direction', 'row') == 'column' || constraints.maxWidth < 608;
              return Container(
                padding: EdgeInsets.all(pad),
                decoration: BoxDecoration(
                  color: bg,
                  border: !previewMode && showGuides
                      ? Border.all(color: const Color(0xFF9CA3AF).withValues(alpha: 0.45), width: 1)
                      : null,
                  borderRadius: BorderRadius.circular(rad),
                  boxShadow: shadow,
                ),
                child: kids.isEmpty
                    ? (previewMode
                        ? const SizedBox(height: 24)
                        : (renderEmptyContainer?.call(c) ?? const SizedBox(height: 48)))
                    : (isCol
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < kids.length; i++) ...[
                                if (i > 0) SizedBox(height: gap),
                                _renderChild(kids[i]),
                              ],
                            ],
                          )
                        : IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < kids.length; i++) ...[
                                  if (i > 0) SizedBox(width: gap),
                                  Expanded(child: _renderChild(kids[i])),
                                ],
                              ],
                            ),
                          )),
              );
            },
          ),
        );

      case 'column':
      case 'card':
      case 'group':
        final kids = c.children;
        Widget inner;
        if (kids.isEmpty) {
          inner = previewMode
              ? const SizedBox(height: 24)
              : (renderEmptyContainer?.call(c) ?? const SizedBox(height: 48));
        } else {
          final childrenWidgets = <Widget>[];
          for (var i = 0; i < kids.length; i++) {
            if (!previewMode && renderDropSlot != null) {
              childrenWidgets.add(renderDropSlot!(c.id, i));
            }
            childrenWidgets.add(_renderChild(kids[i]));
          }
          if (!previewMode && renderDropSlot != null) {
            childrenWidgets.add(renderDropSlot!(c.id, kids.length));
          }
          inner = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: childrenWidgets,
          );
        }
        final box = Container(
          padding: EdgeInsets.all(pad),
          decoration: BoxDecoration(
            color: bg,
            border: (bd.a * 255.0).round().clamp(0, 255) == 0
                ? (!previewMode && showGuides
                    ? Border.all(color: const Color(0xFF9CA3AF).withValues(alpha: 0.45), width: 1)
                    : null)
                : Border.all(color: bd),
            borderRadius: BorderRadius.circular(rad),
            boxShadow: shadow,
          ),
          child: inner,
        );
        return c.type == 'column' ? box : _wrapWidth(box);

      case 'divider':
        return _wrapWidth(
          Padding(
            padding: EdgeInsets.symmetric(vertical: c.n('padding', 10)),
            child: Container(
              height: c.n('thickness', 1),
              color: parseCssColor(c.s('color', '#e5e7eb'), const Color(0xFFE5E7EB)),
            ),
          ),
        );

      case 'spacer':
        return _wrapWidth(
          Container(
            height: c.n('height', 32),
            decoration: previewMode
                ? null
                : BoxDecoration(
                    border: Border.all(color: const Color(0xFFE5E7EB).withValues(alpha: 0.6)),
                  ),
          ),
        );

      case 'list':
        final lPad = c.n('padding', 12);
        final items = c.listStr('items');
        final col = parseCssColor(c.s('color', '#374151'), const Color(0xFF374151));
        final fs = c.n('fontSize', 15);
        final itemStyle = TextStyle(color: col, fontSize: fs, height: c.n('lineHeight', 1.6));
        return _wrapWidth(
          Container(
            padding: EdgeInsets.fromLTRB(lPad + 20, lPad, lPad + 12, lPad),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(rad)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('•  ', style: TextStyle(color: col, fontSize: fs)),
                        Expanded(
                          child: previewMode
                              ? Text(items[i], style: itemStyle)
                              : GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onDoubleTap: () => onStartInlinePath?.call(c, 'items.$i'),
                                  child: _isEditingPath('items.$i')
                                      ? _inlineField(itemStyle)
                                      : Text(items[i], style: itemStyle),
                                ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );

      case 'table':
        final tPad = c.n('padding', 10);
        final headers = c.listStr('header');
        final rows = c.tableRows('rows');
        final bdCol = parseCssColor(c.s('border', '#e5e7eb'), const Color(0xFFE5E7EB));
        final txtCol = parseCssColor(c.s('color', '#111827'), const Color(0xFF111827));
        final fs = c.n('fontSize', 14);
        final rawCols = headers.isNotEmpty ? headers.length : (rows.isNotEmpty ? rows.first.length : 1);
        final colCount = rawCols < 1 ? 1 : rawCols;
        final headStyle = TextStyle(fontSize: fs, fontWeight: FontWeight.w600, color: txtCol);
        final cellStyle = TextStyle(fontSize: fs, color: txtCol);
        return _wrapWidth(
          Container(
            decoration: BoxDecoration(
              color: parseCssColor(c.s('bg', '#ffffff'), Colors.white),
              borderRadius: BorderRadius.circular(rad),
              border: Border.all(color: bdCol),
            ),
            clipBehavior: Clip.antiAlias,
            child: Table(
              border: TableBorder(horizontalInside: BorderSide(color: bdCol)),
              children: [
                if (headers.isNotEmpty)
                  TableRow(
                    decoration: const BoxDecoration(color: Color(0xFFF3F4F6)),
                    children: [
                      for (var col = 0; col < colCount; col++)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: previewMode ? null : () => onStartInlinePath?.call(c, 'header.$col'),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: tPad),
                            child: _isEditingPath('header.$col')
                                ? _inlineField(headStyle)
                                : Text(col < headers.length ? headers[col] : '', style: headStyle),
                          ),
                        ),
                    ],
                  ),
                for (var r = 0; r < rows.length; r++)
                  TableRow(
                    children: [
                      for (var col = 0; col < colCount; col++)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: previewMode ? null : () => onStartInlinePath?.call(c, 'rows.$r.$col'),
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: tPad),
                            child: _isEditingPath('rows.$r.$col')
                                ? _inlineField(cellStyle)
                                : Text(col < rows[r].length ? rows[r][col] : '', style: cellStyle),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );

      case 'video':
        final src = c.s('src').trim();
        final canOpen = previewMode && _resolveExternalTarget(src, checkFileExists: false) != null;
        final vidBox = Container(
          height: c.n('height', 320),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(c.n('radius', 8)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.play_circle_outline_rounded, size: 42, color: Color(0xFF8B93A7)),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  src.isEmpty
                      ? '视频占位'
                      : (previewMode
                          ? (canOpen ? '点击使用系统播放器打开：$src' : '无法直接打开此视频地址：$src')
                          : src),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF8B93A7)),
                ),
              ),
            ],
          ),
        );
        if (canOpen) {
          return _wrapWidth(
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _launchExternal(src),
                child: vidBox,
              ),
            ),
          );
        }
        return _wrapWidth(vidBox);

      case 'navbar':
        final fs = c.n('fontSize', 15);
        final col = parseCssColor(c.s('color', '#ffffff'), Colors.white);
        final links = c.listStr('links');
        final logoStyle = TextStyle(fontSize: fs + 2, fontWeight: FontWeight.w700, color: col);
        return _wrapWidth(
          Container(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: c.n('padding', 16)),
            color: parseCssColor(c.s('bg', '#111827'), const Color(0xFF111827)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: _isEditingPath('logo')
                      ? ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 60, maxWidth: 220),
                          child: _inlineField(logoStyle),
                        )
                      : Text(
                          c.s('logo', '我的站点'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: logoStyle,
                        ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 18,
                    runSpacing: 8,
                    children: links.map((l) {
                      final txt = Text(l, style: TextStyle(fontSize: fs, color: col));
                      if (!previewMode || onNavigatePage == null) return txt;
                      return MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () => onNavigatePage!('name:$l'),
                          child: txt,
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _renderChild(Comp child) {
    if (!previewMode && renderContainerChild != null) {
      return renderContainerChild!(child);
    }
    return CompRenderer(
      comp: child,
      theme: theme,
      previewMode: previewMode,
      showGuides: showGuides,
      onNavigatePage: onNavigatePage,
    );
  }

  Widget _imgPlaceholder(String label) {
    return Container(
      height: 180,
      width: double.infinity,
      color: const Color(0xFFF3F4F6),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.image_outlined, size: 36, color: Color(0xFF9CA3AF)),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7280))),
        ],
      ),
    );
  }
}

class _PreviewSelect extends StatefulWidget {
  final List<String> options;
  final String initial;
  final double fontSize;
  final Color color;

  const _PreviewSelect({
    super.key,
    required this.options,
    required this.initial,
    required this.fontSize,
    required this.color,
  });

  @override
  State<_PreviewSelect> createState() => _PreviewSelectState();
}

class _PreviewSelectState extends State<_PreviewSelect> {
  late String _val;

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    final unique = widget.options.toSet().toList();
    _val = unique.contains(widget.initial)
        ? widget.initial
        : (unique.isNotEmpty ? unique.first : '');
  }

  @override
  void didUpdateWidget(covariant _PreviewSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    final unique = widget.options.toSet().toList();
    if (!_sameList(oldWidget.options, widget.options) || oldWidget.initial != widget.initial) {
      if (!unique.contains(_val) || oldWidget.initial != widget.initial) {
        _val = unique.contains(widget.initial)
            ? widget.initial
            : (unique.isNotEmpty ? unique.first : '');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final unique = widget.options.toSet().toList();
    if (unique.isEmpty) return const SizedBox.shrink();
    final safeVal = unique.contains(_val) ? _val : unique.first;
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: safeVal,
        isExpanded: true,
        isDense: true,
        style: TextStyle(fontSize: widget.fontSize, color: widget.color),
        items: unique
            .map((o) => DropdownMenuItem<String>(value: o, child: Text(o)))
            .toList(),
        onChanged: (v) {
          if (v != null) setState(() => _val = v);
        },
      ),
    );
  }
}

class _FreeGridPainter extends CustomPainter {
  final Color color;

  const _FreeGridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const step = 24.0;
    for (double x = step; x < size.width; x += step) {
      for (double y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FreeGridPainter oldDelegate) => oldDelegate.color != color;
}

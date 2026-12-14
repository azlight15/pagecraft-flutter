import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'canvas.dart';
import 'export.dart';
import 'model.dart';
import 'theme.dart';
import 'widgets.dart';

class PreviewDialog extends StatefulWidget {
  final PcTheme theme;
  final ProjectModel project;
  final String initialPageId;

  const PreviewDialog({
    super.key,
    required this.theme,
    required this.project,
    required this.initialPageId,
  });

  @override
  State<PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<PreviewDialog> {
  late String _pageId;
  int _deviceIdx = 0; // 0: desktop, 1: tablet, 2: mobile

  @override
  void initState() {
    super.initState();
    _pageId = widget.initialPageId;
  }

  PageModel get _currentPage {
    for (final p in widget.project.pages) {
      if (p.id == _pageId) return p;
    }
    return widget.project.pages.first;
  }

  double _maxWidth(PageModel pg) {
    switch (_deviceIdx) {
      case 1:
        return 768;
      case 2:
        return 390;
      default:
        final raw = pg.doc.s('maxWidth', '1080px').trim().toLowerCase();
        if (raw == '100%') return 1440;
        if (raw.endsWith('px')) {
          return double.tryParse(raw.substring(0, raw.length - 2)) ?? 1080;
        }
        return double.tryParse(raw) ?? 1080;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final pageIds = widget.project.pages.map((p) => p.id).toList();
    final pageLabels = {for (final p in widget.project.pages) p.id: p.name};
    final pg = _currentPage;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          color: t.stage,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: t.panel,
                border: Border(bottom: BorderSide(color: t.border)),
              ),
              child: Row(
                children: [
                  Icon(Icons.visibility_outlined, size: 17, color: t.accent),
                  const SizedBox(width: 8),
                  Text('预览模式', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.text)),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 160,
                    child: PcSelect(
                      theme: t,
                      value: pg.id,
                      items: pageIds,
                      labels: pageLabels,
                      onChanged: (v) => setState(() => _pageId = v),
                    ),
                  ),
                  const Spacer(),
                  PcSegmented(
                    theme: t,
                    items: const ['桌面', '平板', '手机'],
                    index: _deviceIdx,
                    onChanged: (i) => setState(() => _deviceIdx = i),
                  ),
                  const SizedBox(width: 8),
                  PcButton(
                    text: '导出 HTML',
                    theme: t,
                    onPressed: () async {
                      final fmap = Exporter.fileMap(widget.project);
                      final out = await FilePicker.platform.saveFile(
                        dialogTitle: '导出当前页面 HTML',
                        fileName: fmap[pg.id] ?? 'index.html',
                        allowedExtensions: ['html'],
                        type: FileType.custom,
                      );
                      if (out == null) return;
                      final assets = await Exporter.inlineImageAssets(pg.doc);
                      final html = Exporter.pageHtml(pg, fmap, assets);
                      await File(out).writeAsString(html, flush: true);
                    },
                  ),
                  const SizedBox(width: 8),
                  PcButton(
                    text: '浏览器打开',
                    theme: t,
                    onPressed: () async {
                      final fmap = Exporter.fileMap(widget.project);
                      final assets = await Exporter.inlineImageAssets(pg.doc);
                      final html = Exporter.pageHtml(pg, fmap, assets);
                      final outPath = p.join(
                        Directory.systemTemp.path,
                        'pagecraft_preview_${pg.id}.html',
                      );
                      await File(outPath).writeAsString(html, flush: true);
                      if (Platform.isWindows) {
                        await Process.run('rundll32', ['url.dll,FileProtocolHandler', outPath]);
                      } else if (Platform.isMacOS) {
                        await Process.run('open', [outPath]);
                      } else if (Platform.isLinux) {
                        await Process.run('xdg-open', [outPath]);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  PcButton(
                    text: '关闭',
                    theme: t,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: BoxConstraints(maxWidth: _maxWidth(pg), minHeight: 580),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: parseCssColor(pg.doc.s('bg', '#ffffff'), Colors.white),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 24,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    padding: EdgeInsets.zero,
                    child: () {
                      void handleNav(String targetId) {
                        if (targetId.startsWith('name:')) {
                          final targetName = targetId.substring(5).trim();
                          for (final p in widget.project.pages) {
                            if (p.name.trim() == targetName) {
                              setState(() => _pageId = p.id);
                              return;
                            }
                          }
                        } else if (widget.project.pages.any((p) => p.id == targetId)) {
                          setState(() => _pageId = targetId);
                        }
                      }
                      var maxBottom = 580.0;
                      for (final ch in pg.doc.children) {
                        if (ch.p['hidden'] == true) continue;
                        final b = ch.n('y', 24) + ch.n('freeH', 80) + 40;
                        if (b > maxBottom) maxBottom = b;
                      }
                      return SizedBox(
                        height: maxBottom,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (final ch in pg.doc.children)
                              if (ch.p['hidden'] != true)
                                Positioned(
                                  left: ch.n('x', 24),
                                  top: ch.n('y', 24),
                                  width: ch.n('freeW', 280),
                                  height: ch.n('freeH', 80),
                                  child: ClipRect(
                                    child: CompRenderer(
                                      comp: ch,
                                      theme: t,
                                      previewMode: true,
                                      onNavigatePage: handleNav,
                                    ),
                                  ),
                                ),
                          ],
                        ),
                      );
                    }(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'model.dart';

class Exporter {
  static const fontCss =
      'https://font.sec.miui.com/font/css?family=MiSans:400,500,700:Chinese_Simplify,Latin&display=swap';

  static String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _cssVal(String s) =>
      s.replaceAll(RegExp(r'''[;"'<>\{\}\r\n]'''), '').trim();

  static const Set<String> _winReserved = {
    'CON', 'PRN', 'AUX', 'NUL',
    'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
    'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
  };

  static String safeName(String name, int idx) {
    var cleaned = name
        .replaceAll(RegExp(r'[\x00-\x1F\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'^\.+|\.+$'), '')
        .trim();
    if (cleaned.isEmpty) return 'page${idx + 1}';
    if (_winReserved.contains(cleaned.toUpperCase())) cleaned = '${cleaned}_';
    return cleaned;
  }

  static Map<String, String> fileMap(ProjectModel proj) {
    final map = <String, String>{};
    final used = <String>{};
    for (var i = 0; i < proj.pages.length; i++) {
      final pg = proj.pages[i];
      String fn;
      if (i == 0) {
        fn = 'index.html';
      } else {
        final base = safeName(pg.name, i);
        fn = '$base.html';
        var n = 2;
        while (used.contains(fn.toLowerCase())) {
          fn = '$base-$n.html';
          n++;
        }
      }
      used.add(fn.toLowerCase());
      map[pg.id] = fn;
      map.putIfAbsent('name:${pg.name.trim()}', () => fn);
    }
    return map;
  }

  static String _shadow(String k) {
    switch (k) {
      case 'sm':
        return '0 1px 2px rgba(16,24,40,.10)';
      case 'md':
        return '0 4px 12px rgba(16,24,40,.12)';
      case 'lg':
        return '0 14px 32px rgba(16,24,40,.18)';
      default:
        return 'none';
    }
  }

  static String _f2(double v) {
    if ((v - v.round()).abs() < 0.0001) return v.round().toString();
    return v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static String _textStyle(Comp c) =>
      'width:${_cssVal(c.s('width', '100%'))};color:${_cssVal(c.s('color', '#111827'))};text-align:${_cssVal(c.s('align', 'left'))};'
      'line-height:${_f2(c.n('lineHeight', 1.6))};font-size:${_f2(c.n('fontSize', 16))}px;'
      'font-weight:${c.n('fontWeight', 400).toInt()};margin:0;';

  static String _marginAlign(Comp c) {
    switch (c.s('align', 'left')) {
      case 'center':
        return 'margin-left:auto;margin-right:auto;';
      case 'right':
        return 'margin-left:auto;margin-right:0;';
      default:
        return '';
    }
  }

  static String _boxStyle(Comp c) =>
      'width:${_cssVal(c.s('width', '100%'))};${_marginAlign(c)}padding:${_f2(c.n('padding', 0))}px;'
      'background:${_cssVal(c.s('bg', 'transparent'))};border:1px solid ${_cssVal(c.s('border', 'transparent'))};'
      'border-radius:${_f2(c.n('radius', 0))}px;box-shadow:${_shadow(c.s('shadow', 'none'))};';

  static String compHtml(Comp c, Map<String, String> fmap, Map<String, String> assets) {
    if (c.p['hidden'] == true) return '';
    String resolveSrc(String s) => assets[s] ?? s;

    switch (c.type) {
      case 'heading':
        final tag = c.n('fontSize', 30) >= 28 ? 'h1' : 'h2';
        return '<$tag style="${_textStyle(c)}padding:${_f2(c.n('padding', 0))}px;background:${_cssVal(c.s('bg', 'transparent'))};'
            'border-radius:${_f2(c.n('radius', 0))}px;box-shadow:${_shadow(c.s('shadow', 'none'))};">${esc(c.s('text'))}</$tag>';
      case 'text':
        return '<p style="${_textStyle(c)}padding:${_f2(c.n('padding', 0))}px;background:${_cssVal(c.s('bg', 'transparent'))};'
            'border-radius:${_f2(c.n('radius', 0))}px;box-shadow:${_shadow(c.s('shadow', 'none'))};">${esc(c.s('text'))}</p>';
      case 'image':
        final ih = _cssVal(c.s('height', 'auto'));
        final hCss = (ih.isEmpty || ih == 'auto') ? '' : 'height:$ih;object-fit:cover;';
        return '<img src="${esc(resolveSrc(c.s('src')))}" alt="${esc(c.s('alt', '图片'))}" '
            'style="display:block;width:${_cssVal(c.s('width', '100%'))};$hCss max-width:100%;${_marginAlign(c)}'
            'padding:${_f2(c.n('padding', 0))}px;border-radius:${_f2(c.n('radius', 0))}px;box-shadow:${_shadow(c.s('shadow', 'none'))};">';
      case 'button':
        var href = c.s('href', '#');
        if (c.s('linkMode', 'external') == 'internal' && c.s('linkPage').isNotEmpty) {
          href = fmap[c.s('linkPage')] ?? '#';
        }
        final pad = c.n('padding', 11);
        final rawAlign = c.s('align', 'left');
        final align = (rawAlign == 'center' || rawAlign == 'right') ? rawAlign : 'left';
        final isExtHttp = c.s('linkMode', 'external') == 'external' &&
            (href.startsWith('http://') || href.startsWith('https://'));
        final targetAttr = isExtHttp ? ' target="_blank" rel="noopener noreferrer"' : '';
        final btnTag = '<a href="${esc(href)}"$targetAttr style="display:inline-block;width:${_cssVal(c.s('width', 'auto'))};'
            'text-align:center;text-decoration:none;padding:${_f2(pad)}px ${_f2(pad * 2)}px;'
            'font-size:${_f2(c.n('fontSize', 15))}px;font-weight:${c.n('fontWeight', 600).toInt()};'
            'color:${_cssVal(c.s('color', '#ffffff'))};background:${_cssVal(c.s('bg', '#2563eb'))};'
            'border-radius:${_f2(c.n('radius', 8))}px;box-shadow:${_shadow(c.s('shadow', 'sm'))};cursor:pointer;">${esc(c.s('text', '按钮'))}</a>';
        return align == 'left' ? btnTag : '<div style="text-align:$align;">$btnTag</div>';
      case 'input':
        return '<input type="text" placeholder="${esc(c.s('placeholder'))}" value="${esc(c.s('value'))}" '
            'style="display:block;width:${_cssVal(c.s('width', '100%'))};padding:${_f2(c.n('padding', 10))}px 12px;'
            'font-size:${_f2(c.n('fontSize', 14))}px;color:${_cssVal(c.s('color', '#111827'))};background:${_cssVal(c.s('bg', '#ffffff'))};'
            'border:1px solid ${_cssVal(c.s('border', '#d1d5db'))};border-radius:${_f2(c.n('radius', 8))}px;outline:none;">';
      case 'textarea':
        return '<textarea placeholder="${esc(c.s('placeholder'))}" '
            'style="display:block;width:${_cssVal(c.s('width', '100%'))};height:${_f2(c.n('height', 90))}px;'
            'padding:${_f2(c.n('padding', 10))}px 12px;font-size:${_f2(c.n('fontSize', 14))}px;'
            'color:${_cssVal(c.s('color', '#111827'))};background:${_cssVal(c.s('bg', '#ffffff'))};'
            'border:1px solid ${_cssVal(c.s('border', '#d1d5db'))};border-radius:${_f2(c.n('radius', 8))}px;outline:none;resize:vertical;">${esc(c.s('value'))}</textarea>';
      case 'select':
        final sel = c.s('value');
        final opts = c.listStr('options').map((o) => '<option value="${esc(o)}"${o == sel ? ' selected' : ''}>${esc(o)}</option>').join();
        return '<select style="display:block;width:${_cssVal(c.s('width', '100%'))};padding:${_f2(c.n('padding', 10))}px 12px;'
            'font-size:${_f2(c.n('fontSize', 14))}px;color:${_cssVal(c.s('color', '#111827'))};background:${_cssVal(c.s('bg', '#ffffff'))};'
            'border:1px solid ${_cssVal(c.s('border', '#d1d5db'))};border-radius:${_f2(c.n('radius', 8))}px;outline:none;">$opts</select>';
      case 'columns':
        final kids = c.children.map((ch) => compHtml(ch, fmap, assets)).join();
        final dir = c.s('direction', 'row') == 'column' ? 'column' : 'row';
        return '<div class="pc-cols" style="display:flex;flex-direction:$dir;gap:${_f2(c.n('gap', 16))}px;'
            'width:${_cssVal(c.s('width', '100%'))};padding:${_f2(c.n('padding', 0))}px;background:${_cssVal(c.s('bg', 'transparent'))};'
            'border-radius:${_f2(c.n('radius', 0))}px;box-shadow:${_shadow(c.s('shadow', 'none'))};align-items:stretch;">$kids</div>';
      case 'column':
        final kids = c.children.map((ch) => compHtml(ch, fmap, assets)).join();
        return '<div style="flex:1 1 0;min-width:0;padding:${_f2(c.n('padding', 0))}px;'
            'background:${_cssVal(c.s('bg', 'transparent'))};border-radius:${_f2(c.n('radius', 0))}px;'
            'box-shadow:${_shadow(c.s('shadow', 'none'))};">$kids</div>';
      case 'divider':
        return '<hr style="width:${_cssVal(c.s('width', '100%'))};border:none;border-top:${_f2(c.n('thickness', 1))}px solid ${_cssVal(c.s('color', '#e5e7eb'))};'
            'margin:${_f2(c.n('padding', 10))}px 0;">';
      case 'spacer':
        return '<div style="width:${_cssVal(c.s('width', '100%'))};height:${_f2(c.n('height', 32))}px;"></div>';
      case 'list':
        final pad = c.n('padding', 12);
        final items = c.listStr('items').map((it) => '<li>${esc(it)}</li>').join();
        return '<ul class="pc-list" style="width:${_cssVal(c.s('width', '100%'))};padding:${_f2(pad)}px ${_f2(pad + 12)}px ${_f2(pad)}px ${_f2(pad + 20)}px;'
            'color:${_cssVal(c.s('color', '#374151'))};font-size:${_f2(c.n('fontSize', 15))}px;'
            'line-height:${_f2(c.n('lineHeight', 1.6))};background:${_cssVal(c.s('bg', 'transparent'))};'
            'border-radius:${_f2(c.n('radius', 0))}px;margin:0;">$items</ul>';
      case 'table':
        final pad = _f2(c.n('padding', 10));
        final bd = _cssVal(c.s('border', '#e5e7eb'));
        final headers = c.listStr('header');
        final rows = c.tableRows('rows');
        final colCount = headers.isNotEmpty ? headers.length : (rows.isNotEmpty ? rows.first.length : 1);
        final thead = headers.isEmpty
            ? ''
            : '<thead><tr>${[
                for (var i = 0; i < colCount; i++)
                  '<th style="padding:${pad}px 12px;background:#f3f4f6;text-align:left;border-bottom:1px solid $bd;font-weight:600;">${esc(i < headers.length ? headers[i] : '')}</th>'
              ].join()}</tr></thead>';
        final trs = rows.map((r) {
          final tds = [
            for (var i = 0; i < colCount; i++)
              '<td style="padding:${pad}px 12px;border-bottom:1px solid $bd;">${esc(i < r.length ? r[i] : '')}</td>'
          ].join();
          return '<tr>$tds</tr>';
        }).join();
        return '<table style="width:${_cssVal(c.s('width', '100%'))};border-collapse:collapse;font-size:${_f2(c.n('fontSize', 14))}px;'
            'color:${_cssVal(c.s('color', '#111827'))};background:${_cssVal(c.s('bg', '#ffffff'))};border-radius:${_f2(c.n('radius', 0))}px;overflow:hidden;">$thead<tbody>$trs</tbody></table>';
      case 'video':
        final src = resolveSrc(c.s('src'));
        if (src.isEmpty) {
          return '<div style="display:flex;align-items:center;justify-content:center;width:${_cssVal(c.s('width', '100%'))};'
              'height:${_f2(c.n('height', 320))}px;background:#111827;color:#8b93a7;border-radius:${_f2(c.n('radius', 8))}px;font-size:14px;">视频占位</div>';
        }
        return '<video src="${esc(src)}" controls style="display:block;width:${_cssVal(c.s('width', '100%'))};'
            'height:${_f2(c.n('height', 320))}px;object-fit:cover;border-radius:${_f2(c.n('radius', 8))}px;background:#000;"></video>';
      case 'navbar':
        final fs = c.n('fontSize', 15);
        final links = c.listStr('links').map((l) {
          final target = fmap['name:${l.trim()}'];
          if (target != null) {
            return '<a href="${esc(target)}" style="color:inherit;text-decoration:none;">${esc(l)}</a>';
          }
          return '<span>${esc(l)}</span>';
        }).join();
        return '<nav style="display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:16px;'
            'width:${_cssVal(c.s('width', '100%'))};padding:${_f2(c.n('padding', 16))}px 20px;'
            'background:${_cssVal(c.s('bg', '#111827'))};color:${_cssVal(c.s('color', '#ffffff'))};font-size:${_f2(fs)}px;">'
            '<div style="font-weight:700;font-size:${_f2(fs + 2)}px;">${esc(c.s('logo'))}</div>'
            '<div style="display:flex;flex-wrap:wrap;gap:18px;">$links</div></nav>';
      default:
        final kids = c.children.map((ch) => compHtml(ch, fmap, assets)).join();
        return '<div style="${_boxStyle(c)}">$kids</div>';
    }
  }

  static String pageHtml(PageModel page, Map<String, String> fmap, Map<String, String> assets) {
    var maxBottom = 640.0;
    final buf = StringBuffer();
    for (final ch in page.doc.children) {
      if (ch.p['hidden'] == true) continue;
      final x = ch.n('x', 24);
      final y = ch.n('y', 24);
      final w = ch.n('freeW', 280);
      final h = ch.n('freeH', 80);
      if (y + h + 40 > maxBottom) maxBottom = y + h + 40;
      buf.writeln(
        '<div style="position:absolute;left:${_f2(x)}px;top:${_f2(y)}px;width:${_f2(w)}px;height:${_f2(h)}px;overflow:hidden;">${compHtml(ch, fmap, assets)}</div>',
      );
    }
    final body = '<div class="pc-free-stage" style="position:relative;width:100%;min-height:${_f2(maxBottom)}px;">\n$buf</div>';
    final maxW = _cssVal(page.doc.s('maxWidth', '1080px'));
    final wrapCss = (maxW.isEmpty || maxW == '100%') ? '' : 'max-width:$maxW;margin:0 auto;';
    final desc = page.doc.s('description', '').trim();
    final descMeta = desc.isEmpty ? '' : '<meta name="description" content="${esc(desc)}">\n';
    return '<!DOCTYPE html>\n<html lang="zh-CN">\n<head>\n<meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        '$descMeta'
        '<link rel="stylesheet" href="$fontCss">\n'
        '<title>${esc(page.name)}</title>\n<style>\n'
        '*{box-sizing:border-box;margin:0;padding:0}html{scroll-behavior:smooth}\n'
        'body{font-family:"MiSans",-apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif;'
        'color:#111827;background:${_cssVal(page.doc.s('bg', '#ffffff'))};font-size:16px;line-height:1.7}\n'
        '.pc-wrap{$wrapCss}\n'
        '.pc-list li+li{margin-top:4px}.pc-free-stage{overflow-x:auto}\n'
        'img{max-width:100%}\n'
        '@media (max-width:640px){body{padding:12px}.pc-cols{flex-direction:column !important}}\n'
        '${page.doc.s('customCss', '').trim().isEmpty ? '' : '${page.doc.s('customCss', '').trim().replaceAll(RegExp(r'</style', caseSensitive: false), '&lt;/style')}\n'}'
        '</style>\n</head>\n<body>\n<div class="pc-wrap">\n$body\n</div>\n</body>\n</html>';
  }

  static void _collectAssets(Comp c, Map<String, String> assets, Map<String, String> localFiles, Set<String> used) {
    if (c.p['hidden'] == true) return;
    if (c.type == 'image' || c.type == 'video') {
      final src = c.s('src');
      if (src.isNotEmpty &&
          !src.startsWith('http://') &&
          !src.startsWith('https://') &&
          !src.startsWith('data:') &&
          !assets.containsKey(src) &&
          File(src).existsSync()) {
        final base = p.basename(src);
        var rel = 'assets/$base';
        var n = 2;
        while (used.contains(rel.toLowerCase())) {
          rel = 'assets/${p.basenameWithoutExtension(base)}-$n${p.extension(base)}';
          n++;
        }
        used.add(rel.toLowerCase());
        assets[src] = rel;
        localFiles[rel] = src;
      }
    }
    for (final ch in c.children) {
      _collectAssets(ch, assets, localFiles, used);
    }
  }

  static String _mimeFor(String path) {
    switch (p.extension(path).toLowerCase()) {
      case '.png':
        return 'image/png';
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.gif':
        return 'image/gif';
      case '.webp':
        return 'image/webp';
      case '.svg':
        return 'image/svg+xml';
      case '.mp4':
        return 'video/mp4';
      case '.webm':
        return 'video/webm';
      case '.ogg':
        return 'video/ogg';
      default:
        return 'application/octet-stream';
    }
  }

  static Future<Map<String, String>> inlineImageAssets(Comp c) async {
    final map = <String, String>{};
    const maxInlineVideoBytes = 10 * 1024 * 1024;
    Future<void> walk(Comp node) async {
      if (node.p['hidden'] == true) return;
      if (node.type == 'image' || node.type == 'video') {
        final src = node.s('src');
        if (src.isNotEmpty &&
            !src.startsWith('http://') &&
            !src.startsWith('https://') &&
            !src.startsWith('data:') &&
            !map.containsKey(src)) {
          final f = File(src);
          if (await f.exists()) {
            final len = await f.length();
            if (node.type == 'image' || len <= maxInlineVideoBytes) {
              final bytes = await f.readAsBytes();
              map[src] = 'data:${_mimeFor(src)};base64,${base64Encode(bytes)}';
            }
          }
        }
      }
      for (final ch in node.children) {
        await walk(ch);
      }
    }

    await walk(c);
    return map;
  }

  static bool hasCrossPageLinks(PageModel pg, ProjectModel proj) {
    final otherNames = proj.pages.where((p) => p.id != pg.id).map((p) => p.name.trim()).toSet();
    bool walk(Comp c) {
      if (c.p['hidden'] == true) return false;
      if (c.type == 'button' &&
          c.s('linkMode', 'external') == 'internal' &&
          c.s('linkPage').isNotEmpty &&
          c.s('linkPage') != pg.id) {
        return true;
      }
      if (c.type == 'navbar') {
        for (final l in c.listStr('links')) {
          if (otherNames.contains(l.trim())) return true;
        }
      }
      return c.children.any(walk);
    }

    return walk(pg.doc);
  }

  static bool hasUninlinedLocalVideo(Comp c, Map<String, String> inlined) {
    if (c.p['hidden'] == true) return false;
    if (c.type == 'video') {
      final src = c.s('src');
      if (src.isNotEmpty &&
          !src.startsWith('http://') &&
          !src.startsWith('https://') &&
          !src.startsWith('data:') &&
          !inlined.containsKey(src)) {
        return true;
      }
    }
    return c.children.any((ch) => hasUninlinedLocalVideo(ch, inlined));
  }

  static Future<void> writeZip(ProjectModel proj, String outPath) async {
    final fmap = fileMap(proj);
    final assets = <String, String>{};
    final localFiles = <String, String>{};
    final used = <String>{};
    for (final pg in proj.pages) {
      _collectAssets(pg.doc, assets, localFiles, used);
    }

    final archive = Archive();
    for (final pg in proj.pages) {
      final fn = fmap[pg.id] ?? 'page.html';
      final bytes = utf8.encode(pageHtml(pg, fmap, assets));
      archive.addFile(ArchiveFile(fn, bytes.length, bytes));
    }
    for (final entry in localFiles.entries) {
      final bytes = await File(entry.value).readAsBytes();
      archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
    }

    final encoded = ZipEncoder().encode(archive);
    if (encoded != null) {
      await File(outPath).writeAsBytes(encoded, flush: true);
    }
  }

  static Future<void> writeFolder(ProjectModel proj, String dirPath) async {
    final fmap = fileMap(proj);
    final assets = <String, String>{};
    final localFiles = <String, String>{};
    final used = <String>{};
    for (final pg in proj.pages) {
      _collectAssets(pg.doc, assets, localFiles, used);
    }

    final rootDir = Directory(dirPath);
    await rootDir.create(recursive: true);

    for (final pg in proj.pages) {
      final fn = fmap[pg.id] ?? 'page.html';
      final out = File(p.join(dirPath, fn));
      await out.writeAsString(pageHtml(pg, fmap, assets), flush: true);
    }
    for (final entry in localFiles.entries) {
      final dest = File(p.join(dirPath, entry.key));
      await dest.parent.create(recursive: true);
      await File(entry.value).copy(dest.path);
    }
  }
}

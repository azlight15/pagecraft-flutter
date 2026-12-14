import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pagecraft/app.dart';
import 'package:pagecraft/catalog.dart';
import 'package:pagecraft/export.dart';
import 'package:pagecraft/model.dart';
import 'package:pagecraft/theme.dart';

void main() {
  test('ProjectModel JSON v3 roundtrip and default backfill', () {
    const raw = '''
    {
      "version": 3,
      "name": "测试站点",
      "currentPageId": "p1",
      "pages": [
        {
          "id": "p1",
          "name": "About",
          "doc": {
            "id": "root",
            "type": "page",
            "children": [
              {"id": "h1", "type": "heading", "props": {"text": "Hello"}}
            ]
          }
        },
        {
          "id": "p2",
          "name": "about",
          "doc": {"id": "root", "type": "page", "children": []}
        }
      ]
    }
    ''';
    final proj = ProjectModel.fromJsonString(raw);
    for (final pg in proj.pages) {
      Catalog.fillDefaults(pg.doc);
    }
    expect(proj.name, '测试站点');
    expect(proj.pages.length, 2);
    expect(proj.pages.first.doc.children.first.n('fontSize', 0), 30.0);

    final fmap = Exporter.fileMap(proj);
    expect(fmap['p1'], 'index.html');
    expect(fmap['p2'], 'about.html');
  });

  test('Exporter case-insensitive Windows filename deduplication', () {
    final proj = ProjectModel(
      name: 'WinTest',
      currentPageId: 'p1',
      pages: [
        PageModel(id: 'p1', name: '首页'),
        PageModel(id: 'p2', name: 'About'),
        PageModel(id: 'p3', name: 'about'),
      ],
    );
    final fmap = Exporter.fileMap(proj);
    expect(fmap['p1'], 'index.html');
    expect(fmap['p2'], 'About.html');
    expect(fmap['p3'], 'about-2.html');
  });

  test('Exporter generates SEO meta and responsive columns', () {
    final pg = PageModel(
      id: 'p1',
      name: '首页',
      doc: Comp(
        id: 'root',
        type: 'page',
        props: {'bg': '#fafafa', 'maxWidth': '960px', 'description': 'PageCraft 演示页面'},
        children: [Catalog.create('columns')],
      ),
    );
    final html = Exporter.pageHtml(pg, {'p1': 'index.html'}, const {});
    expect(html.contains('<meta name="description" content="PageCraft 演示页面">'), isTrue);
    expect(html.contains('class="pc-cols"'), isTrue);
    expect(html.contains('max-width:960px'), isTrue);
  });

  test('Exporter skips hidden components', () {
    final visible = Catalog.create('heading', {'text': '可见标题'});
    final hidden = Catalog.create('text', {'text': '隐藏段落', 'hidden': true});
    final pg = PageModel(
      id: 'p1',
      name: '首页',
      doc: Comp(id: 'root', type: 'page', children: [visible, hidden]),
    );
    final html = Exporter.pageHtml(pg, {'p1': 'index.html'}, const {});
    expect(html.contains('可见标题'), isTrue);
    expect(html.contains('隐藏段落'), isFalse);
  });

  test('Exporter sanitizes CSS style values against attribute injection', () {
    final btn = Catalog.create('button', {'text': 'X', 'width': '100%"onmouseover="alert(1)'});
    final list = Catalog.create('list', {'bg': 'red"onmouseover="alert(2)'});
    final hd = Catalog.create('heading', {'text': 'H', 'bg': 'blue"onmouseover="alert(3)'});
    final pg = PageModel(
      id: 'p1',
      name: '安全测试',
      doc: Comp(id: 'root', type: 'page', children: [btn, list, hd]),
    );
    final html = Exporter.pageHtml(pg, {'p1': 'index.html'}, const {});
    expect(html.contains('onmouseover='), isFalse);
  });

  test('parseCssColor supports hex, rgb/rgba, and named colors', () {
    const fallback = Color(0xFF123456);
    expect(parseCssColor('#abc', fallback), const Color(0xFFAABBCC));
    expect(parseCssColor('rgba(255, 0, 128, 0.5)', fallback).toARGB32(), const Color.fromARGB(128, 255, 0, 128).toARGB32());
    expect(parseCssColor('rgb(10, 20, 30)', fallback), const Color(0xFF0A141E));
    expect(parseCssColor('blue', fallback), const Color(0xFF0000FF));
    expect(parseCssColor('transparent', fallback), const Color(0x00000000));
  });

  test('Exporter outputs absolute positioning for freeform pages', () {
    final btn = Catalog.create('button', {'text': '自由按钮', 'x': 120.0, 'y': 80.0, 'freeW': 160.0, 'freeH': 48.0});
    final pg = PageModel(
      id: 'p1',
      name: '自由页',
      doc: Comp(id: 'root', type: 'page', children: [btn]),
    );
    final html = Exporter.pageHtml(pg, {'p1': 'index.html'}, const {});
    expect(html.contains('class="pc-free-stage"'), isTrue);
    expect(html.contains('position:absolute;left:120px;top:80px;width:160px;height:48px;'), isTrue);
  });

  testWidgets('PageCraftApp smoke test and basic interactions', (WidgetTester tester) async {
    await tester.pumpWidget(const PageCraftApp());
    await tester.pumpAndSettle();
    expect(find.text('PageCraft'), findsOneWidget);
    expect(find.text('组件'), findsOneWidget);
    expect(find.text('页面'), findsOneWidget);
    expect(find.text('图层'), findsOneWidget);
  });
}

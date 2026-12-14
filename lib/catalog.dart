import 'package:material_ui/material_ui.dart';
import 'model.dart';

enum PropKind {
  text,
  textarea,
  number,
  range,
  select,
  color,
  lines,
  pipe,
  cells,
  link,
}

class PropDef {
  final String key;
  final String label;
  final PropKind kind;
  final List<String> options;
  final int min;
  final int max;

  const PropDef(
    this.key,
    this.label,
    this.kind, {
    this.options = const [],
    this.min = 0,
    this.max = 100,
  });
}

class TypeDef {
  final String key;
  final String label;
  final IconData icon;
  final bool container;
  final List<PropDef> content;
  final List<String> common;

  const TypeDef({
    required this.key,
    required this.label,
    required this.icon,
    required this.container,
    required this.content,
    required this.common,
  });
}

class Catalog {
  static const Map<String, PropDef> common = {
    'width': PropDef('width', '宽度', PropKind.text),
    'align': PropDef('align', '对齐', PropKind.select, options: ['left', 'center', 'right']),
    'fontSize': PropDef('fontSize', '字号', PropKind.number, min: 8, max: 96),
    'fontWeight': PropDef('fontWeight', '字重', PropKind.select, options: ['300', '400', '600', '700']),
    'lineHeight': PropDef('lineHeight', '行高', PropKind.select, options: ['1.2', '1.4', '1.6', '1.8', '2.0']),
    'color': PropDef('color', '文字色', PropKind.color),
    'bg': PropDef('bg', '背景色', PropKind.color),
    'border': PropDef('border', '边框色', PropKind.color),
    'padding': PropDef('padding', '内边距', PropKind.range, min: 0, max: 60),
    'radius': PropDef('radius', '圆角', PropKind.range, min: 0, max: 40),
    'shadow': PropDef('shadow', '阴影', PropKind.select, options: ['none', 'sm', 'md', 'lg']),
    'gap': PropDef('gap', '间距', PropKind.range, min: 0, max: 48),
    'direction': PropDef('direction', '排列', PropKind.select, options: ['row', 'column']),
  };

  static const List<TypeDef> types = [
    TypeDef(
      key: 'heading',
      label: '标题',
      icon: Icons.title_rounded,
      container: false,
      content: [PropDef('text', '文字', PropKind.textarea)],
      common: ['width', 'align', 'fontSize', 'fontWeight', 'lineHeight', 'color', 'bg', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'text',
      label: '段落',
      icon: Icons.notes_rounded,
      container: false,
      content: [PropDef('text', '文字', PropKind.textarea)],
      common: ['width', 'align', 'fontSize', 'fontWeight', 'lineHeight', 'color', 'bg', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'image',
      label: '图片',
      icon: Icons.image_outlined,
      container: false,
      content: [
        PropDef('src', '图片地址', PropKind.text),
        PropDef('alt', '替代文字', PropKind.text),
        PropDef('height', '高度(auto或px)', PropKind.text),
      ],
      common: ['width', 'align', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'button',
      label: '按钮',
      icon: Icons.smart_button_rounded,
      container: false,
      content: [PropDef('text', '文案', PropKind.text), PropDef('link', '跳转', PropKind.link)],
      common: ['width', 'align', 'fontSize', 'fontWeight', 'color', 'bg', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'input',
      label: '输入框',
      icon: Icons.input_rounded,
      container: false,
      content: [PropDef('placeholder', '占位提示', PropKind.text), PropDef('value', '默认值', PropKind.text)],
      common: ['width', 'fontSize', 'color', 'bg', 'border', 'padding', 'radius'],
    ),
    TypeDef(
      key: 'textarea',
      label: '文本域',
      icon: Icons.subject_rounded,
      container: false,
      content: [
        PropDef('placeholder', '占位提示', PropKind.text),
        PropDef('value', '默认值', PropKind.text),
        PropDef('height', '高度', PropKind.number, min: 40, max: 400),
      ],
      common: ['width', 'fontSize', 'color', 'bg', 'border', 'padding', 'radius'],
    ),
    TypeDef(
      key: 'select',
      label: '下拉框',
      icon: Icons.arrow_drop_down_circle_outlined,
      container: false,
      content: [PropDef('options', '选项(每行一个)', PropKind.lines), PropDef('value', '默认选中', PropKind.text)],
      common: ['width', 'fontSize', 'color', 'bg', 'border', 'padding', 'radius'],
    ),
    TypeDef(
      key: 'columns',
      label: '分栏',
      icon: Icons.view_column_outlined,
      container: true,
      content: [],
      common: ['width', 'gap', 'direction', 'bg', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'column',
      label: '列',
      icon: Icons.view_sidebar_outlined,
      container: true,
      content: [],
      common: ['bg', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'card',
      label: '卡片',
      icon: Icons.crop_landscape_rounded,
      container: true,
      content: [],
      common: ['width', 'align', 'bg', 'border', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'group',
      label: '分组',
      icon: Icons.check_box_outline_blank_rounded,
      container: true,
      content: [],
      common: ['width', 'bg', 'border', 'padding', 'radius', 'shadow'],
    ),
    TypeDef(
      key: 'divider',
      label: '分割线',
      icon: Icons.horizontal_rule_rounded,
      container: false,
      content: [PropDef('thickness', '粗细', PropKind.number, min: 1, max: 12)],
      common: ['width', 'color', 'padding'],
    ),
    TypeDef(
      key: 'spacer',
      label: '间距',
      icon: Icons.height_rounded,
      container: false,
      content: [PropDef('height', '高度', PropKind.number, min: 4, max: 300)],
      common: ['width'],
    ),
    TypeDef(
      key: 'list',
      label: '列表',
      icon: Icons.format_list_bulleted_rounded,
      container: false,
      content: [PropDef('items', '列表项(每行一个)', PropKind.lines)],
      common: ['width', 'fontSize', 'lineHeight', 'color', 'bg', 'padding', 'radius'],
    ),
    TypeDef(
      key: 'table',
      label: '表格',
      icon: Icons.table_chart_outlined,
      container: false,
      content: [
        PropDef('header', '表头(用 | 分隔)', PropKind.pipe),
        PropDef('rows', '数据行(用 | 分隔)', PropKind.cells),
      ],
      common: ['width', 'fontSize', 'color', 'bg', 'border', 'padding', 'radius'],
    ),
    TypeDef(
      key: 'video',
      label: '视频',
      icon: Icons.play_circle_outline_rounded,
      container: false,
      content: [
        PropDef('src', '视频地址', PropKind.text),
        PropDef('height', '高度', PropKind.number, min: 120, max: 800),
      ],
      common: ['width', 'radius'],
    ),
    TypeDef(
      key: 'navbar',
      label: '导航栏',
      icon: Icons.menu_rounded,
      container: false,
      content: [
        PropDef('logo', 'Logo 文字', PropKind.text),
        PropDef('links', '导航项(每行一个)', PropKind.lines),
      ],
      common: ['width', 'fontSize', 'color', 'bg', 'padding'],
    ),
  ];

  static TypeDef? byKey(String key) {
    for (final t in types) {
      if (t.key == key) return t;
    }
    return null;
  }

  static String labelOf(String key) => byKey(key)?.label ?? key;
  static IconData iconOf(String key) => byKey(key)?.icon ?? Icons.widgets_outlined;
  static bool isContainer(String key) => byKey(key)?.container ?? false;

  static Comp create(String type, [Map<String, dynamic>? overrides]) {
    final props = <String, dynamic>{};
    switch (type) {
      case 'heading':
        props.addAll({'text': '双击编辑标题', 'fontSize': 30.0, 'fontWeight': '700', 'lineHeight': '1.4', 'padding': 12.0, 'width': '100%', 'color': '#111827'});
        break;
      case 'text':
        props.addAll({'text': '双击编辑段落文字。', 'color': '#4b5563', 'fontSize': 16.0, 'fontWeight': '400', 'lineHeight': '1.6', 'padding': 8.0, 'width': '100%'});
        break;
      case 'image':
        props.addAll({'src': '', 'alt': '图片', 'width': '100%', 'height': 'auto', 'radius': 8.0, 'padding': 0.0});
        break;
      case 'button':
        props.addAll({
          'text': '按钮', 'href': '#', 'linkMode': 'external', 'linkPage': '',
          'bg': '#2563eb', 'color': '#ffffff', 'fontSize': 15.0, 'fontWeight': '600',
          'width': 'auto', 'padding': 11.0, 'radius': 8.0, 'shadow': 'sm',
        });
        break;
      case 'input':
        props.addAll({
          'placeholder': '请输入内容', 'value': '', 'width': '100%', 'fontSize': 14.0,
          'padding': 10.0, 'radius': 8.0, 'bg': '#ffffff', 'color': '#111827', 'border': '#d1d5db',
        });
        break;
      case 'textarea':
        props.addAll({
          'placeholder': '请输入内容', 'value': '', 'width': '100%', 'fontSize': 14.0,
          'padding': 10.0, 'radius': 8.0, 'bg': '#ffffff', 'color': '#111827', 'border': '#d1d5db', 'height': 90.0,
        });
        break;
      case 'select':
        props.addAll({
          'options': ['选项一', '选项二', '选项三'], 'value': '', 'width': '100%',
          'fontSize': 14.0, 'padding': 10.0, 'radius': 8.0, 'bg': '#ffffff', 'color': '#111827', 'border': '#d1d5db',
        });
        break;
      case 'columns':
        props.addAll({'bg': 'transparent', 'padding': 0.0, 'gap': 16.0, 'direction': 'row', 'width': '100%'});
        break;
      case 'column':
        props.addAll({'bg': 'transparent', 'padding': 0.0, 'width': 'auto', 'radius': 0.0});
        break;
      case 'card':
        props.addAll({'bg': '#ffffff', 'padding': 20.0, 'radius': 12.0, 'shadow': 'md', 'border': '#e5e7eb', 'width': '100%'});
        break;
      case 'group':
        props.addAll({'bg': 'transparent', 'padding': 16.0, 'radius': 0.0, 'border': 'transparent', 'width': '100%'});
        break;
      case 'divider':
        props.addAll({'width': '100%', 'thickness': 1.0, 'color': '#e5e7eb', 'padding': 10.0});
        break;
      case 'spacer':
        props.addAll({'width': '100%', 'height': 32.0, 'padding': 0.0});
        break;
      case 'list':
        props.addAll({'items': ['项目一', '项目二', '项目三'], 'color': '#374151', 'fontSize': 15.0, 'lineHeight': '1.6', 'padding': 12.0, 'width': '100%'});
        break;
      case 'table':
        props.addAll({
          'header': ['姓名', '角色', '状态'],
          'rows': [['张三', '工程师', '在职'], ['李四', '设计师', '在职']],
          'width': '100%', 'fontSize': 14.0, 'padding': 10.0, 'bg': '#ffffff', 'border': '#e5e7eb',
        });
        break;
      case 'video':
        props.addAll({'src': '', 'width': '100%', 'height': 320.0, 'radius': 8.0, 'padding': 0.0});
        break;
      case 'navbar':
        props.addAll({
          'logo': '我的站点', 'links': ['首页', '产品', '定价', '联系'],
          'bg': '#111827', 'color': '#ffffff', 'fontSize': 15.0, 'padding': 16.0, 'width': '100%',
        });
        break;
    }
    if (overrides != null) props.addAll(overrides);
    final kids = <Comp>[];
    if (type == 'columns') {
      kids.add(create('column'));
      kids.add(create('column'));
    }
    return Comp(type: type, props: props, children: kids);
  }

  static const Set<String> _contentKeys = {
    'text', 'src', 'alt', 'href', 'linkMode', 'linkPage',
    'placeholder', 'value', 'options', 'items', 'header', 'rows', 'logo', 'links',
  };

  static Map<String, dynamic> extractStyle(Comp c) {
    final out = <String, dynamic>{};
    for (final e in c.p.entries) {
      if (!_contentKeys.contains(e.key)) {
        out[e.key] = e.value;
      }
    }
    return out;
  }

  static void applyStyle(Comp target, Map<String, dynamic> style) {
    final td = byKey(target.type);
    if (td == null) return;
    final allowed = <String>{...td.common, ...td.content.map((p) => p.key)};
    for (final e in style.entries) {
      if (!_contentKeys.contains(e.key) && allowed.contains(e.key)) {
        target.p[e.key] = e.value;
      }
    }
  }

  static void resetStyle(Comp c) {
    if (c.type == 'page') return;
    final def = create(c.type);
    const keepKeys = {
      'text', 'src', 'alt', 'href', 'linkMode', 'linkPage',
      'placeholder', 'value', 'options', 'items', 'header', 'rows', 'logo', 'links',
      'hidden', 'locked', 'x', 'y', 'freeW', 'freeH',
    };
    final preserved = <String, dynamic>{};
    for (final k in keepKeys) {
      if (c.p.containsKey(k)) preserved[k] = c.p[k];
    }
    c.p
      ..clear()
      ..addAll(def.p)
      ..addAll(preserved);
  }

  static (double w, double h) defaultFreeSize(Comp c) {
    switch (c.type) {
      case 'navbar':
        return (960.0, 64.0);
      case 'heading':
        return (420.0, 68.0);
      case 'text':
        return (420.0, 84.0);
      case 'button':
        return (140.0, 46.0);
      case 'image':
        return (320.0, 200.0);
      case 'video':
        return (420.0, 240.0);
      case 'card':
      case 'group':
      case 'columns':
        return (440.0, 220.0);
      case 'table':
        return (480.0, 180.0);
      case 'list':
        return (320.0, 140.0);
      case 'divider':
        return (400.0, 24.0);
      case 'spacer':
        return (200.0, 40.0);
      case 'textarea':
        return (320.0, 110.0);
      default:
        return (280.0, 52.0);
    }
  }

  static void initFreeDefaults(Comp doc) {
    var cursorY = 24.0;
    for (final ch in doc.children) {
      final defSize = defaultFreeSize(ch);
      ch.p['freeW'] ??= defSize.$1;
      ch.p['freeH'] ??= defSize.$2;
      ch.p['x'] ??= 24.0;
      if (!ch.p.containsKey('y')) {
        ch.p['y'] = cursorY;
        cursorY += ch.n('freeH', defSize.$2) + 20.0;
      } else {
        final bottom = ch.n('y', 24.0) + ch.n('freeH', defSize.$2) + 20.0;
        if (bottom > cursorY) cursorY = bottom;
      }
    }
  }

  static void fillDefaults(Comp c) {
    if (c.type != 'page') {
      final def = create(c.type);
      for (final entry in def.p.entries) {
        if (!c.p.containsKey(entry.key)) {
          c.p[entry.key] = entry.value;
        }
      }
    }
    for (final ch in c.children) {
      fillDefaults(ch);
    }
    if (c.type == 'page') {
      initFreeDefaults(c);
    }
  }

  static ProjectModel demoProject() {
    final cols = create('columns', {'gap': 20.0, 'padding': 12.0, 'x': 24.0, 'y': 296.0, 'freeW': 840.0, 'freeH': 260.0});
    cols.children = [
      create('column')
        ..children.add(create('card', {'bg': '#ffffff'})
          ..children.addAll([
            create('heading', {'text': '01 · 拖拽组件', 'fontSize': 20.0, 'padding': 4.0}),
            create('text', {'text': '从左侧组件库拖入画布，任意位置摆放；容器组件还能互相嵌套。', 'color': '#6b7280'}),
            create('button', {'text': '开始使用', 'width': 'auto'}),
          ])),
      create('column')
        ..children.add(create('card', {'bg': '#ffffff'})
          ..children.addAll([
            create('heading', {'text': '02 · 调整样式', 'fontSize': 20.0, 'padding': 4.0}),
            create('text', {'text': '选中组件后，在右侧面板调整颜色、字号、间距、圆角与阴影。', 'color': '#6b7280'}),
            create('button', {'text': '查看文档', 'width': 'auto', 'bg': '#111827'}),
          ])),
      create('column')
        ..children.add(create('card', {'bg': '#111827'})
          ..children.addAll([
            create('heading', {'text': '03 · 多页与跳转', 'fontSize': 20.0, 'padding': 4.0, 'color': '#ffffff'}),
            create('text', {'text': '项目可包含多个页面，按钮可指向项目内页面，一键导出整个项目。', 'color': '#c7ccd8'}),
            create('button', {'text': '了解我们', 'width': 'auto', 'bg': '#4f8cff', 'linkMode': 'internal', 'linkPage': 'pg_about'}),
          ])),
    ];

    final home = PageModel(
      id: 'pg_home',
      name: '首页',
      doc: Comp(id: 'root', type: 'page', children: [
        create('navbar', {'logo': 'Nova 科技', 'links': ['首页', '产品', '方案', '定价', '联系'], 'x': 24.0, 'y': 20.0, 'freeW': 840.0, 'freeH': 64.0}),
        create('heading', {'text': '三步搭建属于你的落地页', 'fontSize': 36.0, 'fontWeight': '700', 'align': 'center', 'padding': 16.0, 'color': '#0f172a', 'x': 100.0, 'y': 108.0, 'freeW': 680.0, 'freeH': 96.0}),
        create('text', {'text': '无需写一行代码，拖拽即所得。选中任意组件，在右侧实时调整样式，所见即所得。', 'align': 'center', 'color': '#6b7280', 'fontSize': 17.0, 'padding': 6.0, 'x': 120.0, 'y': 212.0, 'freeW': 640.0, 'freeH': 64.0}),
        cols,
        create('divider', {'padding': 8.0, 'x': 24.0, 'y': 576.0, 'freeW': 840.0, 'freeH': 24.0}),
        create('text', {'text': '© 2026 PageCraft · Flutter 桌面版', 'align': 'center', 'color': '#9ca3af', 'fontSize': 13.0, 'padding': 6.0, 'x': 180.0, 'y': 612.0, 'freeW': 520.0, 'freeH': 40.0}),
      ]),
    );

    final about = PageModel(
      id: 'pg_about',
      name: '关于我们',
      doc: Comp(id: 'root', type: 'page', children: [
        create('heading', {'text': '关于我们', 'fontSize': 34.0, 'fontWeight': '700', 'padding': 16.0, 'color': '#0f172a', 'x': 40.0, 'y': 32.0, 'freeW': 640.0, 'freeH': 88.0}),
        create('text', {'text': '这是项目的第二个页面。左侧「页面」标签页可以新建、切换、重命名、删除页面；选中组件后，在右侧「跳转」属性里可以让它指向项目内的其它页面。', 'color': '#4b5563', 'padding': 8.0, 'x': 40.0, 'y': 132.0, 'freeW': 720.0, 'freeH': 96.0}),
        create('button', {'text': '返回首页', 'width': 'auto', 'linkMode': 'internal', 'linkPage': 'pg_home', 'x': 40.0, 'y': 248.0, 'freeW': 140.0, 'freeH': 46.0}),
      ]),
    );

    initFreeDefaults(home.doc);
    initFreeDefaults(about.doc);

    return ProjectModel(
      name: '我的站点',
      currentPageId: 'pg_home',
      pages: [home, about],
    );
  }
}

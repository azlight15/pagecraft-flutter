import 'dart:convert';
import 'dart:math';

int _seq = 0;
final _rng = Random();

String newId() {
  _seq++;
  return 'n${_seq.toRadixString(16)}${_rng.nextInt(0xFFFF).toRadixString(16).padLeft(4, '0')}';
}

class Comp {
  String id;
  String type;
  Map<String, dynamic> p;
  List<Comp> children;

  Comp({
    String? id,
    required this.type,
    Map<String, dynamic>? props,
    List<Comp>? children,
  })  : id = id ?? newId(),
        p = props ?? <String, dynamic>{},
        children = children ?? <Comp>[];

  String s(String k, [String def = '']) {
    final v = p[k];
    if (v == null) return def;
    return v.toString();
  }

  double n(String k, [double def = 0]) {
    final v = p[k];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim()) ?? def;
    return def;
  }

  List<String> listStr(String k) {
    final v = p[k];
    if (v is List) return v.map((e) => e.toString()).toList();
    return <String>[];
  }

  List<List<String>> tableRows(String k) {
    final v = p[k];
    if (v is List) {
      return v
          .whereType<List>()
          .map((row) => row.map((cell) => cell.toString()).toList())
          .toList();
    }
    return <List<String>>[];
  }

  Comp? find(String targetId) {
    if (id == targetId) return this;
    for (final c in children) {
      final hit = c.find(targetId);
      if (hit != null) return hit;
    }
    return null;
  }

  Comp? parentOf(String targetId) {
    for (final c in children) {
      if (c.id == targetId) return this;
      final hit = c.parentOf(targetId);
      if (hit != null) return hit;
    }
    return null;
  }

  bool isDescendant(Comp maybeChild) {
    for (final c in children) {
      if (identical(c, maybeChild) || c.id == maybeChild.id) return true;
      if (c.isDescendant(maybeChild)) return true;
    }
    return false;
  }

  Comp deepCopy({bool keepId = false}) {
    final clonedProps = jsonDecode(jsonEncode(p)) as Map<String, dynamic>;
    return Comp(
      id: keepId ? id : newId(),
      type: type,
      props: clonedProps,
      children: children.map((c) => c.deepCopy(keepId: keepId)).toList(),
    );
  }

  factory Comp.fromJson(Map<String, dynamic> j) {
    final t = (j['type'] ?? 'page').toString();
    var id = (j['id'] ?? '').toString();
    if (t == 'page' && id.isEmpty) id = 'root';
    if (t != 'page' && id.isEmpty) id = newId();
    final props = <String, dynamic>{};
    if (j['props'] is Map) {
      (j['props'] as Map).forEach((k, v) {
        props[k.toString()] = v;
      });
    }
    final kids = <Comp>[];
    if (j['children'] is List) {
      for (final k in (j['children'] as List)) {
        if (k is Map<String, dynamic>) {
          kids.add(Comp.fromJson(k));
        } else if (k is Map) {
          kids.add(Comp.fromJson(Map<String, dynamic>.from(k)));
        }
      }
    }
    return Comp(id: id, type: t, props: props, children: kids);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'props': p,
        'children': children.map((c) => c.toJson()).toList(),
      };
}

class PageModel {
  String id;
  String name;
  Comp doc;

  PageModel({required this.id, required this.name, Comp? doc})
      : doc = doc ?? Comp(id: 'root', type: 'page');

  factory PageModel.fromJson(Map<String, dynamic> j) {
    final id = (j['id'] ?? newId()).toString();
    final name = (j['name'] ?? '页面').toString();
    Comp doc;
    if (j['doc'] is Map) {
      doc = Comp.fromJson(Map<String, dynamic>.from(j['doc'] as Map));
    } else {
      doc = Comp(id: 'root', type: 'page');
    }
    return PageModel(id: id, name: name, doc: doc);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'doc': doc.toJson(),
      };
}

class ProjectModel {
  int version;
  String name;
  String currentPageId;
  List<PageModel> pages;

  ProjectModel({
    this.version = 3,
    this.name = '未命名页面',
    this.currentPageId = '',
    List<PageModel>? pages,
  }) : pages = pages ?? <PageModel>[];

  PageModel? get current {
    for (final p in pages) {
      if (p.id == currentPageId) return p;
    }
    return pages.isNotEmpty ? pages.first : null;
  }

  factory ProjectModel.fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw FormatException('格式不正确');
    final o = Map<String, dynamic>.from(decoded);
    final name = (o['name'] ?? '未命名页面').toString();
    final pages = <PageModel>[];

    if (o['pages'] is List) {
      for (final po in (o['pages'] as List)) {
        if (po is Map) {
          pages.add(PageModel.fromJson(Map<String, dynamic>.from(po)));
        }
      }
    } else if (o['doc'] is Map) {
      final doc = Comp.fromJson(Map<String, dynamic>.from(o['doc'] as Map));
      pages.add(PageModel(id: newId(), name: '首页', doc: doc));
    }

    if (pages.isEmpty) {
      pages.add(PageModel(id: newId(), name: '首页'));
    }

    var curId = (o['currentPageId'] ?? pages.first.id).toString();
    if (!pages.any((p) => p.id == curId)) {
      curId = pages.first.id;
    }

    return ProjectModel(
      version: 3,
      name: name,
      currentPageId: curId,
      pages: pages,
    );
  }

  String toJsonString({bool pretty = true}) {
    final map = {
      'version': 3,
      'name': name,
      'currentPageId': currentPageId,
      'pages': pages.map((p) => p.toJson()).toList(),
    };
    return pretty ? const JsonEncoder.withIndent('  ').convert(map) : jsonEncode(map);
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'canvas.dart';
import 'catalog.dart';
import 'export.dart';
import 'model.dart';
import 'preview.dart';
import 'props.dart';
import 'theme.dart';
import 'widgets.dart';

class PageCraftApp extends StatefulWidget {
  const PageCraftApp({super.key});

  @override
  State<PageCraftApp> createState() => _PageCraftAppState();
}

class _PageCraftAppState extends State<PageCraftApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _msgKey = GlobalKey<ScaffoldMessengerState>();
  PcTheme _theme = PcTheme.dark;
  ProjectModel _project = Catalog.demoProject();
  String? _selectedId;
  int _leftTab = 0; // 0: 组件, 1: 页面, 2: 图层
  final Set<String> _collapsedLayers = <String>{};
  int _deviceIdx = 0; // 0: desktop, 1: tablet, 2: mobile
  double _zoom = 1.0;
  bool _showGuides = false;
  String _paletteQuery = '';
  String _layerQuery = '';

  final List<String> _history = [];
  int _histIdx = -1;
  Comp? _clipboard;
  Map<String, dynamic>? _styleClipboard;

  Timer? _saveTimer;
  Timer? _nameHistoryTimer;
  Timer? _propHistoryTimer;
  String? _savePath;
  String? _backupPath;
  String? _themePath;
  bool _hasBackupFile = false;
  bool _isSaving = false;
  bool _savePending = false;
  bool _savePendingNotify = false;
  bool _skipNextBackup = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pushHistory();
    _initStorage();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    _nameHistoryTimer?.cancel();
    _propHistoryTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _saveNow();
    }
  }

  Future<void> _initStorage() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final themeFile = File(p.join(dir.path, 'theme.txt'));
      _themePath = themeFile.path;
      if (await themeFile.exists()) {
        final rawTheme = (await themeFile.readAsString()).trim();
        final parts = rawTheme.split(':');
        final mode = parts.first;
        final seed = parts.length > 1 ? parts[1] : 'indigo';
        if (mounted && (mode == 'light' || mode == 'dark')) {
          setState(() => _theme = PcTheme.fromSeed(
                brightness: mode == 'light' ? Brightness.light : Brightness.dark,
                seedKey: seed,
              ));
        }
      }

      final file = File(p.join(dir.path, 'project.json'));
      final tmpFile = File('${file.path}.tmp');
      final bakFile = File(p.join(dir.path, 'project.bak.json'));
      _savePath = file.path;
      _backupPath = bakFile.path;
      final bakExists = await bakFile.exists();
      if (mounted && bakExists) {
        setState(() => _hasBackupFile = true);
      }
      if (!await file.exists() && await tmpFile.exists()) {
        try {
          final tmpRaw = await tmpFile.readAsString();
          ProjectModel.fromJsonString(tmpRaw);
          await tmpFile.rename(file.path);
        } catch (_) {
          try {
            await tmpFile.delete();
          } catch (_) {}
        }
      } else if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      if (await file.exists()) {
        final raw = await file.readAsString();
        try {
          final loaded = ProjectModel.fromJsonString(raw);
          for (final pg in loaded.pages) {
            Catalog.fillDefaults(pg.doc);
          }
          if (!mounted) return;
          setState(() {
            _project = loaded;
            _selectedId = null;
            _history.clear();
            _histIdx = -1;
            _pushHistory();
          });
        } catch (_) {
          final ts = DateTime.now().millisecondsSinceEpoch;
          final backup = File(p.join(dir.path, 'project.corrupt.$ts.json'));
          await backup.writeAsString(raw);
          try {
            await file.delete();
          } catch (_) {}
          _skipNextBackup = true;
          _showToast('检测到损坏的存档，已备份原文件并加载默认示例');
        }
      }
    } catch (_) {
      // 忽略本地目录不可用异常
    }
  }

  Future<void> _setTheme(PcTheme next) async {
    setState(() => _theme = next);
    final path = _themePath;
    if (path != null) {
      try {
        final f = File(path);
        await f.parent.create(recursive: true);
        await f.writeAsString('${next.name}:${next.seedKey}', flush: true);
      } catch (_) {
        // 忽略主题写入失败
      }
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _saveNow);
  }

  Future<void> _saveNow({bool notify = false}) async {
    final path = _savePath;
    if (path == null) return;
    if (_isSaving) {
      _savePending = true;
      _savePendingNotify = _savePendingNotify || notify;
      return;
    }
    _isSaving = true;
    try {
      final f = File(path);
      await f.parent.create(recursive: true);
      final tmp = File('$path.tmp');
      await tmp.writeAsString(_project.toJsonString(), flush: true);
      if (await f.exists()) {
        if (!_skipNextBackup && _backupPath != null) {
          try {
            await f.copy(_backupPath!);
            if (mounted && !_hasBackupFile) {
              setState(() => _hasBackupFile = true);
            }
          } catch (_) {}
        }
        _skipNextBackup = false;
        try {
          await tmp.rename(path);
        } catch (_) {
          await f.delete();
          await tmp.rename(path);
        }
      } else {
        _skipNextBackup = false;
        await tmp.rename(path);
      }
      if (notify) _showToast('已保存项目');
    } catch (_) {
      if (notify) _showToast('保存失败');
    } finally {
      _isSaving = false;
      if (_savePending) {
        final againNotify = _savePendingNotify;
        _savePending = false;
        _savePendingNotify = false;
        unawaited(_saveNow(notify: againNotify));
      }
    }
  }

  Future<void> _restoreFromBackup() async {
    final bakPath = _backupPath;
    if (bakPath == null || !await File(bakPath).exists()) {
      _showToast('暂无可用的备份存档');
      return;
    }
    final ok = await _confirmDialog('从备份恢复存档', '确定从最近一次自动备份恢复项目吗？当前未保存的改动将被替换。');
    if (!ok || !mounted) return;
    try {
      final raw = await File(bakPath).readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['pages'] is! List || (decoded['pages'] as List).isEmpty) {
        throw const FormatException('Invalid backup');
      }
      final loaded = ProjectModel.fromJsonString(raw);
      for (final pg in loaded.pages) {
        Catalog.fillDefaults(pg.doc);
      }
      if (!mounted) return;
      _skipNextBackup = true;
      setState(() {
        _project = loaded;
        _selectedId = null;
        _collapsedLayers.clear();
      });
      _commitChange();
      _showToast('已从备份恢复项目（${loaded.pages.length} 个页面）');
    } catch (_) {
      if (mounted) _showToast('备份存档损坏或格式无效');
    }
  }

  void _showToast(String msg, {String? actionLabel, VoidCallback? onAction}) {
    final messenger = _msgKey.currentState;
    if (messenger == null) return;
    final t = _theme;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: actionLabel != null ? 360 : 280,
        duration: Duration(seconds: actionLabel != null ? 4 : 2),
        backgroundColor: t.panel3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: t.border),
        ),
        content: Text(msg, style: TextStyle(fontSize: 12.5, color: t.text)),
        action: actionLabel != null && onAction != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: t.accent,
                onPressed: onAction,
              )
            : null,
      ),
    );
  }

  void _revealInFolder(String filePath) {
    if (Platform.isWindows) {
      Process.run('explorer', ['/select,', filePath]);
    } else if (Platform.isMacOS) {
      Process.run('open', ['-R', filePath]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [p.dirname(filePath)]);
    }
  }

  void _pushHistory() {
    final snap = _project.toJsonString(pretty: false);
    if (_histIdx >= 0 && _histIdx < _history.length && _history[_histIdx] == snap) {
      return;
    }
    if (_histIdx < _history.length - 1) {
      _history.removeRange(_histIdx + 1, _history.length);
    }
    _history.add(snap);
    if (_history.length > 60) {
      _history.removeAt(0);
    }
    _histIdx = _history.length - 1;
  }

  void _commitChange() {
    _propHistoryTimer?.cancel();
    _pushHistory();
    _scheduleSave();
  }

  void _commitChangeDebounced() {
    _scheduleSave();
    _propHistoryTimer?.cancel();
    _propHistoryTimer = Timer(const Duration(milliseconds: 350), _pushHistory);
  }

  void _undo() {
    if (_histIdx <= 0) return;
    _propHistoryTimer?.cancel();
    _histIdx--;
    setState(() {
      _project = ProjectModel.fromJsonString(_history[_histIdx]);
      _selectedId = null;
      _collapsedLayers.clear();
    });
    _scheduleSave();
    _showToast('已撤销');
  }

  void _redo() {
    if (_histIdx >= _history.length - 1) return;
    _propHistoryTimer?.cancel();
    _histIdx++;
    setState(() {
      _project = ProjectModel.fromJsonString(_history[_histIdx]);
      _selectedId = null;
      _collapsedLayers.clear();
    });
    _scheduleSave();
    _showToast('已重做');
  }

  PageModel get _currentPage => _project.current ?? _project.pages.first;

  Comp? get _selectedComp {
    final id = _selectedId;
    if (id == null) return null;
    return _currentPage.doc.find(id);
  }

  String _deviceStr() {
    switch (_deviceIdx) {
      case 1:
        return 'tablet';
      case 2:
        return 'mobile';
      default:
        return 'desktop';
    }
  }

  bool _isLockedOrAncestorLocked(String compId) {
    final doc = _currentPage.doc;
    Comp? cur = doc.find(compId);
    while (cur != null) {
      if (cur.p['locked'] == true) return true;
      if (cur.id == doc.id) break;
      cur = doc.parentOf(cur.id);
    }
    return false;
  }

  void _insertComponent(String type) {
    final doc = _currentPage.doc;
    final sel = _selectedComp;
    if (sel != null && Catalog.isContainer(sel.type)) {
      if (_isLockedOrAncestorLocked(sel.id)) {
        _showToast('容器已锁定，请先解锁');
        return;
      }
      final comp = Catalog.create(type);
      sel.children.add(comp);
      setState(() => _selectedId = comp.id);
      _commitChange();
      return;
    }
    final comp = Catalog.create(type);
    final sz = Catalog.defaultFreeSize(comp);
    final offset = (doc.children.length % 6) * 28.0;
    comp.p['x'] = 32.0 + offset;
    comp.p['y'] = 32.0 + offset;
    comp.p['freeW'] = sz.$1;
    comp.p['freeH'] = sz.$2;
    doc.children.add(comp);
    setState(() => _selectedId = comp.id);
    _commitChange();
  }

  void _updateCompPath(String compId, String path, String val) {
    final c = _currentPage.doc.find(compId);
    if (c == null) return;
    final parts = path.split('.');
    setState(() {
      if (parts[0] == 'items' || parts[0] == 'header') {
        final list = c.listStr(parts[0]);
        final idx = int.tryParse(parts.length > 1 ? parts[1] : '') ?? -1;
        if (idx >= 0 && idx < list.length) {
          list[idx] = val;
          c.p[parts[0]] = list;
        }
      } else if (parts[0] == 'rows') {
        final rows = c.tableRows('rows');
        final r = int.tryParse(parts.length > 1 ? parts[1] : '') ?? -1;
        final col = int.tryParse(parts.length > 2 ? parts[2] : '') ?? -1;
        if (r >= 0 && r < rows.length && col >= 0 && col < rows[r].length) {
          rows[r][col] = val;
          c.p['rows'] = rows;
        }
      } else {
        c.p[parts[0]] = val;
      }
    });
    _commitChange();
  }

  void _handleDrop(DragPayload payload, String targetParentId, int index) {
    final doc = _currentPage.doc;
    final targetParent = doc.find(targetParentId);
    if (targetParent == null) return;
    if (_isLockedOrAncestorLocked(targetParent.id)) {
      _showToast('目标容器已锁定，请先解锁');
      return;
    }

    if (payload.paletteType != null) {
      final comp = Catalog.create(payload.paletteType!);
      final safeIdx = index.clamp(0, targetParent.children.length);
      targetParent.children.insert(safeIdx, comp);
      setState(() => _selectedId = comp.id);
      _commitChange();
      return;
    }

    if (payload.compId != null) {
      final moving = doc.find(payload.compId!);
      final oldParent = doc.parentOf(payload.compId!);
      if (moving == null || oldParent == null) return;
      if (_isLockedOrAncestorLocked(moving.id)) {
        _showToast('组件已锁定，请先解锁再移动');
        return;
      }
      if (moving.id == targetParent.id || moving.isDescendant(targetParent)) return;

      final oldIdx = oldParent.children.indexWhere((c) => c.id == moving.id);
      oldParent.children.removeAt(oldIdx);

      var newIdx = index;
      if (identical(oldParent, targetParent) && oldIdx < newIdx) {
        newIdx--;
      }
      newIdx = newIdx.clamp(0, targetParent.children.length);
      targetParent.children.insert(newIdx, moving);
      setState(() => _selectedId = moving.id);
      _commitChange();
    }
  }

  void _moveLayer(String compId, int delta) {
    final doc = _currentPage.doc;
    if (_isLockedOrAncestorLocked(compId)) {
      _showToast('组件已锁定，请先解锁再移动');
      return;
    }
    final parent = doc.parentOf(compId);
    if (parent == null) return;
    final idx = parent.children.indexWhere((c) => c.id == compId);
    final next = idx + delta;
    if (idx < 0 || next < 0 || next >= parent.children.length) return;
    setState(() {
      final item = parent.children.removeAt(idx);
      parent.children.insert(next, item);
    });
    _commitChange();
  }

  void _moveLayerEdge(String compId, {required bool toTop}) {
    final doc = _currentPage.doc;
    if (_isLockedOrAncestorLocked(compId)) {
      _showToast('组件已锁定，请先解锁再移动');
      return;
    }
    final parent = doc.parentOf(compId);
    if (parent == null || parent.children.length < 2) return;
    final idx = parent.children.indexWhere((c) => c.id == compId);
    if (idx < 0) return;
    final target = toTop ? 0 : parent.children.length - 1;
    if (idx == target) return;
    setState(() {
      final item = parent.children.removeAt(idx);
      parent.children.insert(target, item);
    });
    _commitChange();
  }

  void _duplicateComp(String compId) {
    final doc = _currentPage.doc;
    if (_isLockedOrAncestorLocked(compId)) {
      _showToast('组件已锁定，请先解锁再复制');
      return;
    }
    final parent = doc.parentOf(compId);
    if (parent == null) return;
    final idx = parent.children.indexWhere((c) => c.id == compId);
    if (idx < 0) return;
    final copy = parent.children[idx].deepCopy();
    setState(() {
      parent.children.insert(idx + 1, copy);
      _selectedId = copy.id;
    });
    _commitChange();
  }

  void _deleteComp(String compId) {
    final doc = _currentPage.doc;
    if (_isLockedOrAncestorLocked(compId)) {
      _showToast('组件已锁定，请先解锁再删除');
      return;
    }
    final parent = doc.parentOf(compId);
    if (parent == null) return;
    setState(() {
      parent.children.removeWhere((c) => c.id == compId);
      if (_selectedId == compId) _selectedId = null;
    });
    _commitChange();
  }

  void _copyComp(String compId) {
    final comp = _currentPage.doc.find(compId);
    if (comp == null || comp.type == 'page') return;
    final copy = comp.deepCopy();
    _clipboard = copy;
    final encoded = jsonEncode({'__pagecraft_comp__': true, 'comp': copy.toJson()});
    Clipboard.setData(ClipboardData(text: encoded));
    _showToast('已复制组件');
  }

  Future<void> _pasteComp() async {
    Comp? source = _clipboard;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text;
      if (raw != null && raw.contains('__pagecraft_comp__')) {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['__pagecraft_comp__'] == true && decoded['comp'] is Map) {
          source = Comp.fromJson(Map<String, dynamic>.from(decoded['comp'] as Map));
          Catalog.fillDefaults(source);
        }
      }
    } catch (_) {
      // 忽略系统剪贴板解析失败，回退至内置剪贴板
    }
    if (source == null || !mounted) return;
    final doc = _currentPage.doc;
    final sel = _selectedComp;
    if (sel != null && Catalog.isContainer(sel.type)) {
      if (_isLockedOrAncestorLocked(sel.id)) {
        _showToast('容器已锁定，请先解锁');
        return;
      }
      final copy = source.deepCopy();
      setState(() {
        sel.children.add(copy);
        _selectedId = copy.id;
      });
      _commitChange();
      return;
    }
    final copy = source.deepCopy();
    final sz = Catalog.defaultFreeSize(copy);
    copy.p['x'] = (copy.n('x', 24) + 24).clamp(0.0, 2000.0);
    copy.p['y'] = (copy.n('y', 24) + 24).clamp(0.0, 3600.0);
    copy.p['freeW'] ??= sz.$1;
    copy.p['freeH'] ??= sz.$2;
    setState(() {
      doc.children.add(copy);
      _selectedId = copy.id;
    });
    _commitChange();
  }

  Future<bool> _confirmDialog(String title, String msg) async {
    final ctx = _navKey.currentContext;
    if (ctx == null) return false;
    final t = _theme;
    final res = await showDialog<bool>(
      context: ctx,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: t.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: t.border),
        ),
        title: Text(title, style: TextStyle(fontSize: 14, color: t.text)),
        content: Text(msg, style: TextStyle(fontSize: 13, color: t.muted, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlgCtx, false), child: Text('取消', style: TextStyle(color: t.muted))),
          TextButton(onPressed: () => Navigator.pop(dlgCtx, true), child: Text('确定', style: TextStyle(color: t.accent))),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _clearCurrentPage() async {
    if (_currentPage.doc.children.isEmpty) return;
    final ok = await _confirmDialog('清空当前页', '确定要清空「${_currentPage.name}」的所有组件吗？');
    if (!ok || !mounted) return;
    setState(() {
      _currentPage.doc.children.clear();
      _selectedId = null;
    });
    _commitChange();
    _showToast('已清空当前页');
  }

  Future<void> _newProject() async {
    final ok = await _confirmDialog('新建项目', '确定新建空白项目吗？当前未导出的改动将被替换。');
    if (!ok || !mounted) return;
    final pg = PageModel(id: newId(), name: '首页');
    setState(() {
      _project = ProjectModel(name: '未命名项目', currentPageId: pg.id, pages: [pg]);
      _selectedId = null;
      _collapsedLayers.clear();
    });
    _commitChange();
    _showToast('已新建空白项目');
  }

  Future<void> _resetDemoProject() async {
    final ok = await _confirmDialog('恢复默认示例', '确定恢复到初始示例项目吗？当前未导出的改动将被替换。');
    if (!ok || !mounted) return;
    setState(() {
      _project = Catalog.demoProject();
      _selectedId = null;
      _collapsedLayers.clear();
    });
    _commitChange();
    _showToast('已恢复默认示例项目');
  }

  void _addPage() {
    final pg = PageModel(id: newId(), name: '页面 ${_project.pages.length + 1}');
    Catalog.initFreeDefaults(pg.doc);
    setState(() {
      _project.pages.add(pg);
      _project.currentPageId = pg.id;
      _selectedId = null;
    });
    _commitChange();
  }

  void _addTemplatePage(String kind) {
    late final PageModel pg;
    if (kind == 'contact') {
      pg = PageModel(
        id: newId(),
        name: '联系我们',
        doc: Comp(id: 'root', type: 'page', children: [
          Catalog.create('navbar', {'logo': _project.name, 'links': ['首页', '产品', '联系'], 'x': 24.0, 'y': 20.0, 'freeW': 840.0, 'freeH': 64.0}),
          Catalog.create('heading', {'text': '联系我们', 'fontSize': 32.0, 'align': 'center', 'padding': 12.0, 'x': 180.0, 'y': 104.0, 'freeW': 520.0, 'freeH': 76.0}),
          Catalog.create('card', {'padding': 24.0, 'x': 180.0, 'y': 192.0, 'freeW': 520.0, 'freeH': 410.0})
            ..children.addAll([
              Catalog.create('input', {'placeholder': '您的姓名'}),
              Catalog.create('spacer', {'height': 12.0}),
              Catalog.create('input', {'placeholder': '电子邮箱'}),
              Catalog.create('spacer', {'height': 12.0}),
              Catalog.create('textarea', {'placeholder': '请填写留言内容...', 'height': 110.0}),
              Catalog.create('spacer', {'height': 16.0}),
              Catalog.create('button', {'text': '提交留言', 'width': 'auto'}),
            ]),
        ]),
      );
    } else if (kind == 'portfolio') {
      pg = PageModel(
        id: newId(),
        name: '个人主页',
        doc: Comp(id: 'root', type: 'page', children: [
          Catalog.create('navbar', {'logo': 'Alex Studio', 'links': ['首页', '作品', '关于'], 'x': 24.0, 'y': 20.0, 'freeW': 840.0, 'freeH': 64.0}),
          Catalog.create('heading', {'text': '你好，我是独立设计师与开发者', 'fontSize': 34.0, 'align': 'center', 'padding': 16.0, 'x': 100.0, 'y': 108.0, 'freeW': 680.0, 'freeH': 92.0}),
          Catalog.create('text', {'text': '专注于简洁、高效的桌面与 Web 产品体验设计。', 'align': 'center', 'color': '#6b7280', 'x': 140.0, 'y': 208.0, 'freeW': 600.0, 'freeH': 56.0}),
          Catalog.create('button', {'text': '查看作品集', 'width': 'auto', 'align': 'center', 'x': 360.0, 'y': 280.0, 'freeW': 160.0, 'freeH': 48.0}),
          Catalog.create('columns', {'gap': 16.0, 'padding': 12.0, 'x': 24.0, 'y': 352.0, 'freeW': 840.0, 'freeH': 196.0})
            ..children = [
              Catalog.create('column')
                ..children.add(Catalog.create('card')
                  ..children.addAll([
                    Catalog.create('heading', {'text': '项目 A · 可视化搭建器', 'fontSize': 18.0, 'padding': 4.0}),
                    Catalog.create('text', {'text': '支持多页面管理与实时 HTML/ZIP 导出。', 'fontSize': 14.0}),
                  ])),
              Catalog.create('column')
                ..children.add(Catalog.create('card')
                  ..children.addAll([
                    Catalog.create('heading', {'text': '项目 B · 设计系统', 'fontSize': 18.0, 'padding': 4.0}),
                    Catalog.create('text', {'text': '统一的组件规范与暗色主题适配。', 'fontSize': 14.0}),
                  ])),
            ],
        ]),
      );
    } else if (kind == 'login') {
      pg = PageModel(
        id: newId(),
        name: '登录',
        doc: Comp(id: 'root', type: 'page', props: {'bg': '#f3f4f6'}, children: [
          Catalog.create('card', {'padding': 28.0, 'radius': 14.0, 'x': 240.0, 'y': 72.0, 'freeW': 400.0, 'freeH': 390.0})
            ..children.addAll([
              Catalog.create('heading', {'text': '欢迎回来', 'fontSize': 26.0, 'align': 'center', 'padding': 6.0}),
              Catalog.create('text', {'text': '请登录您的账号继续使用', 'align': 'center', 'color': '#6b7280', 'fontSize': 14.0}),
              Catalog.create('spacer', {'height': 16.0}),
              Catalog.create('input', {'placeholder': '邮箱或用户名'}),
              Catalog.create('spacer', {'height': 12.0}),
              Catalog.create('input', {'placeholder': '密码'}),
              Catalog.create('spacer', {'height': 18.0}),
              Catalog.create('button', {'text': '立即登录', 'width': '100%'}),
            ]),
        ]),
      );
    } else if (kind == 'material') {
      final cs = PcTheme.fromSeed(brightness: Brightness.light, seedKey: _theme.seedKey).colorScheme;
      final pri = colorToHex(cs.primary);
      final onPri = colorToHex(cs.onPrimary);
      final priCont = colorToHex(cs.primaryContainer);
      final onPriCont = colorToHex(cs.onPrimaryContainer);
      final surf = colorToHex(cs.surface);
      final surfCont = colorToHex(cs.surfaceContainer);
      final onSurf = colorToHex(cs.onSurface);
      final onSurfVar = colorToHex(cs.onSurfaceVariant);
      final outVar = colorToHex(cs.outlineVariant);
      pg = PageModel(
        id: newId(),
        name: 'Material 3 展示页',
        doc: Comp(id: 'root', type: 'page', props: {'bg': surf, 'maxWidth': '1080px'}, children: [
          Catalog.create('navbar', {'logo': _project.name, 'bg': pri, 'color': onPri, 'links': ['首页', '特性', '关于'], 'x': 24.0, 'y': 20.0, 'freeW': 840.0, 'freeH': 64.0}),
          Catalog.create('card', {'bg': priCont, 'border': 'transparent', 'radius': 24.0, 'padding': 32.0, 'shadow': 'none', 'x': 24.0, 'y': 108.0, 'freeW': 840.0, 'freeH': 230.0})
            ..children.addAll([
              Catalog.create('heading', {'text': 'Material Design 3 风格页面', 'fontSize': 34.0, 'color': onPriCont, 'align': 'center', 'padding': 6.0}),
              Catalog.create('text', {'text': '使用动态种子色板、Tonal 容器卡片与胶囊按钮构建现代桌面与网页体验。', 'color': onPriCont, 'align': 'center', 'fontSize': 15.0}),
              Catalog.create('spacer', {'height': 16.0}),
              Catalog.create('button', {'text': '立即体验', 'bg': pri, 'color': onPri, 'radius': 24.0, 'padding': 12.0, 'align': 'center', 'width': 'auto'}),
            ]),
          Catalog.create('columns', {'gap': 16.0, 'padding': 4.0, 'x': 24.0, 'y': 362.0, 'freeW': 840.0, 'freeH': 190.0})
            ..children = [
              Catalog.create('column')
                ..children.add(Catalog.create('card', {'bg': surfCont, 'border': outVar, 'radius': 18.0, 'padding': 22.0, 'shadow': 'sm'})
                  ..children.addAll([
                    Catalog.create('heading', {'text': 'Tonal 层级卡片', 'fontSize': 18.0, 'color': onSurf, 'padding': 4.0}),
                    Catalog.create('text', {'text': '柔和的表面层级区分，兼顾明暗对比与可读性。', 'color': onSurfVar, 'fontSize': 14.0}),
                  ])),
              Catalog.create('column')
                ..children.add(Catalog.create('card', {'bg': surfCont, 'border': outVar, 'radius': 18.0, 'padding': 22.0, 'shadow': 'sm'})
                  ..children.addAll([
                    Catalog.create('heading', {'text': '跨端一致导出', 'fontSize': 18.0, 'color': onSurf, 'padding': 4.0}),
                    Catalog.create('text', {'text': '保留完整 JSON v3 结构，一键导出 HTML 与整站 ZIP。', 'color': onSurfVar, 'fontSize': 14.0}),
                  ])),
            ],
        ]),
      );
    } else {
      pg = PageModel(
        id: newId(),
        name: '产品介绍',
        doc: Comp(id: 'root', type: 'page', children: [
          Catalog.create('navbar', {'logo': _project.name, 'links': ['首页', '特性', '定价'], 'x': 24.0, 'y': 20.0, 'freeW': 840.0, 'freeH': 64.0}),
          Catalog.create('heading', {'text': '核心功能亮点', 'fontSize': 34.0, 'align': 'center', 'padding': 16.0, 'x': 140.0, 'y': 108.0, 'freeW': 600.0, 'freeH': 88.0}),
          Catalog.create('text', {'text': '开箱即用的响应式布局，助力快速上线。', 'align': 'center', 'x': 160.0, 'y': 204.0, 'freeW': 560.0, 'freeH': 56.0}),
          Catalog.create('columns', {'gap': 16.0, 'padding': 16.0, 'x': 24.0, 'y': 284.0, 'freeW': 840.0, 'freeH': 190.0})
            ..children = [
              Catalog.create('column')
                ..children.add(Catalog.create('card')
                  ..children.addAll([
                    Catalog.create('heading', {'text': '高效搭建', 'fontSize': 20.0, 'padding': 4.0}),
                    Catalog.create('text', {'text': '拖拽式组件与实时样式调节。'}),
                  ])),
              Catalog.create('column')
                ..children.add(Catalog.create('card')
                  ..children.addAll([
                    Catalog.create('heading', {'text': '一键导出', 'fontSize': 20.0, 'padding': 4.0}),
                    Catalog.create('text', {'text': '支持单页 HTML 与整站 ZIP 打包。'}),
                  ])),
            ],
        ]),
      );
    }
    Catalog.initFreeDefaults(pg.doc);
    setState(() {
      _project.pages.add(pg);
      _project.currentPageId = pg.id;
      _selectedId = null;
    });
    _commitChange();
    _showToast('已从模板创建「${pg.name}」');
  }

  void _applyMaterial3ToCurrentPage() {
    final cs = PcTheme.fromSeed(brightness: Brightness.light, seedKey: _theme.seedKey).colorScheme;
    final pri = colorToHex(cs.primary);
    final onPri = colorToHex(cs.onPrimary);
    final surf = colorToHex(cs.surface);
    final surfCont = colorToHex(cs.surfaceContainer);
    final onSurf = colorToHex(cs.onSurface);
    final onSurfVar = colorToHex(cs.onSurfaceVariant);
    final outVar = colorToHex(cs.outlineVariant);

    void applyComp(Comp c) {
      if (c.p['locked'] != true) {
        switch (c.type) {
          case 'navbar':
            c.p['bg'] = pri;
            c.p['color'] = onPri;
            break;
          case 'button':
            c.p['bg'] = pri;
            c.p['color'] = onPri;
            c.p['radius'] = 24.0;
            c.p['shadow'] = 'sm';
            break;
          case 'card':
            c.p['bg'] = surfCont;
            c.p['border'] = outVar;
            c.p['radius'] = 18.0;
            c.p['shadow'] = 'sm';
            break;
          case 'heading':
            c.p['color'] = onSurf;
            break;
          case 'text':
          case 'list':
            c.p['color'] = onSurfVar;
            break;
          case 'input':
          case 'textarea':
          case 'select':
            c.p['bg'] = surf;
            c.p['border'] = outVar;
            c.p['color'] = onSurf;
            c.p['radius'] = 12.0;
            break;
        }
      }
      for (final ch in c.children) {
        applyComp(ch);
      }
    }

    setState(() {
      _currentPage.doc.p['bg'] = surf;
      for (final ch in _currentPage.doc.children) {
        applyComp(ch);
      }
    });
    _commitChange();
    _showToast('已为当前页套用 Material 3 配色与圆角');
  }

  void _duplicatePage(PageModel src) {
    final copyDoc = src.doc.deepCopy(keepId: false);
    copyDoc.id = 'root';
    final pg = PageModel(id: newId(), name: '${src.name} 副本', doc: copyDoc);
    setState(() {
      _project.pages.add(pg);
      _project.currentPageId = pg.id;
      _selectedId = null;
    });
    _commitChange();
    _showToast('已复制页面「${pg.name}」');
  }

  Future<void> _deletePage(int idx) async {
    if (_project.pages.length <= 1) {
      _showToast('至少要保留一个页面');
      return;
    }
    final pg = _project.pages[idx];
    final ok = await _confirmDialog('删除页面', '确定删除页面「${pg.name}」吗？');
    if (!ok || !mounted) return;
    setState(() {
      _project.pages.removeAt(idx);
      if (_project.currentPageId == pg.id) {
        _project.currentPageId = _project.pages.first.id;
        _selectedId = null;
        _collapsedLayers.clear();
      }
    });
    _commitChange();
  }

  void _showShortcutsDialog() {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final t = _theme;
    const rows = [
      ('Ctrl + Z / Ctrl + Y', '撤销 / 重做'),
      ('Ctrl + S / Ctrl + Shift + S', '保存本地存档 / 导出 JSON'),
      ('Ctrl + C / Ctrl + V', '复制 / 粘贴组件'),
      ('Ctrl + D / Delete', '原地复刻 / 删除选中组件'),
      ('Ctrl + ↑ / Ctrl + ↓', '上移 / 下移组件层级'),
      ('Alt + ↑ / F2', '选中父级容器 / 重命名当前页'),
      ('Ctrl + + / - / 0', '放大 / 缩小 / 重置画布缩放'),
      ('Ctrl + P / F5 / Esc', '打开预览 / 取消选中或退出编辑'),
    ];
    showDialog<void>(
      context: ctx,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: t.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: t.border),
        ),
        title: Text('快捷键一览', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.text)),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(r.$1, style: TextStyle(fontSize: 12.5, color: t.accent, fontWeight: FontWeight.w600)),
                      ),
                      Text(r.$2, style: TextStyle(fontSize: 12.5, color: t.text)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlgCtx), child: Text('知道了', style: TextStyle(color: t.accent))),
        ],
      ),
    );
  }

  void _showAuditDialog() {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final t = _theme;
    var totalComps = 0;
    var totalHidden = 0;
    var totalLocked = 0;
    final issues = <({String pageId, String pageName, String compId, String msg})>[];
    final pageIds = _project.pages.map((p) => p.id).toSet();

    void scan(PageModel pg, Comp c) {
      if (c.type != 'page') {
        totalComps++;
        if (c.p['hidden'] == true) totalHidden++;
        if (c.p['locked'] == true) totalLocked++;
        if ((c.type == 'image' || c.type == 'video') && c.s('src').trim().isEmpty) {
          issues.add((
            pageId: pg.id,
            pageName: pg.name,
            compId: c.id,
            msg: '${Catalog.labelOf(c.type)}未设置媒体地址',
          ));
        }
        if (c.type == 'button' && c.s('linkMode', 'external') == 'internal') {
          final target = c.s('linkPage');
          if (target.isEmpty || !pageIds.contains(target)) {
            issues.add((
              pageId: pg.id,
              pageName: pg.name,
              compId: c.id,
              msg: '按钮「${c.s('text', '按钮')}」指向的站内页面不存在',
            ));
          }
        }
      }
      for (final ch in c.children) {
        scan(pg, ch);
      }
    }

    for (final pg in _project.pages) {
      scan(pg, pg.doc);
    }

    showDialog<void>(
      context: ctx,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: t.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: t.border),
        ),
        title: Text('项目统计与检查', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.text)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '页面数：${_project.pages.length}  ·  组件总数：$totalComps  ·  隐藏：$totalHidden  ·  锁定：$totalLocked',
                style: TextStyle(fontSize: 12.5, color: t.text, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              if (issues.isEmpty)
                Row(
                  children: [
                    Icon(Icons.check_circle_outline_rounded, size: 18, color: t.ok),
                    const SizedBox(width: 8),
                    Text('未发现空媒体地址或失效的站内跳转', style: TextStyle(fontSize: 12.5, color: t.ok)),
                  ],
                )
              else ...[
                Text('发现 ${issues.length} 项待完善内容（点击可定位）：', style: TextStyle(fontSize: 12, color: t.muted)),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: issues.length,
                    itemBuilder: (_, idx) {
                      final it = issues[idx];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: InkWell(
                          onTap: () {
                            Navigator.pop(dlgCtx);
                            setState(() {
                              _project.currentPageId = it.pageId;
                              _selectedId = it.compId;
                            });
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: t.panel2,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: t.border),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.warning_amber_rounded, size: 15, color: t.accent),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '[${it.pageName}] ${it.msg}',
                                    style: TextStyle(fontSize: 12, color: t.text),
                                  ),
                                ),
                                Text('定位', style: TextStyle(fontSize: 11.5, color: t.accent)),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlgCtx), child: Text('关闭', style: TextStyle(color: t.accent))),
        ],
      ),
    );
  }

  void _showAboutDialog() {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final t = _theme;
    showDialog<void>(
      context: ctx,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: t.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: t.border),
        ),
        title: Text('关于 PageCraft', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.text)),
        content: Text(
          'PageCraft · 网页搭建器（Flutter 桌面版）\n\n'
          '• 16 种可视化组件拖拽与嵌套（含分栏内列）\n'
          '• 列表项 / 表格单元格 / 文本双击内联编辑\n'
          '• 多页面管理、复制与页面内链跳转\n'
          '• 桌面 / 平板 / 手机三端预览\n'
          '• 一键导出 JSON / HTML / 整站 ZIP\n'
          '• 界面字体：MiSans（小米科技有限责任公司）',
          style: TextStyle(fontSize: 13, color: t.muted, height: 1.6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlgCtx), child: Text('确定', style: TextStyle(color: t.accent))),
        ],
      ),
    );
  }

  void _handleContextAction(String action, String? compId) {
    switch (action) {
      case 'up':
        if (compId != null) _moveLayer(compId, -1);
        break;
      case 'down':
        if (compId != null) _moveLayer(compId, 1);
        break;
      case 'top':
        if (compId != null) _moveLayerEdge(compId, toTop: true);
        break;
      case 'bottom':
        if (compId != null) _moveLayerEdge(compId, toTop: false);
        break;
      case 'dup':
        if (compId != null) _duplicateComp(compId);
        break;
      case 'sync_all_pages':
        if (compId != null) {
          final comp = _currentPage.doc.find(compId);
          final others = _project.pages.where((p) => p.id != _currentPage.id).toList();
          if (comp != null && comp.type != 'page') {
            if (others.isEmpty) {
              _showToast('当前只有 1 个页面');
            } else {
              setState(() {
                for (final pg in others) {
                  if (comp.type == 'navbar') {
                    pg.doc.children.insert(0, comp.deepCopy());
                  } else {
                    pg.doc.children.add(comp.deepCopy());
                  }
                }
              });
              _commitChange();
              _showToast('已同步添加到其余 ${others.length} 个页面');
            }
          }
        }
        break;
      case 'send_to_page':
        if (compId != null) _sendCompToPageDialog(compId);
        break;
      case 'copy':
        if (compId != null) _copyComp(compId);
        break;
      case 'copy_style':
        if (compId != null) {
          final c = _currentPage.doc.find(compId);
          if (c != null && c.type != 'page') {
            _styleClipboard = Catalog.extractStyle(c);
            _showToast('已复制组件样式');
          }
        }
        break;
      case 'unwrap':
        if (compId != null) {
          final parent = _currentPage.doc.parentOf(compId);
          if (parent != null) {
            final idx = parent.children.indexWhere((c) => c.id == compId);
            if (idx >= 0 && _isLockedOrAncestorLocked(compId)) {
              _showToast('容器已锁定，请先解锁');
              break;
            }
            if (idx >= 0 && parent.children[idx].children.isNotEmpty) {
              setState(() {
                final container = parent.children.removeAt(idx);
                final kids = container.children;
                parent.children.insertAll(idx, kids);
                _selectedId = kids.first.id;
              });
              _commitChange();
              _showToast('已解散容器并保留子组件');
            }
          }
        }
        break;
      case 'wrap_card':
        if (compId != null) {
          final parent = _currentPage.doc.parentOf(compId);
          if (parent != null) {
            final idx = parent.children.indexWhere((c) => c.id == compId);
            if (idx >= 0 && _isLockedOrAncestorLocked(compId)) {
              _showToast('组件已锁定，请先解锁');
              break;
            }
            if (idx >= 0) {
              setState(() {
                final target = parent.children.removeAt(idx);
                final card = Catalog.create('card')..children.add(target);
                parent.children.insert(idx, card);
                _selectedId = card.id;
              });
              _commitChange();
              _showToast('已用卡片包裹');
            }
          }
        }
        break;
      case 'toggle_lock':
        if (compId != null) {
          final c = _currentPage.doc.find(compId);
          if (c != null && c.type != 'page') {
            setState(() => c.p['locked'] = !(c.p['locked'] == true));
            _commitChange();
          }
        }
        break;
      case 'toggle_hide':
        if (compId != null) {
          final c = _currentPage.doc.find(compId);
          if (c != null && c.type != 'page') {
            if (_isLockedOrAncestorLocked(compId)) {
              _showToast('组件已锁定，请先解锁');
              break;
            }
            setState(() => c.p['hidden'] = !(c.p['hidden'] == true));
            _commitChange();
          }
        }
        break;
      case 'paste_style':
        if (compId != null && _styleClipboard != null) {
          final c = _currentPage.doc.find(compId);
          if (c != null && c.type != 'page') {
            if (_isLockedOrAncestorLocked(compId)) {
              _showToast('组件已锁定，请先解锁');
              break;
            }
            setState(() => Catalog.applyStyle(c, _styleClipboard!));
            _commitChange();
            _showToast('已应用复制的样式');
          }
        } else if (_styleClipboard == null) {
          _showToast('请先复制一个组件的样式');
        }
        break;
      case 'paste':
        _pasteComp();
        break;
      case 'delete':
        if (compId != null) _deleteComp(compId);
        break;
      case 'clear':
        _clearCurrentPage();
        break;
      case 'preview':
        _openPreview();
        break;
      case 'export':
        _exportHtml();
        break;
    }
  }

  Future<void> _exportCurrentPageJson() async {
    try {
      final pg = _currentPage;
      final out = await FilePicker.platform.saveFile(
        dialogTitle: '导出当前页 JSON',
        fileName: '${Exporter.safeName(pg.name, 0)}.page.json',
        allowedExtensions: ['json'],
        type: FileType.custom,
      );
      if (out == null || !mounted) return;
      final payload = const JsonEncoder.withIndent('  ').convert(pg.toJson());
      await File(out).writeAsString(payload, flush: true);
      if (!mounted) return;
      _showToast('已导出页面「${pg.name}」', actionLabel: '打开目录', onAction: () => _revealInFolder(out));
    } catch (_) {
      if (mounted) _showToast('导出失败，请检查目标路径是否可写');
    }
  }

  Future<void> _importSinglePageJson() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = res?.files.single.path;
    if (path == null) return;
    try {
      final raw = await File(path).readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('Invalid JSON');
      final map = Map<String, dynamic>.from(decoded);
      PageModel imported;
      if (map.containsKey('pages') && map['pages'] is List && (map['pages'] as List).isNotEmpty) {
        final first = Map<String, dynamic>.from((map['pages'] as List).first as Map);
        imported = PageModel.fromJson(first);
      } else {
        imported = PageModel.fromJson(map);
      }
      imported.id = newId();
      Catalog.fillDefaults(imported.doc);
      setState(() {
        _project.pages.add(imported);
        _project.currentPageId = imported.id;
        _selectedId = null;
      });
      _commitChange();
      _showToast('已导入页面「${imported.name}」');
    } catch (_) {
      _showToast('页面 JSON 格式无效');
    }
  }

  Future<void> _importJson() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    final path = res?.files.single.path;
    if (path == null) return;
    try {
      final raw = await File(path).readAsString();
      final loaded = ProjectModel.fromJsonString(raw);
      for (final pg in loaded.pages) {
        Catalog.fillDefaults(pg.doc);
      }
      final ok = await _confirmDialog(
        '导入项目',
        '确定导入「${loaded.name}」（共 ${loaded.pages.length} 个页面）并替换当前项目吗？',
      );
      if (!ok || !mounted) return;
      setState(() {
        _project = loaded;
        _selectedId = null;
        _collapsedLayers.clear();
      });
      _commitChange();
      _showToast('已导入项目（${loaded.pages.length} 个页面）');
    } catch (_) {
      _showToast('JSON 格式无效');
    }
  }

  Future<void> _exportJson() async {
    try {
      final out = await FilePicker.platform.saveFile(
        dialogTitle: '导出 JSON',
        fileName: '${Exporter.safeName(_project.name, 0)}.json',
        allowedExtensions: ['json'],
        type: FileType.custom,
      );
      if (out == null || !mounted) return;
      await File(out).writeAsString(_project.toJsonString(), flush: true);
      if (!mounted) return;
      _showToast('已导出 JSON', actionLabel: '打开目录', onAction: () => _revealInFolder(out));
    } catch (_) {
      if (mounted) _showToast('导出 JSON 失败，请检查目标路径是否可写');
    }
  }

  Future<void> _copyPageHtml() async {
    try {
      final fmap = Exporter.fileMap(_project);
      final pg = _currentPage;
      final assets = await Exporter.inlineImageAssets(pg.doc);
      final html = Exporter.pageHtml(pg, fmap, assets);
      await Clipboard.setData(ClipboardData(text: html));
      if (!mounted) return;
      _showToast('已复制「${pg.name}」的 HTML 代码到剪贴板');
    } catch (_) {
      if (mounted) _showToast('复制 HTML 失败');
    }
  }

  Future<void> _exportHtml() async {
    try {
      final fmap = Exporter.fileMap(_project);
      final pg = _currentPage;
      final out = await FilePicker.platform.saveFile(
        dialogTitle: '导出当前页面 HTML',
        fileName: fmap[pg.id] ?? 'index.html',
        allowedExtensions: ['html'],
        type: FileType.custom,
      );
      if (out == null || !mounted) return;
      final assets = await Exporter.inlineImageAssets(pg.doc);
      final html = Exporter.pageHtml(pg, fmap, assets);
      await File(out).writeAsString(html, flush: true);
      if (!mounted) return;
      final hasLinks = Exporter.hasCrossPageLinks(pg, _project);
      final hasBigVid = Exporter.hasUninlinedLocalVideo(pg.doc, assets);
      final msg = (hasLinks || hasBigVid)
          ? '已导出单页 HTML（含跨页链接或大视频，完整体验请用导出 ZIP）'
          : '已导出 HTML';
      _showToast(msg, actionLabel: '打开目录', onAction: () => _revealInFolder(out));
    } catch (_) {
      if (mounted) _showToast('导出 HTML 失败，请检查目标路径是否可写');
    }
  }

  Future<void> _exportFolder() async {
    try {
      final dir = await FilePicker.platform.getDirectoryPath(dialogTitle: '选择静态网站导出目录');
      if (dir == null || dir.isEmpty || !mounted) return;
      await Exporter.writeFolder(_project, dir);
      if (!mounted) return;
      _showToast(
        '已导出静态站点到目录（${_project.pages.length} 个页面）',
        actionLabel: '打开目录',
        onAction: () => _revealInFolder(p.join(dir, 'index.html')),
      );
    } catch (_) {
      if (mounted) _showToast('导出文件夹失败，请检查目标路径是否可写');
    }
  }

  Future<void> _exportZip() async {
    try {
      final out = await FilePicker.platform.saveFile(
        dialogTitle: '导出整站 ZIP',
        fileName: '${Exporter.safeName(_project.name, 0)}.zip',
        allowedExtensions: ['zip'],
        type: FileType.custom,
      );
      if (out == null || !mounted) return;
      await Exporter.writeZip(_project, out);
      if (!mounted) return;
      _showToast(
        '已导出项目（${_project.pages.length} 个页面）',
        actionLabel: '打开目录',
        onAction: () => _revealInFolder(out),
      );
    } catch (_) {
      if (mounted) _showToast('导出 ZIP 失败，请检查目标路径是否可写');
    }
  }

  void _openPreview() {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    showDialog<void>(
      context: ctx,
      builder: (_) => PreviewDialog(
        theme: _theme,
        project: _project,
        initialPageId: _currentPage.id,
      ),
    );
  }

  bool _isTextInputFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final key = event.logicalKey;

    if (ctrl && key == LogicalKeyboardKey.keyS) {
      if (shift) {
        _exportJson();
      } else {
        _saveNow(notify: true);
      }
      return KeyEventResult.handled;
    }
    if ((ctrl && key == LogicalKeyboardKey.keyP) || key == LogicalKeyboardKey.f5) {
      _openPreview();
      return KeyEventResult.handled;
    }

    if (_isTextInputFocused()) return KeyEventResult.ignored;

    if (ctrl && key == LogicalKeyboardKey.keyZ) {
      shift ? _redo() : _undo();
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyY) {
      _redo();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f2) {
      _renamePageDialog(_currentPage);
      return KeyEventResult.handled;
    }
    final alt = HardwareKeyboard.instance.isAltPressed;
    if (alt && key == LogicalKeyboardKey.arrowUp && _selectedId != null) {
      final parent = _currentPage.doc.parentOf(_selectedId!);
      if (parent != null && parent.type != 'page') {
        setState(() => _selectedId = parent.id);
      } else {
        setState(() => _selectedId = null);
      }
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.arrowUp && _selectedId != null) {
      _moveLayer(_selectedId!, -1);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.arrowDown && _selectedId != null) {
      _moveLayer(_selectedId!, 1);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyD && _selectedId != null) {
      _duplicateComp(_selectedId!);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyC && _selectedId != null) {
      _copyComp(_selectedId!);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyV) {
      _pasteComp();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.delete && _selectedId != null) {
      _deleteComp(_selectedId!);
      return KeyEventResult.handled;
    }
    if (ctrl && (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.numpadAdd)) {
      setState(() => _zoom = (_zoom + 0.1).clamp(0.5, 1.3));
      return KeyEventResult.handled;
    }
    if (ctrl && (key == LogicalKeyboardKey.minus || key == LogicalKeyboardKey.numpadSubtract)) {
      setState(() => _zoom = (_zoom - 0.1).clamp(0.5, 1.3));
      return KeyEventResult.handled;
    }
    if (ctrl && (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0)) {
      setState(() => _zoom = 1.0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _selectedId != null) {
      setState(() => _selectedId = null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  int _countHidden(Comp root) {
    var total = 0;
    for (final c in root.children) {
      if (c.p['hidden'] == true) total++;
      total += _countHidden(c);
    }
    return total;
  }

  int _countLocked(Comp root) {
    var total = 0;
    for (final c in root.children) {
      if (c.p['locked'] == true) total++;
      total += _countLocked(c);
    }
    return total;
  }

  void _unlockAll(Comp root) {
    for (final c in root.children) {
      if (c.p['locked'] == true) c.p.remove('locked');
      _unlockAll(c);
    }
  }

  void _unhideAll(Comp root) {
    for (final c in root.children) {
      if (c.p['hidden'] == true) c.p.remove('hidden');
      _unhideAll(c);
    }
  }

  int _countComps(Comp root) {
    var total = 0;
    for (final c in root.children) {
      total += 1 + _countComps(c);
    }
    return total;
  }

  List<Comp> _breadcrumbPath() {
    final id = _selectedId;
    if (id == null) return const [];
    final path = <Comp>[];
    bool findPath(Comp cur) {
      if (cur.id == id) {
        if (cur.type != 'page') path.add(cur);
        return true;
      }
      for (final ch in cur.children) {
        if (findPath(ch)) {
          if (cur.type != 'page') path.insert(0, cur);
          return true;
        }
      }
      return false;
    }

    findPath(_currentPage.doc);
    return path;
  }

  @override
  Widget build(BuildContext context) {
    final t = _theme;
    final sel = _selectedComp;
    final narrow = MediaQuery.sizeOf(context).width < 1050;
    final leftW = narrow ? 210.0 : 260.0;
    final rightW = narrow ? 240.0 : 320.0;
    return MaterialApp(
      navigatorKey: _navKey,
      scaffoldMessengerKey: _msgKey,
      title: 'PageCraft - ${_project.name}',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'MiSans',
        brightness: t.isDark ? Brightness.dark : Brightness.light,
        scaffoldBackgroundColor: t.bg,
        dividerColor: t.border,
        colorScheme: t.colorScheme,
      ),
      home: Scaffold(
        backgroundColor: t.bg,
        body: Focus(
          autofocus: true,
          onKeyEvent: _handleKey,
          child: Stack(
            children: [
              Column(
                children: [
                  _buildTopBar(t),
                  Expanded(
                    child: Row(
                      children: [
                        _buildLeftPanel(t, width: leftW),
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(
                                child: CanvasArea(
                                  theme: t,
                                  page: _currentPage,
                                  selectedId: _selectedId,
                                  device: _deviceStr(),
                                  zoom: _zoom,
                                  showGuides: _showGuides,
                                  onSelect: (id) => setState(() => _selectedId = id),
                                  onQuickAdd: _insertComponent,
                                  onDropItem: _handleDrop,
                                  onUpdatePath: _updateCompPath,
                                  onUpdateFreeRect: (compId, x, y, w, h) {
                                    final c = _currentPage.doc.find(compId);
                                    if (c == null || _isLockedOrAncestorLocked(compId)) return;
                                    setState(() {
                                      c.p['x'] = x;
                                      c.p['y'] = y;
                                      c.p['freeW'] = w;
                                      c.p['freeH'] = h;
                                    });
                                    _commitChange();
                                  },
                                  onDropFree: (payload, x, y) {
                                    final doc = _currentPage.doc;
                                    if (payload.paletteType != null) {
                                      final comp = Catalog.create(payload.paletteType!);
                                      final sz = Catalog.defaultFreeSize(comp);
                                      comp.p['x'] = x;
                                      comp.p['y'] = y;
                                      comp.p['freeW'] = sz.$1;
                                      comp.p['freeH'] = sz.$2;
                                      setState(() {
                                        doc.children.add(comp);
                                        _selectedId = comp.id;
                                      });
                                      _commitChange();
                                    } else if (payload.compId != null) {
                                      final c = doc.find(payload.compId!);
                                      if (c == null || _isLockedOrAncestorLocked(c.id)) return;
                                      setState(() {
                                        c.p['x'] = x;
                                        c.p['y'] = y;
                                      });
                                      _commitChange();
                                    }
                                  },
                                  onContextAction: _handleContextAction,
                                ),
                              ),
                              _buildStatusBar(t),
                            ],
                          ),
                        ),
                        PropsPanel(
                          theme: t,
                          width: rightW,
                          comp: sel,
                          project: _project,
                          page: _currentPage,
                          onChanged: (key, val) {
                            if (sel == null) return;
                            setState(() => sel.p[key] = val);
                            _commitChangeDebounced();
                          },
                          onPagePropChanged: (key, val) {
                            setState(() => _currentPage.doc.p[key] = val);
                            _commitChangeDebounced();
                          },
                          onPageNameChanged: (val) {
                            final trimmed = val.trim();
                            if (trimmed.isEmpty) return;
                            setState(() => _currentPage.name = trimmed);
                            _commitChange();
                          },
                          onMoveUp: () {
                            if (_selectedId != null) _moveLayer(_selectedId!, -1);
                          },
                          onMoveDown: () {
                            if (_selectedId != null) _moveLayer(_selectedId!, 1);
                          },
                          onDuplicate: () {
                            if (_selectedId != null) _duplicateComp(_selectedId!);
                          },
                          onResetStyle: () {
                            if (sel == null) return;
                            setState(() => Catalog.resetStyle(sel));
                            _commitChange();
                            _showToast('已重置组件默认样式');
                          },
                          onToggleHide: () {
                            if (sel == null) return;
                            setState(() => sel.p['hidden'] = !(sel.p['hidden'] == true));
                            _commitChange();
                          },
                          onToggleLock: () {
                            if (sel == null) return;
                            setState(() => sel.p['locked'] = !(sel.p['locked'] == true));
                            _commitChange();
                          },
                          onSelectParent: () {
                            if (sel == null) return null;
                            final parent = _currentPage.doc.parentOf(sel.id);
                            if (parent == null || parent.type == 'page') return null;
                            return () => setState(() => _selectedId = parent.id);
                          }(),
                          onDelete: () {
                            if (_selectedId != null) _deleteComp(_selectedId!);
                          },
                          onAddColumn: sel != null && sel.type == 'columns'
                              ? () {
                                  setState(() => sel.children.add(Catalog.create('column')));
                                  _commitChange();
                                }
                              : null,
                          onRemoveColumn: sel != null && sel.type == 'columns' && sel.children.length > 1
                              ? () {
                                  setState(() => sel.children.removeLast());
                                  _commitChange();
                                }
                              : null,
                          onReverseColumns: sel != null && sel.type == 'columns' && sel.children.length > 1
                              ? () {
                                  setState(() => sel.children = sel.children.reversed.toList());
                                  _commitChange();
                                }
                              : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),

            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBar(PcTheme t) {
    final crumbs = _breadcrumbPath();
    final count = _countComps(_currentPage.doc);
    return Container(
      height: 28,
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          final row = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => setState(() => _selectedId = null),
                  child: Text(
                    _currentPage.name,
                    style: TextStyle(fontSize: 11.5, color: crumbs.isEmpty ? t.accent : t.muted),
                  ),
                ),
                for (var i = 0; i < crumbs.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Text('›', style: TextStyle(fontSize: 12, color: t.muted)),
                  ),
                  GestureDetector(
                    onTap: () => setState(() => _selectedId = crumbs[i].id),
                    child: Text(
                      Catalog.labelOf(crumbs[i].type),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: i == crumbs.length - 1 ? t.accent : t.muted,
                        fontWeight: i == crumbs.length - 1 ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ],
                if (wide) const Spacer() else const SizedBox(width: 16),
                Text(
                  '共 $count 个组件 · 双击文字/列表/表格可原地编辑',
                  style: TextStyle(fontSize: 11, color: t.muted),
                ),

                const SizedBox(width: 4),
                InkWell(
                  onTap: () => setState(() => _showGuides = !_showGuides),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      '辅助线',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: _showGuides ? t.accent : t.muted,
                        fontWeight: _showGuides ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => setState(() => _zoom = (_zoom - 0.1).clamp(0.5, 1.3)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    child: Text('−', style: TextStyle(fontSize: 13, color: t.muted)),
                  ),
                ),
                InkWell(
                  onTap: () => setState(() => _zoom = 1.0),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text('${(_zoom * 100).round()}%', style: TextStyle(fontSize: 11.5, color: t.text)),
                  ),
                ),
                InkWell(
                  onTap: () => setState(() => _zoom = (_zoom + 0.1).clamp(0.5, 1.3)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    child: Text('+', style: TextStyle(fontSize: 13, color: t.muted)),
                  ),
                ),
              ],
            ),
          );
          if (wide) return row;
          return SingleChildScrollView(scrollDirection: Axis.horizontal, child: row);
        },
      ),
    );
  }

  Widget _buildTopBar(PcTheme t) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1120;
          final row = Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.asset(
              'assets/app_icon.png',
              width: 24,
              height: 24,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                color: t.accent,
                child: Text('P', style: TextStyle(color: t.onAccent, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text('PageCraft', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.text)),
          const SizedBox(width: 10),
          SizedBox(
            width: 135,
            child: PcInput(
              theme: t,
              value: _project.name,
              onChanged: (v) {
                setState(() => _project.name = v);
                _scheduleSave();
                _nameHistoryTimer?.cancel();
                _nameHistoryTimer = Timer(const Duration(milliseconds: 600), _pushHistory);
              },
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(message: '撤销 (Ctrl+Z)', child: PcButton(text: '撤销', theme: t, onPressed: _histIdx > 0 ? _undo : null)),
          const SizedBox(width: 4),
          Tooltip(message: '重做 (Ctrl+Y)', child: PcButton(text: '重做', theme: t, onPressed: _histIdx < _history.length - 1 ? _redo : null)),
          const SizedBox(width: 6),
          Tooltip(message: '保存 (Ctrl+S)', child: PcButton(text: '保存', theme: t, onPressed: () => _saveNow(notify: true))),
          if (wide) const Spacer() else const SizedBox(width: 14),
          PcSegmented(
            theme: t,
            items: const ['桌面', '平板', '手机'],
            index: _deviceIdx,
            onChanged: (i) => setState(() => _deviceIdx = i),
          ),
          if (wide) const Spacer() else const SizedBox(width: 14),
          PcButton(text: '新建', theme: t, onPressed: _addPage),
          const SizedBox(width: 5),
          PcButton(text: '导入', theme: t, onPressed: _importJson),
          const SizedBox(width: 5),
          PcButton(text: '导出HTML', theme: t, onPressed: _exportHtml),
          const SizedBox(width: 5),
          PcButton(text: '导出ZIP', theme: t, onPressed: _exportZip),
          const SizedBox(width: 5),
          PcButton(text: '清空', theme: t, onPressed: _clearCurrentPage),
          const SizedBox(width: 5),
          PcButton(
            text: t.isDark ? '浅色' : '深色',
            theme: t,
            onPressed: () => _setTheme(
              PcTheme.fromSeed(
                brightness: t.isDark ? Brightness.light : Brightness.dark,
                seedKey: t.seedKey,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Tooltip(message: '预览 (Ctrl+P)', child: PcButton(text: '预览', theme: t, primary: true, onPressed: _openPreview)),
          const SizedBox(width: 5),
          PopupMenuButton<String>(
            tooltip: '更多操作',
            color: t.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: t.border),
            ),
            onSelected: (act) {
              switch (act) {
                case 'new_proj':
                  _newProject();
                  break;
                case 'demo_proj':
                  _resetDemoProject();
                  break;
                case 'open_proj':
                  _importJson();
                  break;
                case 'restore_bak':
                  _restoreFromBackup();
                  break;
                case 'import_page':
                  _importSinglePageJson();
                  break;
                case 'export_page_json':
                  _exportCurrentPageJson();
                  break;
                case 'export_json':
                  _exportJson();
                  break;
                case 'export_html':
                  _exportHtml();
                  break;
                case 'copy_html':
                  _copyPageHtml();
                  break;
                case 'export_zip':
                  _exportZip();
                  break;
                case 'export_folder':
                  _exportFolder();
                  break;
                case 'undo':
                  _undo();
                  break;
                case 'redo':
                  _redo();
                  break;
                case 'dup':
                  if (_selectedId != null) _duplicateComp(_selectedId!);
                  break;
                case 'del':
                  if (_selectedId != null) _deleteComp(_selectedId!);
                  break;
                case 'unlock_all':
                  setState(() => _unlockAll(_currentPage.doc));
                  _commitChange();
                  _showToast('已解锁当前页全部组件');
                  break;
                case 'unhide_all':
                  setState(() => _unhideAll(_currentPage.doc));
                  _commitChange();
                  _showToast('已显示当前页全部隐藏组件');
                  break;
                case 'clear':
                  _clearCurrentPage();
                  break;
                case 'new_page':
                  _addPage();
                  break;
                case 'dup_page':
                  _duplicatePage(_currentPage);
                  break;
                case 'rename_page':
                  _renamePageDialog(_currentPage);
                  break;
                case 'del_page':
                  final idx = _project.pages.indexWhere((p) => p.id == _currentPage.id);
                  if (idx >= 0) _deletePage(idx);
                  break;
                case 'dark':
                  _setTheme(PcTheme.fromSeed(brightness: Brightness.dark, seedKey: t.seedKey));
                  break;
                case 'light':
                  _setTheme(PcTheme.fromSeed(brightness: Brightness.light, seedKey: t.seedKey));
                  break;
                case 'seed_indigo':
                case 'seed_amber':
                case 'seed_teal':
                case 'seed_rose':
                  _setTheme(PcTheme.fromSeed(brightness: t.brightness, seedKey: act.substring(5)));
                  break;
                case 'apply_md3_page':
                  _applyMaterial3ToCurrentPage();
                  break;
                case 'audit':
                  _showAuditDialog();
                  break;
                case 'shortcuts':
                  _showShortcutsDialog();
                  break;
                case 'about':
                  _showAboutDialog();
                  break;
              }
            },
            itemBuilder: (_) => [
              _topMenuItem('new_proj', '新建空白项目', t),
              _topMenuItem('demo_proj', '恢复默认示例项目', t),
              _topMenuItem('open_proj', '打开项目 (JSON)…', t),
              if (_hasBackupFile) _topMenuItem('restore_bak', '从备份恢复存档…', t),
              _topMenuItem('export_json', '导出 JSON…', t),
              _topMenuItem('import_page', '导入单页 (JSON)…', t),
              _topMenuItem('export_page_json', '导出当前页 JSON…', t),
              _topMenuItem('export_html', '导出当前页面 HTML…', t),
              _topMenuItem('copy_html', '复制当前页 HTML 代码', t),
              _topMenuItem('export_zip', '导出整个项目 (ZIP)…', t),
              _topMenuItem('export_folder', '导出静态网站到文件夹…', t),
              const PopupMenuDivider(height: 8),
              _topMenuItem('undo', '撤销 (Ctrl+Z)', t),
              _topMenuItem('redo', '重做 (Ctrl+Y)', t),
              if (_selectedId != null) ...[
                _topMenuItem('dup', '复制组件 (Ctrl+D)', t),
                _topMenuItem('del', '删除组件 (Delete)', t, danger: true),
              ],
              if (_countHidden(_currentPage.doc) > 0)
                _topMenuItem('unhide_all', '显示全部隐藏组件 (${_countHidden(_currentPage.doc)})', t),
              if (_countLocked(_currentPage.doc) > 0)
                _topMenuItem('unlock_all', '解锁全部锁定组件 (${_countLocked(_currentPage.doc)})', t),
              _topMenuItem('clear', '清空当前页', t, danger: true),
              const PopupMenuDivider(height: 8),
              _topMenuItem('new_page', '新建页面', t),
              _topMenuItem('dup_page', '复制当前页', t),
              _topMenuItem('rename_page', '重命名当前页…', t),
              if (_project.pages.length > 1) _topMenuItem('del_page', '删除当前页', t, danger: true),
              const PopupMenuDivider(height: 8),
              _topMenuItem('dark', '深色主题', t),
              _topMenuItem('light', '浅色主题', t),
              for (final entry in PcTheme.seedPresets.entries)
                _topMenuItem(
                  'seed_${entry.key}',
                  '${t.seedKey == entry.key ? '✓ ' : '   '}配色：${entry.value.label}',
                  t,
                ),
              _topMenuItem('apply_md3_page', '套用 Material 3 风格到当前页', t),
              const PopupMenuDivider(height: 8),
              _topMenuItem('audit', '项目统计与检查', t),
              _topMenuItem('shortcuts', '快捷键一览', t),
              _topMenuItem('about', '关于 PageCraft', t),
            ],
            child: Container(
              height: 30,
              width: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: t.panel2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border),
              ),
              child: Text('☰', style: TextStyle(fontSize: 13, color: t.text)),
            ),
          ),
              ],
            ),
          );
          if (wide) return row;
          return SingleChildScrollView(scrollDirection: Axis.horizontal, child: row);
        },
      ),
    );
  }

  PopupMenuItem<String> _topMenuItem(String value, String label, PcTheme t, {bool danger = false}) {
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      child: Text(label, style: TextStyle(fontSize: 12.5, color: danger ? t.danger : t.text)),
    );
  }

  Widget _buildLeftPanel(PcTheme t, {double width = 260}) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(right: BorderSide(color: t.border)),
      ),
      child: Column(
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.border))),
            child: Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: PcButton(
                      text: const ['组件', '页面', '图层'][i],
                      theme: t,
                      active: _leftTab == i,
                      height: 28,
                      onPressed: () => setState(() => _leftTab = i),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _leftTab == 0
                ? _buildPaletteTab(t)
                : (_leftTab == 1 ? _buildPagesTab(t) : _buildLayersTab(t)),
          ),
        ],
      ),
    );
  }

  Widget _buildPaletteTab(PcTheme t) {
    final q = _paletteQuery.trim().toLowerCase();
    final visibleTypes = Catalog.types
        .where((e) => e.key != 'column')
        .where((e) => q.isEmpty || e.label.contains(q) || e.key.contains(q))
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
          child: Row(
            children: [
              Expanded(
                child: PcInput(
                  theme: t,
                  value: _paletteQuery,
                  hint: '搜索组件…',
                  onChanged: (v) => setState(() => _paletteQuery = v),
                ),
              ),
              if (_paletteQuery.isNotEmpty) ...[
                const SizedBox(width: 4),
                PcButton(
                  text: '✕',
                  theme: t,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () => setState(() => _paletteQuery = ''),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(10),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.1,
            ),
            itemCount: visibleTypes.length,
            itemBuilder: (_, idx) {
              final td = visibleTypes[idx];
              final card = Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: t.panel2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.border),
                ),
                child: Row(
                  children: [
                    Icon(td.icon, size: 16, color: t.accent),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        td.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: t.text),
                      ),
                    ),
                  ],
                ),
              );

              return Draggable<DragPayload>(
                data: DragPayload.fromPalette(td.key),
                feedback: Material(
                  color: Colors.transparent,
                  child: SizedBox(width: 120, height: 42, child: card),
                ),
                child: InkWell(
                  onTap: () => _insertComponent(td.key),
                  borderRadius: BorderRadius.circular(12),
                  child: card,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPagesTab(PcTheme t) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '当前页：${_currentPage.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.text),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: PcButton(text: '新建页面', theme: t, primary: true, onPressed: _addPage)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: PopupMenuButton<String>(
                      tooltip: '从模板新建',
                      color: t.panel,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: t.border),
                      ),
                      onSelected: _addTemplatePage,
                      itemBuilder: (_) => [
                        _topMenuItem('material', 'Material 3 展示页模板', t),
                        _topMenuItem('product', '产品介绍页模板', t),
                        _topMenuItem('contact', '联系表单页模板', t),
                        _topMenuItem('portfolio', '个人主页模板', t),
                        _topMenuItem('login', '登录卡片页模板', t),
                      ],
                      child: Container(
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: t.panel2,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: t.border),
                        ),
                        child: Text('页面模板', style: TextStyle(fontSize: 12.5, color: t.text)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: PcButton(text: '重命名', theme: t, onPressed: () => _renamePageDialog(_currentPage))),
                  const SizedBox(width: 6),
                  Expanded(
                    child: PcButton(
                      text: '删除',
                      theme: t,
                      onPressed: _project.pages.length > 1
                          ? () {
                              final idx = _project.pages.indexWhere((p) => p.id == _currentPage.id);
                              if (idx >= 0) _deletePage(idx);
                            }
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: _project.pages.length,
            itemBuilder: (_, idx) {
              final pg = _project.pages[idx];
              final active = pg.id == _currentPage.id;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: active ? t.primaryContainer : t.panel2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: active ? t.accent : t.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _project.currentPageId = pg.id;
                            _selectedId = null;
                            _collapsedLayers.clear();
                          });
                          _scheduleSave();
                        },
                        child: Text(
                          pg.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: active ? t.onPrimaryContainer : t.text,
                            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                    if (idx > 0) ...[
                      Tooltip(
                        message: '上移页面',
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              final item = _project.pages.removeAt(idx);
                              _project.pages.insert(idx - 1, item);
                            });
                            _commitChange();
                          },
                          child: Icon(Icons.arrow_upward_rounded, size: 13.5, color: t.muted),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: '设为首页 (导出为 index.html)',
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              final item = _project.pages.removeAt(idx);
                              _project.pages.insert(0, item);
                              _project.currentPageId = item.id;
                            });
                            _commitChange();
                            _showToast('已将「${pg.name}」设为首页');
                          },
                          child: Icon(Icons.home_outlined, size: 15, color: t.muted),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (idx < _project.pages.length - 1) ...[
                      Tooltip(
                        message: '下移页面',
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              final item = _project.pages.removeAt(idx);
                              _project.pages.insert(idx + 1, item);
                            });
                            _commitChange();
                          },
                          child: Icon(Icons.arrow_downward_rounded, size: 13.5, color: t.muted),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Tooltip(
                      message: '复制页面',
                      child: InkWell(
                        onTap: () => _duplicatePage(pg),
                        child: Icon(Icons.content_copy_rounded, size: 13.5, color: t.muted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => _renamePageDialog(pg),
                      child: Icon(Icons.edit_outlined, size: 14, color: t.muted),
                    ),
                    if (_project.pages.length > 1) ...[
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => _deletePage(idx),
                        child: Icon(Icons.delete_outline_rounded, size: 15, color: t.danger),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _sendCompToPageDialog(String compId) async {
    final comp = _currentPage.doc.find(compId);
    if (comp == null || comp.type == 'page') return;
    final others = _project.pages.where((p) => p.id != _currentPage.id).toList();
    if (others.isEmpty) {
      _showToast('当前只有 1 个页面，请先新建其他页面');
      return;
    }
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final t = _theme;
    final target = await showDialog<PageModel>(
      context: ctx,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: t.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: t.border),
        ),
        title: Text('复制到其他页面', style: TextStyle(fontSize: 14, color: t.text)),
        content: SizedBox(
          width: 260,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final pg in others)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: PcButton(
                    text: pg.name,
                    theme: t,
                    onPressed: () => Navigator.pop(dlgCtx, pg),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlgCtx), child: Text('取消', style: TextStyle(color: t.muted))),
        ],
      ),
    );
    if (target != null && mounted) {
      setState(() {
        target.doc.children.add(comp.deepCopy());
      });
      _commitChange();
      _showToast('已复制到「${target.name}」');
    }
  }

  Future<void> _renamePageDialog(PageModel pg) async {
    final ctx = _navKey.currentContext;
    if (ctx == null) return;
    final t = _theme;
    var val = pg.name;
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: t.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: t.border),
        ),
        title: Text('重命名页面', style: TextStyle(fontSize: 14, color: t.text)),
        content: PcInput(theme: t, value: val, onChanged: (s) => val = s),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlgCtx, false), child: Text('取消', style: TextStyle(color: t.muted))),
          TextButton(onPressed: () => Navigator.pop(dlgCtx, true), child: Text('确定', style: TextStyle(color: t.accent))),
        ],
      ),
    );
    if (ok == true && val.trim().isNotEmpty && mounted) {
      setState(() => pg.name = val.trim());
      _commitChange();
    }
  }

  Widget _buildLayersTab(PcTheme t) {
    final q = _layerQuery.trim().toLowerCase();
    String nodePreview(Comp node) => node.s('text').isNotEmpty
        ? node.s('text')
        : (node.s('logo').isNotEmpty ? node.s('logo') : node.s('placeholder'));

    bool matchesFilter(Comp node) {
      if (q.isEmpty) return true;
      final lbl = Catalog.labelOf(node.type).toLowerCase();
      final key = node.type.toLowerCase();
      final prev = nodePreview(node).toLowerCase();
      if (lbl.contains(q) || key.contains(q) || prev.contains(q)) return true;
      return node.children.any(matchesFilter);
    }

    final items = <Widget>[];
    void walk(Comp node, int depth) {
      if (!matchesFilter(node)) return;
      final active = _selectedId == node.id;
      final preview = nodePreview(node);
      items.add(
        GestureDetector(
          onTap: () => setState(() => _selectedId = node.id),
          onSecondaryTapDown: (d) {
            setState(() => _selectedId = node.id);
            final ctx = _navKey.currentContext;
            if (ctx == null) return;
            showMenu<String>(
              context: ctx,
              position: RelativeRect.fromLTRB(
                d.globalPosition.dx,
                d.globalPosition.dy,
                d.globalPosition.dx + 1,
                d.globalPosition.dy + 1,
              ),
              color: t.panel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: t.border),
              ),
              items: [
                _topMenuItem('up', '上移一层 (Ctrl+↑)', t),
                _topMenuItem('down', '下移一层 (Ctrl+↓)', t),
                _topMenuItem('top', '移至顶部', t),
                _topMenuItem('bottom', '移至底部', t),
                _topMenuItem('dup', '复制组件 (Ctrl+D)', t),
                _topMenuItem('copy', '复制到剪贴板 (Ctrl+C)', t),
                _topMenuItem('toggle_hide', node.p['hidden'] == true ? '取消隐藏' : '隐藏组件', t),
                _topMenuItem('toggle_lock', node.p['locked'] == true ? '解锁组件' : '锁定组件', t),
                const PopupMenuDivider(height: 8),
                _topMenuItem('delete', '删除组件 (Delete)', t, danger: true),
              ],
            ).then((act) {
              if (act != null) _handleContextAction(act, node.id);
            });
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 3),
            padding: EdgeInsets.only(left: 8.0 + depth * 14.0, right: 8, top: 6, bottom: 6),
            decoration: BoxDecoration(
              color: active ? t.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: active ? t.accent : Colors.transparent),
            ),
            child: Row(
              children: [
                if (node.children.isNotEmpty)
                  GestureDetector(
                    onTap: () => setState(() {
                      if (_collapsedLayers.contains(node.id)) {
                        _collapsedLayers.remove(node.id);
                      } else {
                        _collapsedLayers.add(node.id);
                      }
                    }),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        _collapsedLayers.contains(node.id)
                            ? Icons.keyboard_arrow_right_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 15,
                        color: t.muted,
                      ),
                    ),
                  ),
                Icon(Catalog.iconOf(node.type), size: 14, color: active ? t.accent : t.muted),
                const SizedBox(width: 6),
                Text(
                  '${Catalog.labelOf(node.type)}${node.p['hidden'] == true ? '(隐藏)' : ''}${node.p['locked'] == true ? ' 🔒' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: node.p['hidden'] == true ? t.muted : (active ? t.accent : t.text),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (preview.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: t.muted),
                    ),
                  ),
                ] else
                  const Spacer(),
                if (active) ...[
                  InkWell(
                    onTap: () => _moveLayer(node.id, -1),
                    child: Icon(Icons.arrow_upward_rounded, size: 13, color: t.muted),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => _moveLayer(node.id, 1),
                    child: Icon(Icons.arrow_downward_rounded, size: 13, color: t.muted),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () => _deleteComp(node.id),
                    child: Icon(Icons.close_rounded, size: 14, color: t.danger),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      if (q.isNotEmpty || !_collapsedLayers.contains(node.id)) {
        for (final ch in node.children) {
          walk(ch, depth + 1);
        }
      }
    }

    for (final ch in _currentPage.doc.children) {
      walk(ch, 0);
    }

    void collectContainers(Comp node, List<String> ids) {
      if (node.children.isNotEmpty) ids.add(node.id);
      for (final ch in node.children) {
        collectContainers(ch, ids);
      }
    }

    final containerIds = <String>[];
    for (final ch in _currentPage.doc.children) {
      collectContainers(ch, containerIds);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
          child: Row(
            children: [
              Expanded(
                child: PcInput(
                  theme: t,
                  value: _layerQuery,
                  hint: '搜索图层…',
                  onChanged: (v) => setState(() => _layerQuery = v),
                ),
              ),
              if (_layerQuery.isNotEmpty) ...[
                const SizedBox(width: 4),
                PcButton(
                  text: '✕',
                  theme: t,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: () => setState(() => _layerQuery = ''),
                ),
              ],
            ],
          ),
        ),
        if (containerIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
            child: Row(
              children: [
                Expanded(
                  child: PcButton(
                    text: '全部展开',
                    theme: t,
                    height: 26,
                    onPressed: _collapsedLayers.any(containerIds.contains)
                        ? () => setState(() => _collapsedLayers.clear())
                        : null,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: PcButton(
                    text: '全部折叠',
                    theme: t,
                    height: 26,
                    onPressed: () => setState(() => _collapsedLayers.addAll(containerIds)),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text('当前页暂无组件', style: TextStyle(fontSize: 12.5, color: t.muted)),
                )
              : ListView(
                  padding: const EdgeInsets.all(8),
                  children: items,
                ),
        ),
      ],
    );
  }
}

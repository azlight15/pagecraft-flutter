# PageCraft · Flutter 桌面版

基于 Dart / Flutter（适配 Flutter 3.50+ `material_ui`）构建的可视化网页搭建器，与 C# / Web 版 JSON v3 存档完全互通。

## 快速运行（Windows / IntelliJ IDEA）

1. 将项目解压到纯英文路径（例如 `C:\dev\pagecraft-flutter`），避免中文或 OneDrive 同步路径导致 CMake 编译失败。
2. 确保系统已开启 **开发人员模式**（`start ms-settings:developers`），并安装了 Visual Studio **使用 C++ 的桌面开发**（MSVC v143 + CMake + Windows SDK）。
3. 在终端执行：

```powershell
flutter create --platforms=windows .
flutter pub get
flutter run -d windows
```

## 核心特性

- **16 种可视化组件（外加分栏内部列）**：标题、段落、图片、按钮、输入框、文本域、下拉框、分栏、卡片、分组、分割线、间距、列表、表格、视频、导航栏。
- **所见即所得交互**：左侧拖拽或点击插入、画布实时拖拽排序与落点指示、双击文字/列表项/表格单元格原地编辑、`Esc` 取消。
- **多页面与响应式**：桌面 / 平板（768px） / 手机（390px）切换预览，手机端分栏自动纵向堆叠；支持一键设为首页、页面模板与导航栏自动跳转。
- **完整导出与存档**：支持自动保存与损坏存档备份恢复，支持 JSON v3 导入/导出、单页 HTML（自动内联本地图片）与整站 ZIP（自动打包本地资源），导出后可直接定位文件所在目录。
- **桌面快捷键**：`Ctrl+Z/Y`（撤销/重做）、`Ctrl+S`（保存）、`Ctrl+Shift+S`（导出 JSON）、`Ctrl+C/V/D`（跨窗口复制/粘贴/复刻）、`Ctrl+↑/↓`（调整层级）、`Ctrl+±/0`（缩放）、`Ctrl+P / F5`（预览）、`Delete`（删除）。

## 字体与版权声明

本项目界面使用了 **MiSans** 字体（版权所有：小米科技有限责任公司 Xiaomi Inc.），依据《[MiSans 字体知识产权许可协议](https://hyperos.mi.com/font-download/MiSans%E5%AD%97%E4%BD%93%E7%9F%A5%E8%AF%86%E4%BA%A7%E6%9D%83%E8%AE%B8%E5%8F%AF%E5%8D%8F%E8%AE%AE.pdf)》授权使用（详情见根目录 `NOTICE`）。

- 为遵守许可协议中「不得单独重新分发字体原文件」的要求，`.gitignore` 已忽略 `assets/fonts/*.ttf`。
- 从 Git 仓库克隆后首次本地构建时，请前往 [小米 MiSans 官网](https://hyperos.mi.com/font/zh/download/) 下载字体，并将 `MiSans-Regular.ttf` 与 `MiSans-Bold.ttf` 放入 `assets/fonts/` 目录。

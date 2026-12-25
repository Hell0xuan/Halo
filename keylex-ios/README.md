# Keylex

原生 Swift + SwiftUI iOS 闪卡学习 App（iOS 16+，Bundle ID：`com.keylex.app`）。

## 主要功能

- **闪卡学习**：大卡片 3D 点按翻转（正面英文 + 音标/朗读位，背面词性释义、谐音/助记、例句及翻译），左右滑标记认识 / 不认识，进度条与撤销；标记不认识的词会重新插回当前复习队列循环出现。
- **内置词库**：打包 285 个工作高频词条（`Keylex/Resources/words.json`），支持在词卡背面或详情页补充并持久化自定义谐音助记。
- **导入词库**：支持 iOS 文件选择器导入 `.xlsx` / `.csv` / `.tsv` / `.txt` / `.json`（纯 Swift 原生解析 xlsx，自动识别 UTF-8 / UTF-16 / GB18030，兼容英中两列或多列），也支持粘贴文本导入为独立词库并随时切换。
- **在线发音**：优先调用有道 `dictvoice` 在线音频并本地缓存，失败自动回退 iOS `AVSpeechSynthesizer` 本地语音，美音 / 英音一键切换。
- **词库检索与持久化**：词库列表、关键词搜索、状态筛选、每日练习统计与连续天数；所有词库与学习记录以原子写入方式保存在本地 `Application Support/Keylex/`。
- **界面规范**：严格遵循 [Xuan.md](Xuan.md) 审美体系，一套骨架兼容浅色（冷灰白 `#EEF2F7` + 纯白卡片 + 单一蓝色 `#2563EB`）与深色（纯黑 `#000000` + 深灰卡片 + `#3B82F6`），适配刘海屏 / 灵动岛与手势。

## 构建方式

### 方式一：GitHub Actions 无签名打包 IPA（推荐）

推送代码到 `main` / `master` 分支，或在 GitHub 仓库的 **Actions** 页面手动触发 `Build Unsigned IPA`：

- Runner：`macos-15`
- 自动安装并运行 `xcodegen generate --spec project.yml`
- 执行无签名 Release 构建（`CODE_SIGNING_ALLOWED=NO`）
- 校验 `Keylex.app/words.json` 后按 `Payload/Keylex.app` 打包为 `Keylex-unsigned.ipa` 并上传 Artifact（可用 TrollStore / AltStore / Sideloadly 等工具自签安装）。

### 方式二：本地 macOS + Xcode

```bash
brew install xcodegen
xcodegen generate --spec project.yml
open Keylex.xcodeproj
```

打开后在 Xcode 中选择开发团队（Signing & Capabilities）即可真机运行，或选择模拟器运行。


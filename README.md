# PressureWatch（压力表）

一个仿 StressWatch 的原生压力监测 App 工程，包含 **iOS App + Apple Watch App + 表盘小组件** 三个 target。当前使用模拟数据，可完整体验四档压力、趋势图、习惯追踪和 Table 提醒逻辑。

## 目录结构

```
PressureWatch/
├── project.yml                  # XcodeGen 工程定义（三个 target）
├── setup.sh                     # 一键生成 .xcodeproj 并打开
├── verify.py                    # 静态检查脚本（括号平衡 / 覆盖完整性）
├── Shared/                      # iOS 与 Watch 共享代码
│   ├── Models/
│   │   ├── StressLevel.swift       四档压力等级、颜色、文案
│   │   ├── StressSample.swift      采样点、个人基线、结果模型
│   │   └── HabitEntry.swift        习惯类型与记录
│   ├── Engine/
│   │   ├── StressEngine.swift      压力算法（HRV + 静息心率 + 个人基线）
│   │   └── MockDataProvider.swift  模拟数据（带昼夜节律 / 工作日效应）
│   ├── Theme/
│   │   └── AppTheme.swift          跨平台主题色
│   └── Views/
│       └── StressBubble.swift      压力泡泡形象（三端共享）
├── iOS/
│   ├── PressureWatchApp.swift      @main 入口
│   ├── ContentView.swift           三个 Tab 导航
│   ├── ViewModels/
│   │   └── StressViewModel.swift   数据加载、趋势聚合、习惯统计
│   └── Views/
│       ├── DashboardView.swift     仪表盘（泡泡 + 分数环 + 指标卡 + 习惯）
│       ├── TrendsView.swift        趋势页（Swift Charts 压力/HRV 曲线）
│       ├── HabitsView.swift        习惯页（7 日柱状图 + 进度）
│       └── Components/
│           └── StressGauge.swift   环形压力仪表
├── Watch/
│   ├── PressureWatchWatchApp.swift Watch @main 入口
│   ├── WatchViewModel.swift        Watch 数据 + 过载震动提醒
│   └── WatchContentView.swift      Watch 主界面
└── WatchWidget/
    ├── PressureWatchWidget.swift   WidgetKit 入口 + 时间线 Provider
    └── WidgetViews.swift           圆形/矩形/角标三种表盘复杂功能
```

## 快速开始（需要 Mac + Xcode）

```bash
cd PressureWatch
bash setup.sh
```

脚本会检查/安装 XcodeGen，生成 `PressureWatch.xcodeproj` 并打开。或者手动：

```bash
brew install xcodegen
xcodegen generate
open PressureWatch.xcodeproj
```

在 Xcode 里：

1. 选 **PressureWatch** scheme → 选 iPhone 模拟器 → Run，查看 iOS 端。
2. 选 **PressureWatchWatch** scheme → 选 Apple Watch 模拟器（或配对的真机）→ Run，查看 Watch 端。
3. 表盘小组件：Watch 表盘长按 → 编辑 → 添加「压力表」复杂功能。

> 真机运行需要在 Signing & Capabilities 里选自己的 Team。Bundle ID 前缀 `com.example.pressurewatch` 可自行替换。

## 压力算法说明

`StressEngine` 的核心逻辑（`Shared/Engine/StressEngine.swift`）：

1. 用历史样本建立**个人基线**：HRV 均值/标准差、静息心率均值/标准差。
2. 计算当前读数相对基线的 z 分数：
   - HRV 低于基线 → 压力方向偏离（HRV 越低压力越大）
   - 静息心率高于基线 → 压力方向偏离
3. 加权综合：`combined = 0.6 × hrvZ + 0.4 × hrZ`
4. 映射为 0-100 分：`score = clamp(50 + combined × 18, 0, 100)`
5. 按分数划分四档：<30 优秀、<55 正常、<78 注意压力、≥78 过载。

这与 StressWatch 公开的「基于 HRV 与静息心率、按个人历史基线个性化解读」思路一致。

## 把模拟数据换成真实 HealthKit

1. 在 `project.yml` 两个 app target 里打开 HealthKit capability（或 Xcode 里手动加）。
2. 新增 `Shared/Engine/HealthKitDataProvider.swift`，用 `HKHealthStore` 请求 `HKQuantityTypeIdentifier.hrv` 和 `.restingHeartRate` 授权，读取样本。
3. 把读到的 `(Date, hrv, restingHR)` 三元组传给 `StressEngine.evaluateAll(...)`，得到 `[StressSample]`。
4. 在 `StressViewModel.load()` 和 `WatchViewModel.load()` 里把 `MockDataProvider` 换成新的 provider。

界面层无需改动——所有视图只依赖 `StressSample` / `StressResult`，与数据源解耦。

## 模拟数据说明

`MockDataProvider` 生成的数据带三种真实感特征：

- **昼夜节律**：凌晨 HRV 高（恢复好），白天逐渐降低。
- **工作日效应**：工作日 9:00-19:00 压力偏高。
- **随机事件**：约 5% 概率出现加班夜式的高压力读数。

每次 `load()` 都重新生成，所以刷新会看到不同的数据分布。

## 在 Windows 上开发 / 编译（无需本地 Mac）

Xcode 只能在 macOS 上运行，但那台 Mac 不必在你桌上。本项目已内置 GitHub Actions 工作流：

`.github/workflows/build.yml` —— 把本目录作为仓库根目录推到 GitHub，每次 push / PR 会自动在 macOS runner 上用 XcodeGen 生成工程并编译 iOS + Watch 两个 scheme（模拟器目标、免签名）。公开仓库免费，私有仓库每月含免费分钟数。这样你在 Windows 上改代码、push 后几分钟就能看到真实的编译结果，不用买 Mac。

其他常见路径对比：

| 方案 | 成本 | 适合 |
|------|------|------|
| GitHub Actions 云编译 | 公开仓库免费 | 验证编译、自动打包，日常首选 |
| 租云端 Mac（按天/月） | 约 $14/天、$85/月起 | 需要完整 Xcode 交互、模拟器调试 |
| Codemagic / Bitrise / EAS | 有免费额度 | Flutter/RN 项目一键出 IPA |
| Xcode Cloud | 开发者会员含 25 小时/月 | 已入 Apple 开发者、要和 TestFlight 打通 |
| 买 Mac mini | $899 起 | 长期重度开发，最省心 |
| 虚拟机装 macOS（黑苹果） | 免费但违反 EULA、不稳定 | 仅折腾学习，不建议生产 |

注意：真机调试和上架 App Store 仍需加入 Apple Developer Program（$99/年）；签名证书可在云端的 App Store Connect API 里配置，无需本地钥匙串。

## 产出 IPA（自己签名安装）

`.github/workflows/build-ipa.yml` 专门产出一个**未签名 IPA**，你下载后用工具换成自己的 Apple ID 签名装到手机上。无需付费开发者账号。

配套 `project-ipa.yml` 是独立的 iOS 工程定义（不含 Watch App / Widget 依赖），保证侧载包干净、构建稳定。

步骤：

1. 把本目录作为仓库推到 GitHub。
2. 触发构建（二选一）：
   - 在仓库 Actions 页手动点 **Run workflow**；
   - 或打 tag：`git tag v1.0 && git push --tags`。
3. 构建结束后，在该次 Run 页面底部 **Artifacts** 下载 `PressureWatch-unsigned-ipa`（zip 包，解压得到 `PressureWatch.ipa`），保留 90 天。
4. 自己签名安装（任选其一）：
   - **Sideloadly**（Windows 可用，推荐）：连上 iPhone，选 IPA，填 Apple ID，点 Start；免费账号每 7 天需重签。
   - **AltStore**：在 PC 上装 AltServer，通过邮件插件把 AltStore 装进手机，再用它安装 IPA。
   - **爱思助手 / 其他工具**：用「签名安装」功能导入 IPA 和证书。
5. 首次安装需在 iPhone「设置 → 通用 → VPN与设备管理」里信任你的开发者证书。

> Bundle ID 默认是 `com.example.pressurewatch`。若你重签时工具要求固定 ID 或多开，可在 `project-ipa.yml` 里改 `PRODUCT_BUNDLE_IDENTIFIER` 后重新构建。

## 检查

在任意平台运行静态检查：

```bash
python3 verify.py
```

检查所有 Swift 文件的括号平衡、文件大小与工程配置覆盖完整性。

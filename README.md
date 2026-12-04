# PressureWatch（压力表）

一个仿 StressWatch 的原生压力监测 App：**iOS App + Apple Watch App + iOS 桌面小组件 + 表盘复杂功能**。默认读取 iPhone / Apple Watch 的**真实健康数据**（HealthKit），数据不足时自动降级为演示数据。所有健康数据仅在本机处理，不上传服务器。

## 功能一览

| 模块 | 说明 |
|------|------|
| **真实健康数据** | 通过 HealthKit 读取 HRV、静息心率、心率、血氧、步数、活动能量、体重、睡眠分期、呼吸频率、正念时长；授权后自动接管，无需改代码 |
| **四档压力** | 压力泡泡（呼吸动画 + 变色）+ 环形分数仪 + z 分数洞察，优秀/正常/注意/过载 |
| **趋势分析** | 日/周/月/年压力曲线（含未来 3 小时预测虚线）+ HRV 曲线 + 可翻月的压力日历 + 24 小时节律 + 一周分布 + 指标相关性 |
| **压力报告** | 周报 / 月报：评级、与上期对比、最好与最累的一天、睡眠/HRV/步数/习惯达成率，一键渲染成分享海报 |
| **健康页** | 身体年龄评估、8 项核心指标卡、体重趋势、心脏健康、睡眠分期分析 |
| **AI 健康教练** | 本地规则引擎生成 10+ 类个性化洞察（压力/HRV/睡眠/血氧/呼吸/体重/活动/恢复趋势），可分类筛选、加入日程 |
| **习惯追踪** | 睡眠/情绪/喝水/咖啡因/呼吸/晒太阳/步数/运动/症状，7 日柱状图 + 目标进度；情绪支持 emoji 快捷记录 |
| **引导式呼吸** | 箱式呼吸 / 4-7-8 两种节奏，泡泡缩放引导吸-屏-呼，完成后自动记为呼吸练习时长 |
| **多端同步** | App Group 共享压力快照，iOS 桌面小组件（小/中/大 + 锁屏圆形/条形/行内）和 Watch 表盘直接读真实数据 |
| **锁屏实时压力** | Live Activity：锁屏与灵动岛常驻当前压力、HRV、心率与 1 小时预测，无需解锁 |
| **压力预警** | 自定义阈值、每日上限、免打扰时段；达标才推送，高压时建议呼吸练习；每晚 21:00 今日小结 |
| **连续达标** | 日均压力低于设定阈值即算达标，仪表盘显示连续天数 |
| **过载提醒** | Watch 震动提醒（每天最多一次，防打扰），可在设置里开关 |
| **持久化** | 习惯记录、个人资料、目标设置全部持久化，重启不丢 |
| **数据导出** | 一键导出健康数据为 CSV（含 BOM，Excel/WPS 中文不乱码） |
| **个性化设置** | 年龄、身高、性别、步数/喝水目标、HealthKit 授权、提醒开关 |

## 目录结构

```
PressureWatch/
├── project.yml                  # XcodeGen 工程定义（iOS + Watch + iOS Widget + Watch Widget）
├── project-ipa.yml              # 独立 iOS 工程（只产侧载 IPA，不含 Watch）
├── setup.sh                     # 一键生成 .xcodeproj 并打开
├── verify.py                    # 静态检查（括号平衡 / 覆盖完整性 / App Group 一致性）
├── Shared/                      # 四个 target 共享代码
│   ├── Health/
│   │   └── HealthKitStore.swift    HealthKit 真实数据读取 + 三端共享的压力计算
│   ├── Data/
│   │   └── SharedDataStore.swift   App Group 持久化：习惯 / 设置 / 压力快照 / 提醒节流
│   ├── Models/
│   │   ├── StressLevel.swift       四档压力等级、颜色、文案
│   │   ├── StressSample.swift      采样点、个人基线、结果模型
│   │   ├── HabitEntry.swift        习惯类型与记录
│   │   ├── HealthModels.swift      心率/睡眠/健康日/身体年龄/洞察模型
│   │   └── PressureActivityAttributes.swift  Live Activity 数据契约
│   ├── Engine/
│   │   ├── StressEngine.swift      压力算法（HRV + 静息心率 + 个人基线）
│   │   ├── InsightEngine.swift     身体年龄 + AI 洞察规则
│   │   ├── PatternAnalyzer.swift   时段节律 / 相关性 / 连续达标 / 压力预测
│   │   ├── StressReport.swift      周报 / 月报统计与评级
│   │   └── MockDataProvider.swift  演示数据（带昼夜节律 / 工作日效应）
│   ├── Theme/AppTheme.swift        跨平台主题色
│   └── Views/StressBubble.swift    压力泡泡（三端共享）
├── iOS/
│   ├── PressureWatchApp.swift      @main 入口
│   ├── ContentView.swift           五个 Tab 导航（设置收进仪表盘右上角）
│   ├── Info.plist                  HealthKit 隐私描述
│   ├── PressureWatch.entitlements  HealthKit + App Group
│   ├── ViewModels/StressViewModel.swift   数据加载 / 趋势聚合 / 节律预测 / 报告 / 快照写入
│   ├── Services/
│   │   ├── StressAlertCenter.swift  压力预警（阈值/上限/免打扰）+ 每日小结
│   │   └── StressLiveActivity.swift 锁屏实时压力的启停与更新
│   └── Views/
│       ├── DashboardView.swift     仪表盘（含预测、连续达标、报告入口）
│       ├── TrendsView.swift        趋势页 + 可翻月日历 + 节律 + 相关性
│       ├── WeeklyReportView.swift  周报/月报 + 分享海报渲染
│       ├── HealthView.swift        健康页（身体年龄/指标/体重/睡眠）
│       ├── AIInsightsView.swift    AI 健康教练
│       ├── HabitsView.swift        习惯页
│       ├── BreathingView.swift     引导式呼吸练习（箱式 / 4-7-8）
│       ├── SettingsView.swift      设置页
│       ├── DataExporter.swift      CSV 导出
│       └── Components/StressGauge.swift
├── iOSWidget/                   iOS 桌面 + 锁屏小组件 + Live Activity（灵动岛）
├── Watch/                       Watch App（读共享快照 + HealthKit 兜底 + 震动节流）
└── WatchWidget/                 表盘复杂功能（圆形/矩形/角标）
```

## 数据来源与降级逻辑

App 启动时按以下优先级取数，任何一环失败都自动降级，**不会白屏或崩溃**：

1. **真实 HealthKit**：授权后读取 HRV + 静息心率，同一天两者都有才算有效样本，至少 14 天启用真实数据。
2. **演示数据**：未授权或数据量不足时用 `MockDataProvider`（带昼夜节律、工作日效应、随机压力事件），界面角标显示"演示数据 · 授权后自动切换"。
3. **跨端共享**：主 App 把当前压力结果写入 App Group 共享快照；iOS 小组件与 Watch 优先读该快照（真实数据），读不到再各自降级（Watch 还会直读 HealthKit）。

在设置页点「授权读取真实健康数据」即可切换。首次授权需要在真机上进行（模拟器 HealthKit 数据有限）。

## 压力算法

`StressEngine` 与 StressWatch 公开思路一致：

1. 用历史样本建立**个人基线**：HRV 和静息心率的均值 + 标准差。
2. 算当前读数相对基线的 z 分数（HRV 越低、静息心率越高 → 压力越大）。
3. 加权：`combined = 0.6 × hrvZ + 0.4 × hrZ`。
4. 映射：`score = clamp(50 + combined × 18, 0, 100)`。
5. 分档：<30 优秀、<55 正常、<78 注意压力、≥78 过载。

身体年龄参考公开研究，由 HRV、静息心率、睡眠、BMI、血氧综合推算。

## 快速开始（需要 Mac + Xcode）

```bash
cd PressureWatch
bash setup.sh          # 自动装 XcodeGen、生成 .xcodeproj 并打开
# 或手动：brew install xcodegen && xcodegen generate && open PressureWatch.xcodeproj
```

在 Xcode 里选对应 scheme 运行：
- **PressureWatch** → iPhone 模拟器/真机（iOS 主 App，五个 Tab）
- **PressureWatchWatch** → Watch 模拟器/配对真机
- 表盘小组件：Watch 表盘长按 → 编辑 → 添加「压力表」复杂功能
- iOS 桌面小组件：主屏幕编辑 → 添加「压力泡泡」小组件

> 真机运行需在 Signing & Capabilities 里选自己的 Team。App Group ID `group.com.example.pressurewatch` 与 Bundle ID 前缀 `com.example.pressurewatch` 若改，需三处 entitlements 同步改（verify.py 会检查一致性）。

## 在 Windows 上开发 / 编译（无需本地 Mac）

Xcode 只能在 macOS 上跑，但那台 Mac 不必在你桌上。本项目内置 GitHub Actions：

- `.github/workflows/build.yml`：push/PR 自动在 macOS runner 上用 XcodeGen 生成工程并编译 iOS + Watch（模拟器目标、免签名）。
- `.github/workflows/build-ipa.yml`：手动触发或打 tag，产出**未签名 IPA** 供下载自行签名。

其他路径对比：

| 方案 | 成本 | 适合 |
|------|------|------|
| GitHub Actions 云编译 | 公开仓库免费 | 验证编译、自动打包，日常首选 |
| 租云端 Mac（按天/月） | 约 $14/天、$85/月起 | 完整 Xcode 交互、模拟器调试 |
| Codemagic / Bitrise | 有免费额度 | 一键出 IPA |
| Xcode Cloud | 开发者会员含 25h/月 | 已入开发者、打通 TestFlight |
| 买 Mac mini | $899 起 | 长期重度开发 |

## 产出 IPA（自己签名安装）

`project-ipa.yml` 是独立 iOS 工程（不含 Watch/Widget 依赖），`build-ipa.yml` 产出未签名 IPA：

1. 推到 GitHub → Actions 页手动点 **Run workflow**（或 `git tag v1.0 && git push --tags`）。
2. Run 页面底部 **Artifacts** 下载 `PressureWatch-unsigned-ipa`，解压得 `PressureWatch.ipa`。
3. 自己签名安装：
   - **Sideloadly**（Windows 可用，推荐）：连 iPhone → 选 IPA → 填 Apple ID → Start；免费账号 7 天重签。
   - **AltStore** / **爱思助手**：签名安装导入。
4. 装完去「设置 → 通用 → VPN与设备管理」信任证书。

> **关于 App Group 与侧载**：iOS 小组件 / Watch 与主 App 跨进程共享数据依赖 App Group；用免费 Apple ID 侧载时，App Group 通常无法激活，此时共享层自动降级为本 App 沙盒内存储——主 App 功能完全正常，只是小组件 / Watch 读不到主 App 快照（Watch 仍可直读 HealthKit）。要完整体验跨端同步，需用付费开发者账号配置 App Group。

## 检查

```bash
python3 verify.py
```

检查 37 个 Swift 文件的括号平衡、文件大小、工程配置覆盖、App Group 在四个 entitlements 中的一致性。

> 本轮已把原来的付费墙（StoreKit / Pro 门控 / 付费墙页面）整套移除，所有功能直接可用；并补齐 StressWatch Pro 档位里的压力预警、周报分享、时段节律、指标相关性、Live Activity 锁屏实时压力、锁屏小组件。改动后只做了静态检查，**尚未跑云构建**。

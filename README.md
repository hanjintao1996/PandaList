# 熊猫清单 PandaList

一个原生 macOS 待办清单应用，功能参考滴答清单。纯 SwiftUI + AppKit 手写，**无第三方依赖**，数据全部留在本机；唯一的联网动作是启动时拉取国家法定节假日安排（详见下方「节假日数据」）。

![四象限](screenshots/matrix.png)

## 功能

- **四象限**：重要 / 紧急 2×2 视图，拖拽任务即可改判象限；点格子右上角「+」就地新建（回车即建、可连续录入，支持 `明天 10点` 这类快速语法）
- **日历视图**：月历网格（固定 7 列），每天显示任务条，悬停格子可「+」直接建任务
- **国家法定节假日**：日历里标出放假与调休——放假日铺淡红底、右上角「休」角标并写出节日名，补班的周末标「班」；鼠标悬停可看假期区间与哪几天要上班。只收录真正放假的节日（元旦 / 春节 / 清明 / 劳动 / 端午 / 中秋 / 国庆），情人节这类不放假的节日不入库
- **倒数纪念日**：卡片墙记录生日、纪念日，支持农历换算与重复规则；农历可指定年份（自动换算成对应公历日，如「2021 辛丑年四月廿五」→ 2021/6/5）；卡片可直接拖动调整顺序，也可一键改回按天数排序
- **智能清单**：今天 / 明天 / 最近 7 天 / 所有任务 / 收集箱 / 已完成
- **侧边栏可拖拽排序**：智能清单的顺序直接拖动调整，重启后保持
- **侧边栏可按需隐藏**：设置面板里点一下就能隐藏「明天」「已完成」这类用不上的项，随时恢复
- **快速添加**：一句话解析日期与优先级，如 `明天 10点 交季度报告 !高 #工作`
- **默认长期任务**：新建待办默认不带时间（长期任务），需要排期时再在详情栏「日期」里指定；日期气泡里可一键在「长期 / 今天 / 明天 / 下周」之间切换
- **子任务**：任务可拆分为子任务，完成进度自动汇总
- **重复规则**：每天 / 每周 / 每月 / 每年
- **统计**：完成趋势、清单分布（Swift Charts）
- **设置面板**（`⌘,`，或左下角齿轮）：外观跟随系统 / 浅色 / 深色，字号 88%～145% 五档带实时预览
- **字号缩放**：五档全局生效，适合大字号偏好
- **深色模式**：完整适配，可手动锁定或跟随系统
- **开机启动**：通过 LaunchAgent 登录时自启

## 界面

| 四象限 | 日历 |
| --- | --- |
| ![四象限](screenshots/matrix_detail.png) | ![日历](screenshots/calendar.png) |

| 纪念日 | 统计 |
| --- | --- |
| ![纪念日](screenshots/anniversary.png) | ![统计](screenshots/statistics.png) |

### 节假日

放假日在格子里铺淡红底、标「休」并写出节日名，补班的周末标「班」；鼠标悬停可看假期区间与哪几天上班。

![节假日](screenshots/holiday.png)

### 深色模式与大字号

| 深色模式 | 大字号 |
| --- | --- |
| ![深色](screenshots/dark_mode.png) | ![大字号](screenshots/large_font.png) |

### 设置面板

外观与字号都收在这里（左下角齿轮或 `⌘,`），字号调整时下方会实时预览列表里的效果。

![设置](screenshots/settings.png)

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘N` | 新建任务 |
| `⌘F` | 搜索 |
| `⌘4` | 四象限 |
| `⌘7` | 统计 |
| `⌘8` | 日历 |
| `⌘9` | 纪念日 |
| `⌘,` | 设置（外观 / 字号） |
| `⌘=` / `⌘-` / `⌘0` | 放大 / 缩小 / 恢复标准字号 |

## 构建

需要 macOS 13+ 与 Xcode Command Line Tools（无需完整 Xcode）。

```bash
./build.sh      # 编译并打包到 dist/熊猫清单.app
./install.sh    # 安装到 /Applications 并配置开机启动
```

编译直接调用 `swiftc -parse-as-library`，不使用 SwiftData / `@Observable`（最低支持 Swift 5.8），
持久化采用 `ObservableObject` + Codable JSON，写入延迟 0.35s 防抖，退出前强制落盘。

数据目录：`~/Library/Application Support/PandaList/store.json`
（可用环境变量 `PANDALIST_STORE_DIR` 指向其他目录，便于预览与测试隔离）

## 项目结构

```
Sources/
  Models.swift         任务 / 清单 / 子任务 / 象限 / 重复规则 数据模型
  Store.swift          TaskStore：状态、持久化、种子数据
  Theme.swift          颜色、间距、字号缩放（appFontScale + scaledFont）
  ContentView.swift    根布局、菜单命令、AppDelegate
  SidebarView.swift    侧边栏导航
  TaskListView.swift   列表页头、搜索、排序分组、视图分发
  DetailView.swift     任务详情面板、统计侧栏
  DueEditorPopover.swift 日期气泡（长期 / 今天 / 明天 / 下周）
  MonthGridPicker.swift 日期气泡里的自绘月历（随字号放大）
  MatrixView.swift     四象限 2×2 卡片
  CalendarView.swift   月历网格
  HolidayService.swift 国家法定节假日抓取与整理
  Anniversary.swift    纪念日模型与农历换算
  AnniversaryView.swift 纪念日卡片墙与编辑面板
  StatisticsView.swift Charts 统计
  QuickAdd.swift       快速添加语法解析
  LaunchAtLogin.swift  LaunchAgent 开机启动
tools/
  make_icon.swift      从源图生成 .icns
  shot.swift           离屏渲染截图（无屏幕录制权限也可用）
```

## 已知限制

- 无云端同步，多设备需手动拷贝数据文件
- 无系统通知提醒
- 任务列表内暂不支持手工拖拽排序（四象限与纪念日卡片已支持）

## 节假日数据

日历上的放假 / 调休标记来自国务院办公厅每年发布的节假日安排，通过 [holiday-cn](https://github.com/NateScarlet/holiday-cn) 整理好的 JSON 获取（文件里的 `papers` 字段就是当年通知的原文链接）。

- 启动时补齐**今年**与**明年**（明年通知通常 11 月才发布，没发布就失败退出，第二天自动再试）
- 抓到的数据写进 `store.json`，之后完全离线可用；每天最多检查一次是否有更新
- 日历底部显示「更新于 X月X日」，旁边的 ⟳ 可手动重拉；抓取失败时显示「重试」，其余功能不受影响
- 只发送两个 GET 请求（`<年份>.json`），不带任何本地数据；设置 `PANDALIST_OFFLINE=1` 可完全关闭联网

## 关于演示数据

README 里的截图由 `tools/shot.swift` 离屏渲染生成，运行前会清空 `/tmp/pandalist_preview`，数据只来自 `Sources/Store.swift` 里的种子示例（跨年旅行、新年阅读计划等），不含任何真实数据。真实数据保存在 `~/Library/Application Support/PandaList/`，已在 `.gitignore` 中排除。

## 许可

个人项目，未附开源协议。

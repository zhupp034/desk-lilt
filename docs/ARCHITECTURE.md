# DeskLilt 架构说明

## 目标

DeskLilt 是单应用、单仓库、原生 Swift 工具。目标是把系统交互分成可独立启停的功能模块，同时保留一个轻量的应用入口和设置界面。

- `DeskLiltCore` 只包含平台无关或基础配置能力，不依赖 AppKit、SwiftUI。
- `DeskLiltSystem` 统一封装事件监听、权限、工作区通知、运行中应用查询和登录项；功能模块不直接持有 `NSWorkspace` 或 `NSRunningApplication`。
- `Scroll` 负责滚轮分类、平滑算法、事件转换和平滑定时器。
- `WindowSwitcher` 负责窗口模型、发现、匹配、排序、缩略图、快捷键和面板。
- `DeskLiltApp` 负责依赖组装、菜单栏和设置页面，不把业务逻辑写进 view。

`Scroll` 与 `WindowSwitcher` 之间不允许直接 import 或共享可变状态。两者共同依赖的系统能力放在 `DeskLiltSystem`，纯数据契约放在 `DeskLiltCore`。

## 事件路径

```text
CGEventTap
  -> DeskLiltSystem.EventTapManager
  -> Scroll.ScrollEventHandler / WindowSwitcher.KeyboardEventHandler
  -> 纯分类器 / 状态机
  -> 系统副作用或 SwiftUI 面板
```

`EventTapManager` 管线只负责设备事件监听、启用状态、超时恢复和权限状态回调。回调中的业务判断由对应 handler 完成。一个功能关闭时，其事件监听会被卸载，另一个功能可以继续运行。

键盘模块把输入状态同步保存在 `SwitcherKeyboardSession`，异步 UI 操作携带 generation；失效的权限、监听或会话不能重新打开面板或执行延迟操作。快速修饰键释放会在窗口扫描期间保留为待提交操作，破坏性指令不会排队执行。

## 窗口模块

窗口发现分两层：快速缓存协调和后台 AX 扫描。发现结果必须保留稳定窗口身份；缺少 Quartz 窗口 ID 时，仅允许位置与尺寸唯一对应的几何匹配，并对最终 ID 去重。关闭、最小化等操作在真正执行前再次验证 AX 句柄与窗口 ID。

用户触发的扫描优先于热缓存刷新。开始用户扫描时，系统会通过线程安全的取消令牌中断正在执行的背景扫描；被取消的背景任务返回明确的取消结果，不能把不完整列表写回缓存。工作区事件由 `DeskLiltSystem.WorkspaceObserver` 统一分发，窗口模块只接收刷新通知。

窗口排序使用独立的列表合并策略，避免把 z-order 与 MRU 混在一个比较器中产生非传递排序。缩略图捕获按可见性和选中项排序，批量任务最多同时执行 3 个请求；取消的批次不能向新会话提交图片。

SkyLight 是动态加载的兼容路径，缺失、调用失败或焦点事件失败时必须回退到 AppKit 与辅助功能 API。

## 配置与迁移

设置文档是 `AppSettings`，分为 `ScrollSettings` 和 `WindowSwitcherSettings`。两份配置都由对应页面绑定，但通过 `AppSettingsStore` 统一写入 UserDefaults。

当前偏好键为 `io.github.zhupp034.desk-lilt.settings.v2`，旧版键为 `io.github.zhupp034.mac-scroll-helper.settings.v1`。新版本首次读取时：

1. 优先读取有效的 `v2` 数据。
2. 没有 `v2` 时读取旧 `v1` 扁平文档，并转换为分模块结构。
3. 保留旧键用于回退，迁移不会因每次启动重复覆盖用户的新配置。
4. 损坏的当前数据不能被静默覆盖；无效数值要逐项回退而不连带丢失其他字段。

应用 Bundle ID 暂时保留为 `io.github.zhupp034.mac-scroll-helper`，以系统和用户身份连续性优先。应用显示名、产物名和包名使用 `DeskLilt`。

## 兼容性

最低部署版本是 macOS 13。屏幕缩略图使用 macOS 14+ 的 ScreenCaptureKit API，旧系统只展示图标。私有窗口 API 只作为可选优化，不影响基础菜单栏功能和纯逻辑测试。

新增功能前应确认：放在哪个 target、是否需要新模块、是否有纯逻辑单元测试、是否影响旧配置迁移、是否需要更新权限说明。真实系统权限、物理鼠标、多桌面与登录项行为需要在发布前另行人工验证。

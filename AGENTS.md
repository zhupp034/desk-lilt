# DeskLilt 项目约定

## 协作

- 默认使用中文汇报；先给结论，再给依据与验证结果。
- 先理解问题根因，沿用项目结构，小步修改并实测。未经明确要求不提交或推送 Git。
- 不覆盖工作区中属于其他任务的改动。修改完成后评估 README、架构文档和设置迁移说明是否需要同步更新。

## 模块边界

- `DeskLiltCore` 保持平台无关，只承载配置、纯模型和可测试规则。
- `DeskLiltSystem` 封装 CGEventTap、权限、NSWorkspace、NSRunningApplication 和登录项等共享系统副作用；功能模块不得重新直接查询或观察这些对象。
- `Scroll` 与 `WindowSwitcher` 相互独立，不直接 import 彼此；由 `DeskLiltApp` 的 `AppCoordinator` 组装两者。
- 复杂逻辑优先做成纯函数或状态机，UI 和系统回调只负责转换与副作用。

## 稳定性要求

- 保留 Bundle ID `io.github.zhupp034.mac-scroll-helper` 和固定签名身份 `DeskLilt Local Signing`，避免无意改变系统权限和偏好设置域；不要把默认发布路径改回 ad-hoc。
- 配置结构变更必须提供旧 `v1` 到新结构的迁移测试；不要删除旧键或覆盖损坏的当前数据。
- CGEventTap 回调和异步任务必须考虑权限失效、监听中断、重复触发和过期会话，不能让旧任务重新打开 UI 或执行窗口操作。
- 窗口身份优先使用 CGWindowID；几何匹配有歧义时宁可跳过，不能猜测并执行关闭、最小化或激活操作。
- SkyLight 私有 API 必须有 AppKit / 辅助功能回退，并记录真实系统限制。
- 缩略图相关改动必须保持批量并发上限（当前为 3）且支持取消，不要把平台差异藏在主线程同步调用中。
- 用户触发扫描必须高于热缓存扫描优先级；取消的背景扫描不得提交部分结果或覆盖新缓存。

## 构建与测试

```bash
./scripts/test.sh
./scripts/build-app.sh release
```

新增用户可见逻辑应补充对应纯逻辑测试；系统权限、真实多桌面、物理鼠标、登录启动和 macOS 13 降级只能在发布前人工验证，不应在文档中写成自动化已覆盖。

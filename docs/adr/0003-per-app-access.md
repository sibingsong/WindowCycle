# 访问窗口前检查目标应用的辅助功能权限

macOS 27.3 SDK 的 AXUIElement.h 说明，AXIsProcessTrusted 返回真可能只表示获准访问至少一个应用。从 27.3 起用 kAXTrustedCheckOptionTargetBundleIdentifier 逐个检查目标，不设置提示选项，也不缓存授权结果。拒绝或过期时放行原快捷键，保留用户通过系统设置主动授权的入口。

# 开源来源

## 限充后台

- [batt](https://github.com/charlie0129/batt/tree/4574ecb0f3b2d5f1829154a2aae89c3cc3b0b716) 固定在提交 4574ecb0f3b2d5f1829154a2aae89c3cc3b0b716，原始 GPL-2.0 许可保存在 vendor/batt/LICENSE。
- 复用硬件探测、限充状态机、睡眠处理、CLI 和后台服务。原有本地修改将后台 Unix socket 限制为安装用户 UID 和 0600 权限，并加入只读 probe 与管理员 restore 命令。修改见 pkg/daemon/daemon.go 和 cmd/charge80-hardware/main.go。
- 依赖版本与校验记录在 vendor/batt/go.mod 和 go.sum。完整安装包中的 THIRD_PARTY_LICENSES.txt 收录 Go 运行时与所用模块的许可和声明。
- 曾对比 [actuallymentor/battery](https://github.com/actuallymentor/battery)，没有使用其代码。

## 传感器读数

- Swift 读取层由本项目实现。SMC 的数据帧布局参照既有依赖 [gosmc](https://github.com/charlie0129/gosmc/blob/24306d80e612/driver_darwin.go) 核对。向 AppleSMC 请求的操作仅限按索引取键、读取元数据、读取数值。
- CPU 与 GPU 分类参考 [macmon](https://github.com/vladkens/macmon/blob/main/src/metrics.rs#L556-L603)。CPU 采用 Tp、Te 和不以 P 结尾的 Ts 键，GPU 采用 Tg 键。风扇读取 FNum 和各个实际转速 F*Ac。
- 电池测点参考 [Stats](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift#L610-L611)，使用 TB1T 和 TB2T。没有这两个键时尝试 TB0T。以上分组属于经验映射。应用不包含或运行这两个项目的可执行文件。
- 系统热状态通过 Foundation 的 ProcessInfo 获取。菜单界面使用 SwiftUI、AppKit 和系统图标。应用图标由 scripts/icon.swift 绘制。


## 菜单栏管理

- 交互参考[Ice 布局界面](https://github.com/jordanbaird/Ice)。1.3 的管理器由本项目独立实现，未引入 Ice 源码、可执行文件、图标资源或更新服务。
- 使用 AppKit 的 [NSStatusItem](https://developer.apple.com/documentation/appkit/nsstatusitem) 和 CoreGraphics 窗口元数据。可选的窗口内排序使用 [macOS 辅助功能权限](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac)。菜单栏位置来自系统当前的排列和保存位置，随系统版本可能发生变化。图标由本机应用与 SF Symbols 提供。

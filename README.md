# Cockatoo

中文 | [English](README-en.md)

Cockatoo 是一只 macOS 桌宠。你可以操控这只葵花凤头鹦鹉沿着窗口上沿散步，也可以让它从一扇窗口滑翔到另一扇。停下来时，它偶尔会朝你竖起羽冠。

![鹦鹉展冠、行走和飞行的动画预览](assets/motion.gif)

## 下载与安装

[下载 Cockatoo v0.1.0（ZIP）](https://github.com/wyqiaNull/Cockatoo/releases/download/v0.1.0/Cockatoo-v0.1.0-macOS-arm64.zip)，适用于运行 macOS 14 或更新版本的 Apple 芯片 Mac。解压后，将 `Cockatoo.app` 拖入「应用程序」文件夹，双击打开。

此版本未经 Apple 公证。如果首次打开时提示 Apple 无法验证 `Cockatoo.app`，请确认应用来自本项目的发布页，再按以下步骤操作。

1. 在提示框中点「完成」。
2. 打开「系统设置」→「隐私与安全性」，向下找到关于 `Cockatoo.app` 的提示，点「仍要打开」。
3. 按系统提示确认打开应用。

## 从源码构建

需要 macOS 14 或更新版本，以及包含 Swift 6 或更新版本的 Xcode 命令行工具。下载项目后，在终端进入项目根目录，运行：

```sh
./scripts/build-app.sh && open .build/Cockatoo.app
```

## 操作

启动时，鹦鹉会出现在鼠标所在屏幕的底部中央，可以直接用键盘操控。

- 按 `A` 向左、`D` 向右。
- 轻按空格起跳，按住向上飞，松开缓降。在空中按 `A` 或 `D` 可以滑翔到窗口或程序坞的边沿。
- 在窗口或程序坞的上沿、下沿按 `S` 可以穿过脚下的平台。按住 `A` 或 `D` 时会向对应方向滑翔，两键都松开时垂直缓降。在地面按 `S` 会留在地面。
- 移动时按住 `Shift`，水平和垂直速度都变为当前速度的 1.5 倍，松开即恢复。
- 按 `Esc` 或点击其他应用，结束键盘操控。点击鸟身或再次打开 Cockatoo 即可恢复操控。
- 用鼠标左键按住鸟身就能拖动。松手时如果脚下悬空，它会从那里缓降。
- 右键点击鸟身，选「设置」调整飞行的水平、上升和下降速度，或选「退出」关闭 Cockatoo。速度改动立即生效，下次启动时继续使用。

点击菜单栏里的鸟形图标，可以隐藏、显示或退出 Cockatoo。隐藏后再次打开 Cockatoo，鹦鹉会重新出现并接收按键。

Cockatoo.app 将飞行速度保存在 `~/Library/Preferences/dev.cockatoo.prototype.json`。更新后首次启动会自动沿用旧版保存的速度。

<div align="center">

<img src="assets/logo/sneck.svg" width="112" alt="">

# Sneck

**Mac 的常用设置，一拨即达。**

[下载](#安装) · [赞助](https://github.com/sponsors/dbarobin) · [捐赠](https://ko-fi.com/robinwen) · [English](README.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/panel-zh-dark.png">
  <img src="assets/screenshots/panel-zh-light.png" width="330" alt="Sneck 面板：八个开关，其中「保持唤醒」已开启">
</picture>

</div>

Sneck 把 29 个开关放进菜单栏：保持唤醒、连接耳机、隐藏桌面图标、清洁屏幕……只显示你要用的，按你喜欢的顺序排列，还能设置快捷键。免费、开源、纯原生。

*Sneck* 意为门闩：非开即合，咔嗒一声。

## 开关一览

| | |
|---|---|
| **外观** | 深色模式 · 隐藏桌面图标 · 隐藏小组件 · 台前调度 · 显示隐藏文件 · 隐藏窗口 · 隐藏程序坞 · 隐藏菜单栏 |
| **显示与电源** | 保持唤醒 · 原彩显示 · 夜览 · 关闭显示器 · 屏幕保护程序 · 屏幕分辨率 · 低电量模式 · 能源模式 · 充电保护 |
| **设备** | 连接耳机 · 麦克风静音 · 播放音乐 · 反转滚动方向 · 勿扰模式 |
| **维护** | 锁定屏幕 · 屏幕清洁 · 锁定键盘 · 清空废纸篓 · 清空剪贴板 · 推出磁盘 · 清理 Xcode 缓存 |

开关显示的是系统的真实状态，你在别处更改设置，Sneck 会跟着变。你的 Mac 不支持的开关会变灰，并说明原因。

## 安装

需要 macOS 14 或更高版本，支持 Apple 芯片和 Intel。从[最新版本](https://github.com/dbarobin/sneck/releases/latest)下载 `Sneck-x.y.z.dmg`，或使用 Homebrew：

```sh
brew tap dbarobin/sneck https://github.com/dbarobin/sneck
brew install --cask dbarobin/sneck/sneck
```

**首次打开**：Sneck 还没有使用付费的开发者证书签名，系统可能会拦截一次。打开「系统设置 → 隐私与安全性」，点击**仍要打开**。

**菜单栏里找不到图标？** 菜单栏放满后，macOS 会隐藏多余的图标。再次打开 Sneck 即可进入设置，移除一些其他图标就能腾出位置。

## 权限

只有第一次用到相关开关时，Sneck 才会请求权限。

| 权限 | 用于 |
|---|---|
| 辅助功能（macOS 27.3 起名为 *System & App Protection Override*） | 屏幕清洁、锁定键盘 |
| 自动化 | 清空废纸篓（访达）、播放音乐（音乐或 Spotify） |
| 蓝牙 | 连接耳机 |
| 输入一次密码 | 低电量模式、能源模式、合盖时保持唤醒 |

macOS 只允许管理员更改最后这几项设置，所以需要用密码安装一个小型辅助程序。它只能更改能源模式和合盖睡眠，别无其他权限，可在「偏好设置 → 通用」中移除。

在 Sneck 拥有开发者证书之前，macOS 会把每次更新都视为新应用，更新后可能需要重新授权。

Sneck 没有账号，没有追踪。唯一的网络请求是你点击**检查更新**时发出的。

## 使用须知

- **勿扰模式**：macOS 不允许其他应用更改专注模式，需要先在「快捷指令」中创建一个快捷指令。在「自定义」中选择勿扰模式可查看步骤。
- **充电保护**：使用 macOS 26.4 及以上自带的充电上限，仅支持 Apple 芯片，范围 80–95%。
- **屏幕清洁和锁定键盘**：按住 esc 3 秒退出，或在 5 分钟后自动结束。电源按钮和触控 ID 无法被拦截。
- **显示隐藏文件**会重新启动访达。
- **测试范围**：在 Apple 芯片的 macOS 27.3 上测试过。更早的系统和 Intel Mac 至多只有自动化测试，欢迎[反馈问题](https://github.com/dbarobin/sneck/issues)。

## 参与贡献

遇到问题，或缺少你想要的开关？欢迎[提交 issue](https://github.com/dbarobin/sneck/issues)。想自己构建或添加开关，请看 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 支持

如果 Sneck 帮你少跑了几趟系统设置，欢迎[在 GitHub 上赞助我](https://github.com/sponsors/dbarobin)，或[在 Ko-fi 请我喝杯咖啡](https://ko-fi.com/robinwen)。

## 许可协议

[MIT](LICENSE)。Sneck 受 [One Switch](https://fireball.studio/oneswitch) 启发，与其没有关联。

# 轻连 LinkDesk

用 Android 手机或平板、iPad，或另一台 Windows 电脑，连接自己的 Windows 桌面。被控电脑上的 **Sunshine** 负责发送画面和声音，控制设备上的 **轻连** 负责显示桌面，并把触控、键盘或鼠标输入送回电脑。

第一次使用只需要一台开着的 Windows 电脑和一台控制设备。先让它们连到同一个家庭网络，看到桌面后，再配置异地访问。

## 下载哪个文件？

[三端预发布 v0.2.0-dev.2](https://github.com/leekooyo/LinkDesk/releases/tag/v0.2.0-dev.2) 包含以下三个安装包。GitHub 自动生成的 `Source code` 是源码压缩包。

| 设备 | 下载 | 用途 |
| --- | --- | --- |
| 被控 Windows 电脑，或用来控制它的另一台 Windows x64 电脑 | [Windows 安装器（EXE）](https://github.com/leekooyo/LinkDesk/releases/download/v0.2.0-dev.2/LinkDesk-0.2.0-dev.2-Windows-x64-Setup.exe) | 同一个安装器包含 Windows 控制客户端、可选的 Sunshine 和轻连被控端扩展。 |
| Android 手机或平板 | [安卓安装包（APK）](https://github.com/leekooyo/LinkDesk/releases/download/v0.2.0-dev.2/LinkDesk-Android-0.2.0-dev.2.apk) | 免 Root，开发签名。 |
| iPad（iPadOS 15 或更高版本） | [未签名 iPad 安装包（IPA）](https://github.com/leekooyo/LinkDesk/releases/download/v0.2.0-dev.2/LinkDesk-iPad-unsigned.ipa) | 需要为自己的 iPad 签名后安装，下文有 Windows 和 Mac 两种路径。 |

本次预发布沿用各组件的实际版本。安卓是 0.2.0-dev.2（317），Windows 安装器是 0.2.0.2，内含的 Windows 控制客户端是 0.1.0。iPad 是 9.0.2（构建 2）。如需核对下载，可在 Windows 终端运行 `Get-FileHash .\文件名 -Algorithm SHA256`，与[校验清单](https://github.com/leekooyo/LinkDesk/releases/download/v0.2.0-dev.2/SHA256SUMS.txt)比对。

## 第一步 · 准备要被控制的 Windows 电脑

1. 在**被控电脑**运行上面的 Windows 安装器。首次搭建时勾选 **Sunshine 被控服务**。如果已有可用的 Sunshine，沿用原安装和配对即可。「轻连被控端 · 设备授权与状态查询」供安卓额外查询主机信息，首次串流可以先跳过。
2. 在这台电脑的浏览器打开 Sunshine 管理页。默认地址是 `https://localhost:47990`。首次使用按页面提示创建管理账号并登录，在 **Applications（应用）** 中确认有 **Desktop**，或你准备打开的桌面条目。管理密码用来登录此页面，稍后配对用的是控制设备显示的四位数字。[Sunshine 入门文档](https://docs.lizardbyte.dev/projects/sunshine/latest/md_docs_2getting__started.html)
3. 在这台电脑打开终端，输入 `ipconfig`。找到正在使用的「无线局域网适配器 Wi-Fi」或「以太网适配器」下面的 **IPv4 地址**，例如 `192.168.1.23`。记下你自己的地址，保持电脑唤醒和 Sunshine 运行。
4. 让控制设备连到同一局域网。被控电脑用网线、手机或 iPad 用同一路由器的 Wi-Fi 也可以。接下来只选你手上设备对应的一行操作。

## 第二步 · 在控制设备上安装轻连

| 控制设备 | 安装并打开 |
| --- | --- |
| **Android** | 在设备上下载并打开 APK。如果系统询问是否允许安装未知应用，只为这次打开 APK 的浏览器或文件管理器授权。安装后从应用列表打开「轻连」，进入「我的电脑」。 |
| **另一台 Windows 电脑** | 运行同一个 EXE，安装默认的 **LinkDesk 客户端**，从开始菜单打开 LinkDesk。仅用来控制其他电脑时，无需在这台控制端另外安装 Sunshine。 |
| **iPad，有 Windows 电脑** | 在 Windows 下载上面的 IPA。按 Impactor 的 Windows 说明安装 iTunes，以便电脑识别 iPad。用 USB 连接并解锁 iPad，按提示信任电脑。在 Impactor 中选择自己的 iPad 和该 IPA，用自己的 Apple 开发签名完成安装。若系统要求，按提示启用开发者模式或信任对应的开发者。打开「轻连」时允许访问本地网络。[Impactor 项目与安装说明](https://github.com/claration/impactor) |
| **iPad，有 Mac 和 Xcode** | 下载本仓库源码并解压，在 Xcode 打开 `iPad/client/Moonlight.xcodeproj`。选 **Moonlight** 的 iOS 目标，在 **Signing & Capabilities** 选择自己的 Team 和可用的 Bundle Identifier。连接并解锁 iPad，选它作为运行设备，点 **Run** 安装并启动。[Apple 真机运行说明](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) |

## 第三步 · 配对并看到桌面

1. **在控制设备上添加电脑。** Android 在「我的电脑」点右上角 **＋**，iPad 在「我的设备」点「＋ 添加设备」，Windows 客户端点「添加设备」。输入第一步记下的被控电脑 IPv4 地址。如果电脑已经出现在列表中，直接选它。
2. **从控制设备发起配对。** Android 点电脑名称，Windows 选中电脑并点「配对」，iPad 选中电脑并点「进入桌面」。屏幕上会出现四位 PIN。保持该页面打开。
3. **回到被控电脑确认。** 在 Sunshine 管理页的 **PIN** 配对入口输入这四位数字并确认。也可以从 Windows 轻连的「本机被控 → 输入配对 PIN」进入。每台新控制设备分别配对一次。
4. **回到控制设备打开桌面。** 安卓点 **Desktop** 或主机发布的桌面条目。Windows 和 iPad 从设备页进入桌面，首次如提示选择应用，就选 Sunshine 中对应的桌面。看到 Windows 桌面后，移动指针并打开开始菜单，确认画面和输入都通了。

### 连上后怎么操作？

- **Android 和 iPad** 的右栏提供「操作」「键盘」「显示桌面」「展示所有窗口」。默认平板触控下，轻点为左键，原地长按为右键，划动只移动指针。需要拖动时，在「操作」中切到鼠标或触控板模式。键盘可在输入法、快捷键、电脑键盘间切换。
- **Windows 控制客户端**在串流中按 **Ctrl + Alt + Shift + O** 打开会话工具栏，可查看统计、切换窗口与全屏或断开。
- **安卓调整画质**可从「操作 → 显示」保存供下次连接。退出会话后，选择同一个桌面并点「恢复串流」。第一次排查卡顿或黑屏可从 **720p、30 FPS、8 Mbps** 开始。这里的码率是请求值。

## 出门后再连 · Tailscale

先完成一次局域网配对。在被控 Windows 和准备用来异地控制的设备上分别安装 Tailscale，登录同一个私人网络，确认两台设备都在线。记下**被控 Windows** 的 Tailscale IPv4 地址或完整 MagicDNS 名称。在控制端的轻连里添加这个地址，再打开桌面。手机切到移动数据后可以实际检查异地连接。[Tailscale 官方入门](https://tailscale.com/docs/how-to/quickstart)

局域网地址一般只在家里可达。异地先检查两端的 Tailscale 状态，保持 Sunshine 管理页仅在受信任网络中使用。Tailscale 可能直连也可能经过中继，实际路径和延迟取决于两端网络。

## 第一次连接遇到问题

| 现象 | 从哪里查起 |
| --- | --- |
| 设备列表里没有电脑 | 手动输入被控电脑当前的 IPv4 地址。确认两端不在访客网络，iPad 已允许轻连访问本地网络，被控电脑已唤醒。 |
| Windows 能打开管理页，手机仍然连不上 | 在被控电脑确认 Sunshine 运行，检查 Windows 防火墙是否允许 Sunshine 在当前受信任的专用网络通信。控制设备填写被控电脑的地址，`localhost` 只代表正在操作的那台设备。 |
| PIN 被拒，或取消后重试出现 409 | 在 Sunshine 配对页取消尚未处理的旧请求，或等它过期，然后从控制设备发起新配对，输入新显示的 PIN。 |
| 能配对，列表却没有桌面 | 在被控电脑打开 Sunshine 的 Applications，核对桌面条目。回到控制端刷新应用列表。 |
| iPad 点 IPA 后没有安装 | 这个 IPA 尚未签名。按第二步选择 Windows 签名安装或 Xcode 真机运行。 |
| 安卓已有画面，但查询 Windows 主机提示未授权 | 查询是可选功能。在 Windows 安装轻连被控端扩展，从「配对设备授权…」选择同一 Sunshine 实例的配对文件、主机证书和密钥，授权这台已配对设备。选择控制设备可达的接口地址、核对 Sunshine 基准端口，点「开启查询」并保持窗口打开。回到安卓「操作 → 网络状态 → 查询 Windows 主机」。查询使用基准端口加 32。 |

## 源码与构建入口

| 组件 | 工程与构建方式 |
| --- | --- |
| Android 控制端 | [Android 工程](Android/)包含 Gradle Wrapper 和 JNI 依赖。在该目录准备 Android SDK 37、NDK 29.0.14206865 和兼容的 JDK（本次使用 JDK 24），在 Windows 运行 `.\gradlew.bat :app:assembleNonRootDebug`。APK 位于 `app/build/outputs/apk/nonRoot/debug/`。 |
| Windows 控制端与安装器 | [Qt 工程](Windows/client/)使用 Visual Studio 2022 C++ x64、Windows SDK、Qt 6.11.3 MSVC x64。[Build.cmd](Windows/Build.cmd) 的三个参数依次是 Qt 目录、`Windows/client` 和独立构建目录。用 [Package.ps1](Windows/Package.ps1) 和 NSIS 3.11 打包。脚本列出所需的 Sunshine MSI 等输入。 |
| Windows 被控端扩展 | 在 [Windows/host](Windows/host/) 下运行 `.\build.ps1`，输出 `dist/LinkDeskHost.exe`。本机可运行 `.\dist\LinkDeskHost.exe status` 查看状态。打包时把该 EXE 传给 Package.ps1 的 `-HostToolsExe`。 |
| iPad 控制端 | [Xcode 工程](iPad/client/)包含固定版本的依赖。在安装了 Xcode 的 Mac 上，从仓库根目录运行 `bash iPad/build-macos.sh`。加上 `LINKDESK_SIMULATOR_TEST=1` 可一并检查模拟器启动。也可从 [Build LinkDesk iPad 工作流](https://github.com/leekooyo/LinkDesk/actions/workflows/build-ipad.yml) 手动构建设备 IPA 和模拟器截图。工作流生成未签名设备包。[原 iPad 仓库与历史构建](https://github.com/leekooyo/LinkDesk-iPad) |

## 本次预发布验证到哪一步？

- **Android 与 Windows** 已在专用 Android 12 模拟器与 Windows 上的临时 Sunshine 实例间完成 PIN 配对、桌面串流、键盘切换及手动恢复。Windows 本地授权后，安卓可以读取主屏与服务状态。撤销后再次查询会清除旧数据。30 Mbps 手动恢复曾成功，也曾在冷启动时收不到完整首帧。
- **iPad** 已完成未签名 ARM64 设备构建，在 iPadOS 模拟器验证了启动、会话面板和键盘。iPad Air 5 的个人签名安装、真实 Sunshine 串流和蓝牙外设仍待真机验收。[iPad 构建与测试记录](https://github.com/leekooyo/LinkDesk-iPad/actions/runs/47483983849)
- 真实异地网络的直连与中继、干净 Windows 的完整安装升级卸载仍待验收。自动解锁、防窥、麦克风回传和双向文件传输仍在整版开发计划内。

## 上游与许可

轻连的客户端分别基于 [Moonlight Android](https://github.com/moonlight-stream/moonlight-android)、[Moonlight Qt](https://github.com/moonlight-stream/moonlight-qt) 和 [Moonlight iOS](https://github.com/moonlight-stream/moonlight-ios/tree/02dc9780496eeeac6d01c8bbdccb8b6fe71ef28a)。各组件及依赖保留各自的版权和许可证。参见 [Android 许可](Android/LICENSE.txt)、[Windows 客户端许可](Windows/client/LICENSE) 和 [iPad 许可](iPad/client/LICENSE.txt)。

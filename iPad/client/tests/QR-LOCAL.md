# iPhone / iPad 原生扫码（只做本地核验）

iPad：**我的设备 → 扫描电脑邀请**。iPhone：设备列表 **＋ → 扫描电脑邀请**。只有检测到后置相机才显示入口。手工输入地址/PIN 行为保持原样；tvOS 不加入扫码文件或相机权限。

扫码使用 App 自己的界面和 Apple AVFoundation 的 QR 识别，不拍照、不保存帧、不调用系统扫码 App，也不把扫到的网址打开。用户点「开始扫描」才询问权限；拒绝、相机不可用或中断时留在提示页，没有外部跳转。取景 45 秒自动停止，切后台关闭。有效邀请只在当前弹层显示「已扫码 · 未获授权」，明确**没有发送请求，没有添加设备**。取消、移除、过期、离开弹层或切后台时清除。没有持久化，也没有向设备列表或其他页面返回二维码、主机名、证书指纹或“已授权”标志。

## 已验证及复现

仅在 Windows 运行生产所用 C 源及项目静态检查，不代表 Objective-C/Apple SDK 编译或对焦测试。在 `iPad/client` 目录：

```powershell
python tests/verify_qr_wiring.py
```

在 Visual Studio 2022 x64 Native Tools 命令行：

```bat
cl /std:c17 /W4 /WX /I Limelight\ViewControllers Limelight\ViewControllers\linkdesk_qr_contract.c tests\ld_qr_notice_test.c /Fe:ld_qr_notice_test.exe
ld_qr_notice_test.exe
```

可移植 C 编译器（在同一目录，示例本身不是 macOS 构建记录）：

```sh
cc -std=c11 -Wall -Wextra -Werror -I Limelight/ViewControllers Limelight/ViewControllers/linkdesk_qr_contract.c tests/ld_qr_notice_test.c -o /tmp/ld_qr_notice_test
/tmp/ld_qr_notice_test
```

以同一份产品 C 源编译共享测试向量运行器，另验 27/27 个通用邀请样例（5 个接受、22 个拒绝）及嵌入 NUL、极端时钟、精确长度等边界；临时告示单独通过 24 项检查。Python 检查两个实际 storyboard、iOS-only source phase 和权限 plist，并核验扫描控制器无网络、系统 URL、配对回调或设备数据库接入。

## 待真机/工具链复验

用隔离设备在 iPhone 和 iPad 上编译并检查：首启、拒绝/授权后重新进入、前后景/旋转、相机中断、对焦和拍屏，合法/过期/无关码、移除/超时；同时验证 tvOS 无相机相关入口。没有正式 Windows 授权协议、主机身份验证、授权设备卡或跨网会话，不能将本地核验当成已配对。未安装、签名、发布或触发 CI。

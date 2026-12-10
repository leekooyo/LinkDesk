import QtQuick 2.9
import QtQuick.Controls 2.5
import QtQuick.Layouts 1.3
import SystemProperties 1.0

ScrollView {
    id: page
    objectName: "本机被控"
    property var status: SystemProperties.localHostInfo()
    property bool probing: false
    property string probeResult: ""
    property string managementError: ""
    readonly property bool validPort: /^[0-9]{1,5}$/.test(port.text) && Number(port.text) >= 1 && Number(port.text) <= 65535
    property var openManagementUrl: function(url) { return Qt.openUrlExternally(url) }

    function openSunshine(path) {
        if (!page.validPort) return
        // An OS handoff is not proof that the page loaded or pairing succeeded.
        managementError = openManagementUrl("https://localhost:" + Number(port.text) + path)
                ? "" : "无法启动浏览器。请检查默认浏览器设置后重试。"
    }

    Connections {
        target: SystemProperties
        function onTailscaleProbeFinished(result) { page.probing = false; page.probeResult = result }
    }
    contentWidth: availableWidth

    Dialog {
        id: pairing
        objectName: "pairingConfirmation"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.max(0, Math.min(520, parent.width - 32))
        modal: true
        title: "核对这次配对"
        onOpened: cancelPairing.forceActiveFocus()
        footer: ColumnLayout {
            Button {
                objectName: "approvePairing"
                text: "去 Sunshine 输入 PIN"
                Layout.fillWidth: true
                onClicked: pairing.accept()
            }
            Button {
                id: cancelPairing
                objectName: "cancelPairing"
                text: "取消"
                Layout.fillWidth: true
                onClicked: pairing.reject()
            }
        }
        onAccepted: page.openSunshine("/pin")

        contentItem: Label {
            text: "只在你刚刚发起配对、并且正在可信的主控设备上看到 PIN 时继续。如果不是你发起的，请取消。下一步仍需在 Sunshine 登录并手动提交 PIN。"
            wrapMode: Text.Wrap
        }
    }

    ColumnLayout {
        width: Math.max(0, Math.min(page.availableWidth - 32, 680))
        x: (page.availableWidth - width) / 2
        spacing: 12
        Item { Layout.preferredHeight: 12 }
        Label {
            text: "允许这台电脑被控制"
            font.pixelSize: 30
            font.bold: true
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Label { text: "1. 准备本机 Sunshine"; font.bold: true; font.pixelSize: 18 }
        Label {
            objectName: "hostGuidance"
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: {
                switch (page.status.sunshineState) {
                case "running":
                    return "服务正在运行。如果是首次使用，请打开本机设置创建 Sunshine 管理账号；已有 Sunshine 用户直接使用原账号，无需重配。"
                case "missing":
                    return "未发现 Sunshine Windows 服务。如果尚未安装，用轻连安装程序添加被控组件；如果使用便携版，请先启动 Sunshine，然后刷新。"
                case "stopped":
                    return "Sunshine 服务已停止。请先启动 Sunshine；如需在 Windows 服务中启动，请使用有权限的账号，然后刷新。"
                case "changing":
                    return "Sunshine 服务正在切换状态。稍等片刻再刷新。"
                default:
                    return "无法确认 Windows 服务状态。若已启动便携版，可以直接打开本机设置。"
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Button {
                objectName: "openSetup"
                text: "打开本机设置"
                enabled: page.validPort
                onClicked: page.openSunshine("/")
            }
            Button {
                objectName: "refreshHost"
                text: "刷新状态"
                onClicked: page.status = SystemProperties.localHostInfo()
            }
        }
        Label { text: "Sunshine Windows 服务：" + (page.status.sunshine || "状态未知") }

        Label { text: "2. 在主控设备上添加这台电脑"; font.bold: true; font.pixelSize: 18; wrapMode: Text.Wrap; Layout.fillWidth: true }
        Label {
            text: "两台设备连到同一局域网。在主控设备的轻连中添加电脑；若未自动发现，复制对应网卡旁的 IPv4 地址。下方地址仅代表本机网卡，不表示主控设备已连通。"
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        TextArea {
            text: (page.status.addresses || []).join("\n")
            placeholderText: "未发现可用 IPv4 地址，请检查网络后刷新。"
            readOnly: true
            selectByMouse: true
            wrapMode: Text.WrapAnywhere
            Layout.fillWidth: true
        }

        Label { text: "3. 核对并完成首次配对"; font.bold: true; font.pixelSize: 18; wrapMode: Text.Wrap; Layout.fillWidth: true }
        Label {
            text: "先在主控设备发起配对。看到 PIN 后再点击下方按钮。轻连不会自动接收或批准请求；配对成功与否以主控设备为准。PIN 错误或过期时，在主控设备取消本次配对后重新发起。已配对的设备通常可直接连接。"
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        Button {
            objectName: "reviewPairing"
            text: "主控设备已显示 PIN"
            enabled: page.validPort
            onClicked: pairing.open()
        }
        Label {
            objectName: "browserError"
            visible: page.managementError.length > 0
            text: page.managementError
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }

        Label { text: "本机管理与诊断"; font.bold: true; font.pixelSize: 18 }
        Label { text: "Sunshine 本机管理端口（默认 47990）"; wrapMode: Text.Wrap; Layout.fillWidth: true }
        RowLayout {
            TextField {
                id: port
                objectName: "managementPort"
                text: "47990"
                selectByMouse: true
                inputMethodHints: Qt.ImhDigitsOnly
                Layout.preferredWidth: 100
            }
            Button {
                objectName: "openApps"
                text: "管理已发布应用"
                enabled: page.validPort
                onClicked: page.openSunshine("/apps")
            }
        }
        Label { text: "Tailscale 服务：" + (page.status.tailscale || "状态未知") }
        Label { text: "跨网路径检测"; font.bold: true; font.pixelSize: 18 }
        RowLayout {
            TextField { id: peer; placeholderText: "另一台设备的 Tailscale IP 或名称"; Layout.fillWidth: true }
            Button {
                text: page.probing ? "检测中…" : "检测"
                enabled: !page.probing && peer.text.trim().length > 0
                onClicked: { page.probing = true; page.probeResult = ""; SystemProperties.probeTailscale(peer.text.trim()) }
            }
        }
        Label { visible: text.length > 0; text: page.probeResult; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true }
        Label { text: "串流中按 Ctrl + Alt + Shift + O 打开会话操作。"; wrapMode: Text.Wrap; Layout.fillWidth: true }
        Item { Layout.preferredHeight: 12 }
    }
}

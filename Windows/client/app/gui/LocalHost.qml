import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3
import SystemProperties 1.0

ScrollView {
    id: page
    objectName: "本机被控"
    property var status: SystemProperties.localHostInfo()
    property bool probing: false
    property string probeResult: ""
    Connections {
        target: SystemProperties
        function onTailscaleProbeFinished(result) { page.probing = false; page.probeResult = result }
    }
    contentWidth: availableWidth

    ColumnLayout {
        width: Math.min(page.availableWidth - 48, 680)
        x: Math.max(24, (page.availableWidth - width) / 2)
        spacing: 12
        Item { Layout.preferredHeight: 12 }
        Label { text: "连接这台电脑"; font.pixelSize: 30; font.bold: true }
        Label { text: "在另一台设备上添加下方地址。首次连接时，在这里打开配对页面并输入对方显示的 PIN。"; wrapMode: Text.Wrap; Layout.fillWidth: true }
        Frame {
            Layout.fillWidth: true
            ColumnLayout {
                anchors.fill: parent
                Label { text: "Sunshine 服务     " + (page.status.sunshine || "状态未知") }
                Label { text: "Tailscale 服务     " + (page.status.tailscale || "状态未知") }
                TextArea { text: (page.status.addresses || []).join("\n"); readOnly: true; selectByMouse: true; wrapMode: Text.WrapAnywhere; Layout.fillWidth: true }
            }
        }
        Label { text: "Sunshine 本机管理端口" }
        TextField { id: port; text: "47990"; validator: IntValidator { bottom: 1; top: 65535 } selectByMouse: true }
        RowLayout {
            Button { text: "输入配对 PIN"; enabled: port.acceptableInput; onClicked: Qt.openUrlExternally("https://localhost:" + port.text + "/pin") }
            Button { text: "管理应用"; enabled: port.acceptableInput; onClicked: Qt.openUrlExternally("https://localhost:" + port.text + "/apps") }
            Button { text: "刷新"; onClicked: page.status = SystemProperties.localHostInfo() }
        }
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
    }
}


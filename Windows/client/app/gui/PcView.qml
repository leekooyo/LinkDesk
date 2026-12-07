import QtQuick 2.9
import QtQuick.Controls 2.2
import QtQuick.Layouts 1.3

import ComputerModel 1.0
import ComputerManager 1.0
import StreamingPreferences 1.0
import SystemProperties 1.0
import SdlGamepadKeyNavigation 1.0

FocusScope {
    id: devicePage
    objectName: "我的设备"
    activeFocusOnTab: true

    property ComputerModel computerModel: createModel()
    property string selectedId: SystemProperties.lastDevice()
    property int deviceRevision: 0
    readonly property var selectedDevice: {
        deviceRevision
        for (var i = 0; i < devices.count; ++i) {
            var device = devices.itemAt(i)
            if (device && device.hostId === selectedId) {
                return device
            }
        }
        return null
    }

    StackView.onActivated: {
        ComputerManager.computerAddCompleted.connect(addComplete)
        if (SdlGamepadKeyNavigation.getConnectedGamepads() > 0 && selectedDevice) {
            selectedDevice.forceActiveFocus()
        }
    }

    StackView.onDeactivating: {
        cancelCurrentPairing()
        pairDialog.close()
        ComputerManager.computerAddCompleted.disconnect(addComplete)
    }

    function refreshSelection()
    {
        ++deviceRevision
        if (!selectedDevice && devices.count > 0) {
            var firstDevice = devices.itemAt(0)
            if (firstDevice) {
                selectedId = firstDevice.hostId
            }
        }
    }

    function selectDevice(device)
    {
        selectedId = device.hostId
        if (device.paired) {
            SystemProperties.rememberDevice(device.hostId)
        }
    }

    function focusNeighbor(device, offset)
    {
        var next = devices.itemAt(device.row + offset)
        if (next) {
            selectDevice(next)
            next.forceActiveFocus()
        }
    }

    function cancelCurrentPairing()
    {
        if (pairDialog.requestId !== "") {
            computerModel.cancelPairing(pairDialog.requestId)
            pairDialog.requestId = ""
        }
    }

    function pairingComplete(requestId, hostId, error)
    {
        if (requestId !== pairDialog.requestId || hostId !== pairDialog.hostId) {
            return
        }
        pairDialog.requestId = ""
        pairDialog.close()
        if (error !== undefined) {
            errorDialog.text = error
            errorDialog.helpText = ""
            errorDialog.open()
        }
        else {
            SystemProperties.rememberDevice(hostId)
        }
    }

    function addComplete(success, detectedPortBlocking)
    {
        if (!success) {
            errorDialog.text = qsTr("Unable to connect to the specified PC.")
            errorDialog.helpText = detectedPortBlocking
                ? "当前网络可能阻止了串流。请检查主机和网络。"
                : qsTr("Click the Help button for possible solutions.")
            errorDialog.open()
        }
    }

    function createModel()
    {
        var model = Qt.createQmlObject('import ComputerModel 1.0; ComputerModel {}', devicePage, '')
        model.initialize(ComputerManager)
        model.pairingCompleted.connect(pairingComplete)
        model.connectionTestCompleted.connect(testConnectionDialog.connectionTestComplete)
        return model
    }

    function openDevice(desktop, showHiddenGames)
    {
        var device = selectedDevice
        if (!device || !device.online) {
            return
        }
        if (!device.serverSupported) {
            errorDialog.text = "此主机的串流版本不受支持。"
            errorDialog.helpText = ""
            errorDialog.open()
            return
        }
        if (!device.paired) {
            pairDialog.hostId = device.hostId
            pairDialog.pin = computerModel.generatePinString()
            pairDialog.requestId = computerModel.pairComputer(device.row, pairDialog.pin)
            pairDialog.open()
            return
        }

        SystemProperties.rememberDevice(device.hostId)
        var component = Qt.createComponent("AppView.qml")
        var appView = component.createObject(stackView, {
            "computerId": device.hostId,
            "objectName": device.hostName,
            "launchDesktopOnEntry": desktop,
            "showGames": desktop || showHiddenGames,
            "showHiddenGames": showHiddenGames
        })
        stackView.push(appView)
    }

    function confirmDelete()
    {
        if (selectedDevice) {
            deletePcDialog.pcIndex = selectedDevice.row
            deletePcDialog.pcName = selectedDevice.hostName
            deletePcDialog.open()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 22

        ColumnLayout {
            Layout.preferredWidth: 268
            Layout.maximumWidth: Math.max(180, devicePage.width * 0.4)
            Layout.fillHeight: true
            spacing: 12

            Label {
                text: "我的设备"
                font.pointSize: 20
                font.bold: true
            }

            Button {
                text: "添加设备"
                Layout.fillWidth: true
                onClicked: addPcButton.clicked()
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth

                Column {
                    width: parent.width
                    spacing: 4

                    Repeater {
                        id: devices
                        model: devicePage.computerModel
                        onItemAdded: Qt.callLater(devicePage.refreshSelection)
                        onItemRemoved: Qt.callLater(devicePage.refreshSelection)

                        ItemDelegate {
                            id: deviceRow
                            readonly property int row: index
                            readonly property string hostId: model.hostId
                            readonly property string hostName: model.name
                            readonly property string address: model.address
                            readonly property string details: model.details
                            readonly property bool online: model.online
                            readonly property bool paired: model.paired
                            readonly property bool serverSupported: model.serverSupported
                            readonly property bool wakeable: model.wakeable
                            readonly property string statusLabel: model.statusUnknown ? "检测中…"
                                : !online ? "离线"
                                : !serverSupported ? "版本不受支持"
                                : !paired ? "待配对" : "可连接"

                            width: parent.width
                            implicitHeight: 66
                            text: hostName
                            Accessible.name: hostName
                            Accessible.description: statusLabel
                            highlighted: hostId === devicePage.selectedId
                            activeFocusOnTab: true
                            onClicked: devicePage.selectDevice(deviceRow)
                            Keys.onDownPressed: devicePage.focusNeighbor(deviceRow, 1)
                            Keys.onUpPressed: devicePage.focusNeighbor(deviceRow, -1)
                            Keys.onReturnPressed: {
                                devicePage.selectDevice(deviceRow)
                                devicePage.openDevice(true, false)
                            }
                            Keys.onDeletePressed: {
                                devicePage.selectDevice(deviceRow)
                                devicePage.confirmDelete()
                            }
                            Keys.onMenuPressed: {
                                devicePage.selectDevice(deviceRow)
                                deviceMenu.open()
                            }

                            contentItem: Column {
                                spacing: 4
                                Label {
                                    text: deviceRow.hostName
                                    width: parent.width
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Label {
                                    text: deviceRow.statusLabel
                                    opacity: 0.78
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: {
                                    devicePage.selectDevice(deviceRow)
                                    deviceMenu.open()
                                }
                            }
                        }
                    }
                }
            }
        }

        Pane {
            Layout.fillWidth: true
            Layout.fillHeight: true
            padding: 24

            ColumnLayout {
                anchors.fill: parent
                spacing: 14

                Item { Layout.fillHeight: true }

                Label {
                    Layout.fillWidth: true
                    text: devicePage.selectedDevice ? devicePage.selectedDevice.hostName : "还没有设备"
                    font.pointSize: 29
                    font.bold: true
                    wrapMode: Text.Wrap
                }

                Label {
                    Layout.fillWidth: true
                    text: devicePage.selectedDevice
                        ? devicePage.selectedDevice.statusLabel
                        : "添加 Windows 主机的局域网地址、Tailscale IP 或 MagicDNS 全名。"
                    wrapMode: Text.Wrap
                    opacity: 0.82
                }

                Label {
                    Layout.fillWidth: true
                    visible: !!devicePage.selectedDevice && devicePage.selectedDevice.address !== ""
                    text: visible ? devicePage.selectedDevice.address : ""
                    wrapMode: Text.Wrap
                    opacity: 0.78
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 10

                    Button {
                        text: !devicePage.selectedDevice ? "添加设备"
                            : devicePage.selectedDevice.paired ? "进入桌面" : "配对"
                        highlighted: true
                        enabled: !devicePage.selectedDevice || devicePage.selectedDevice.online
                        onClicked: devicePage.selectedDevice
                            ? devicePage.openDevice(true, false) : addPcButton.clicked()
                    }

                    Button {
                        text: "应用与快速启动"
                        visible: !!devicePage.selectedDevice && devicePage.selectedDevice.paired
                        enabled: visible && devicePage.selectedDevice.online
                        onClicked: devicePage.openDevice(false, false)
                    }

                    Button {
                        id: optionsButton
                        text: "更多"
                        visible: !!devicePage.selectedDevice
                        onClicked: deviceMenu.open()
                    }
                }

                Item { Layout.fillHeight: true }

                Label {
                    text: "会话工具栏：Ctrl+Alt+Shift+O"
                    opacity: 0.76
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
    }

    NavigableMenu {
        id: deviceMenu
        initiator: optionsButton

        NavigableMenuItem {
            text: "查看所有应用"
            enabled: !!devicePage.selectedDevice && devicePage.selectedDevice.online && devicePage.selectedDevice.paired
            onTriggered: devicePage.openDevice(false, true)
        }

        NavigableMenuItem {
            text: "唤醒设备"
            visible: !!devicePage.selectedDevice && !devicePage.selectedDevice.online && devicePage.selectedDevice.wakeable
            onTriggered: computerModel.wakeComputer(devicePage.selectedDevice.row)
        }

        NavigableMenuItem {
            text: "测试网络"
            onTriggered: {
                computerModel.testConnectionForComputer(devicePage.selectedDevice.row)
                testConnectionDialog.open()
            }
        }

        NavigableMenuItem {
            text: "连接详情"
            onTriggered: {
                showPcDetailsDialog.pcDetails = devicePage.selectedDevice.details
                showPcDetailsDialog.open()
            }
        }

        NavigableMenuItem {
            text: "重命名"
            onTriggered: {
                renamePcDialog.pcIndex = devicePage.selectedDevice.row
                renamePcDialog.originalName = devicePage.selectedDevice.hostName
                renamePcDialog.open()
            }
        }

        NavigableMenuItem {
            text: "移除设备"
            onTriggered: devicePage.confirmDelete()
        }
    }

    ErrorMessageDialog {
        id: errorDialog

        // Using Setup-Guide here instead of Troubleshooting because it's likely that users
        // will arrive here by forgetting to enable GameStream or not forwarding ports.
        helpUrl: "https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide"
    }

    NavigableMessageDialog {
        id: pairDialog
        closePolicy: Popup.CloseOnEscape

        // don't allow edits to the rest of the window while open
        property string pin : "0000"
        property string hostId
        property string requestId
        text:qsTr("Please enter %1 on your host PC. This dialog will close when pairing is completed.").arg(pin)+"\n\n"+
             qsTr("If your host PC is running Sunshine, navigate to the Sunshine web UI to enter the PIN.")
        standardButtons: Dialog.Cancel
        onAboutToHide: devicePage.cancelCurrentPairing()
    }

    NavigableMessageDialog {
        id: deletePcDialog
        // don't allow edits to the rest of the window while open
        property int pcIndex : -1
        property string pcName : ""
        text: qsTr("Are you sure you want to remove '%1'?").arg(pcName)
        standardButtons: Dialog.Yes | Dialog.No

        onAccepted: {
            computerModel.deleteComputer(pcIndex)
        }
    }

    NavigableMessageDialog {
        id: testConnectionDialog
        closePolicy: Popup.CloseOnEscape
        standardButtons: Dialog.Ok

        onAboutToShow: {
            testConnectionDialog.text = qsTr("Moonlight is testing your network connection to determine if any required ports are blocked.") + "\n\n" + qsTr("This may take a few seconds…")
            showSpinner = true
        }

        function connectionTestComplete(result, blockedPorts)
        {
            if (result === -1) {
                text = qsTr("The network test could not be performed because none of Moonlight's connection testing servers were reachable from this PC. Check your Internet connection or try again later.")
                imageSrc = "qrc:/res/baseline-warning-24px.svg"
            }
            else if (result === 0) {
                text = qsTr("This network does not appear to be blocking Moonlight. If you still have trouble connecting, check your PC's firewall settings.") + "\n\n" + qsTr("If you are trying to stream over the Internet, install the Moonlight Internet Hosting Tool on your gaming PC and run the included Internet Streaming Tester to check your gaming PC's Internet connection.")
                imageSrc = "qrc:/res/baseline-check_circle_outline-24px.svg"
            }
            else {
                text = qsTr("Your PC's current network connection seems to be blocking Moonlight. Streaming over the Internet may not work while connected to this network.") + "\n\n" + qsTr("The following network ports were blocked:") + "\n"
                text += blockedPorts
                imageSrc = "qrc:/res/baseline-error_outline-24px.svg"
            }

            // Stop showing the spinner and show the image instead
            showSpinner = false
        }
    }

    NavigableDialog {
        id: renamePcDialog
        property string label: qsTr("Enter the new name for this PC:")
        property string originalName
        property int pcIndex : -1;

        standardButtons: Dialog.Ok | Dialog.Cancel

        onOpened: {
            // Force keyboard focus on the textbox so keyboard navigation works
            editText.forceActiveFocus()
        }

        onClosed: {
            editText.clear()
        }

        onAccepted: {
            if (editText.text) {
                computerModel.renameComputer(pcIndex, editText.text)
            }
        }

        ColumnLayout {
            Label {
                text: renamePcDialog.label
                font.bold: true
            }

            TextField {
                id: editText
                placeholderText: renamePcDialog.originalName
                Layout.fillWidth: true
                focus: true

                Keys.onReturnPressed: {
                    renamePcDialog.accept()
                }

                Keys.onEnterPressed: {
                    renamePcDialog.accept()
                }
            }
        }
    }

    NavigableMessageDialog {
        id: showPcDetailsDialog
        property string pcDetails : "";
        text: showPcDetailsDialog.pcDetails
        imageSrc: "qrc:/res/baseline-help_outline-24px.svg"
        standardButtons: Dialog.Ok
    }
}

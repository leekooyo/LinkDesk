import QtQuick
import QtQuick.Controls
import QtTest
import SystemProperties 1.0
import "../app/gui" as Gui

Item {
    width: 720
    height: 900
    Component { id: hostPage; Gui.LocalHost { anchors.fill: parent } }
    TestCase {
        id: test
        name: "LocalHost"
        when: windowShown
        property var page
        property var opened
        function init() {
            opened = []
            SystemProperties.mockedInfo = {sunshine: "运行中", sunshineState: "running", addresses: ["Ethernet    192.0.2.22"]}
            page = createTemporaryObject(hostPage, test.parent)
            verify(page !== null)
            page.openManagementUrl = function(url) { test.opened.push(url); return true }
        }
        function control(name) {
            const item = findChild(page, name)
            verify(item !== null, "Missing " + name)
            return item
        }
        function test_explicitConfirmationAndCancel() {
            const start = control("reviewPairing")
            const dialog = control("pairingConfirmation")
            verify(!dialog.visible)
            mouseClick(start)
            tryCompare(dialog, "visible", true)
            compare(opened.length, 0)
            mouseClick(control("cancelPairing"))
            tryCompare(dialog, "visible", false)
            compare(opened.length, 0)
            mouseClick(start)
            tryCompare(dialog, "visible", true)
            mouseClick(control("approvePairing"))
            tryCompare(dialog, "visible", false)
            compare(opened.length, 1)
            compare(opened[0], "https://localhost:47990/pin")
            mouseClick(start)
            tryCompare(dialog, "visible", true)
            compare(opened.length, 1)
            mouseClick(control("cancelPairing"))
        }
        function test_configurablePortAndDistinctRoutes() {
            const port = control("managementPort")
            port.text = "65536"
            verify(!control("reviewPairing").enabled)
            verify(!control("openSetup").enabled)
            port.text = "1,234"
            verify(!control("reviewPairing").enabled)
            port.text = "48123"
            control("openSetup").clicked()
            control("openApps").clicked()
            compare(opened.length, 2)
            compare(opened[0], "https://localhost:48123/")
            compare(opened[1], "https://localhost:48123/apps")
        }
        function test_refreshAndRecoverableBrowserFailure() {
            SystemProperties.mockedInfo = {sunshine: "未安装", sunshineState: "missing", addresses: []}
            control("refreshHost").clicked()
            compare(page.status.sunshineState, "missing")
            verify(control("hostGuidance").text.indexOf("安装") >= 0)
            verify(control("reviewPairing").enabled) // The portable host fallback remains available.
            page.openManagementUrl = function(url) { return false }
            control("openSetup").clicked()
            verify(control("browserError").visible)
        }
    }
}

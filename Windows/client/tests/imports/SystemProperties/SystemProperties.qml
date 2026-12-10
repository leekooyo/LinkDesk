pragma Singleton
import QtQuick
QtObject {
    property var mockedInfo: ({})
    signal tailscaleProbeFinished(string result)
    function localHostInfo() { return mockedInfo }
}

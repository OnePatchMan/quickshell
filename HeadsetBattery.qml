// Component: HeadsetBattery - Отображает процент зарядки подключённых наушников (Logitech HID++ / Bluetooth / sysfs)
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import QtQuick
import "theme"
import QtQuick.Layouts

Item {
    id: root

    visible: available
    implicitWidth: visible ? layout.implicitWidth : 0
    implicitHeight: visible ? layout.implicitHeight : 0

    property bool scriptAvailable: false
    property string scriptName: ""
    property int scriptLevel: 0
    property bool scriptCharging: false
    property bool scriptFull: false
    property string scriptStatus: ""
    property int scriptVoltage: 0

    property bool hasLiveResult: false
    property int consecutiveMisses: 0
    property int startupRetries: 0

    function isAudioBtDevice(dev) {
        if (!dev || !dev.connected || !dev.batteryAvailable)
            return false;
        let icon = (dev.icon || "").toLowerCase();
        let name = ((dev.name || "") + " " + (dev.deviceName || "")).toLowerCase();
        return icon.indexOf("head") !== -1
            || icon.indexOf("audio") !== -1
            || name.indexOf("head") !== -1
            || name.indexOf("buds") !== -1
            || name.indexOf("pods") !== -1
            || name.indexOf("wh-") !== -1
            || name.indexOf("wf-") !== -1;
    }

    readonly property var btDevice: {
        let vals = Bluetooth.devices ? Bluetooth.devices.values : [];
        for (let i = 0; i < vals.length; i++) {
            if (isAudioBtDevice(vals[i]))
                return vals[i];
        }
        return null;
    }

    readonly property bool btAvailable: btDevice !== null
    readonly property bool available: scriptAvailable || btAvailable
    readonly property int level: scriptAvailable
        ? scriptLevel
        : (btAvailable ? Math.max(0, Math.min(100, Math.round(btDevice.battery * 100))) : 0)
    readonly property string deviceName: scriptAvailable
        ? scriptName
        : (btAvailable ? (btDevice.name || btDevice.deviceName || "Наушники") : "")
    readonly property bool charging: scriptAvailable ? scriptCharging : false
    readonly property bool full: scriptAvailable ? scriptFull : false
    readonly property int voltage: scriptAvailable ? scriptVoltage : 0

    readonly property string icon: String.fromCodePoint(0xF02CB) // 󰋋
    readonly property string chargeIcon: String.fromCodePoint(0xF140B) // 󱐋

    function refresh() {
        if (!queryProcess.running)
            queryProcess.running = true;
    }

    function applyPayload(data) {
        scriptAvailable = true;
        scriptName = data.name || "Наушники";
        scriptLevel = Math.max(0, Math.min(100, parseInt(data.level) || 0));
        scriptCharging = !!data.charging;
        scriptFull = !!data.full;
        scriptStatus = data.status || "";
        scriptVoltage = parseInt(data.voltage) || 0;
    }

    function clearScriptState() {
        scriptAvailable = false;
        scriptName = "";
        scriptLevel = 0;
        scriptCharging = false;
        scriptFull = false;
        scriptStatus = "";
        scriptVoltage = 0;
    }

    function loadCache(raw) {
        if (hasLiveResult)
            return;
        let trimmed = (raw || "").trim();
        if (!trimmed)
            return;
        try {
            let data = JSON.parse(trimmed);
            let nowSec = Date.now() / 1000;
            if (data && data.available && data.ts && (nowSec - data.ts) < 120) {
                applyPayload(data);
            }
        } catch (e) {}
    }

    function parseResult(raw) {
        let trimmed = (raw || "").trim();
        if (!trimmed)
            return;
        try {
            let data = JSON.parse(trimmed);
            hasLiveResult = true;
            if (data && data.available) {
                consecutiveMisses = 0;
                startupRetries = 0;
                retryTimer.stop();
                applyPayload(data);
            } else if (scriptAvailable) {
                // Защита от случайного единичного сбоя HID++: скрываем только после 2 подряд пропусков
                consecutiveMisses++;
                if (consecutiveMisses >= 2) {
                    clearScriptState();
                } else {
                    retryTimer.restart();
                }
            } else {
                clearScriptState();
                if (!btAvailable && startupRetries < 5) {
                    startupRetries++;
                    retryTimer.restart();
                }
            }
        } catch (e) {}
    }

    FileView {
        id: cacheView
        path: "/tmp/qs_headset_battery.json"
        preload: true
        onLoaded: root.loadCache(cacheView.text() || "")
    }

    Process {
        id: queryProcess
        command: ["/home/dagai/.config/quickshell/scripts/headset_battery.py"]
        stdout: StdioCollector {
            id: queryOut
            onStreamFinished: root.parseResult(text)
        }
    }

    Timer {
        id: retryTimer
        interval: 2000
        repeat: false
        onTriggered: root.refresh()
    }

    Component.onCompleted: refresh()

    // Периодический опрос состояния батареи наушников каждые 30 секунд
    Timer {
        interval: 30000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    // При переключении аудиовыхода (включение/выключение гарнитуры) обновляем заряд почти сразу
    Timer {
        id: sinkRefreshTimer
        interval: 1000
        repeat: false
        onTriggered: root.refresh()
    }

    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() {
            sinkRefreshTimer.restart();
        }
    }

    // Виджет на панели: иконка наушников + процент (и молния при зарядке)
    RowLayout {
        id: layout
        anchors.fill: parent
        spacing: 6

        Text {
            text: root.icon
            color: Theme.accent
            font {
                family: "JetBrainsMono Nerd Font"
                pixelSize: 17
            }
            Layout.preferredWidth: 22
            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            id: percentText
            text: root.charging ? (root.level + "% " + root.chargeIcon) : (root.level + "%")
            color: root.level <= 15 && !root.charging ? Theme.accentAlt : Theme.textPrimary
            font {
                family: "JetBrainsMono Nerd Font Propo"
                weight: 500
                pixelSize: 16
            }
            Layout.preferredWidth: implicitWidth
            horizontalAlignment: Text.AlignLeft
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.refresh();
            if (infoPopup.visible) {
                infoPopup.opening = false;
                closeTimer.restart();
            } else {
                infoPopup.visible = true;
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 150
        onTriggered: infoPopup.visible = false
    }

    PopupWindow {
        id: infoPopup
        implicitWidth: Math.max(190, popupCol.implicitWidth + 24)
        implicitHeight: popupCol.implicitHeight + 20
        visible: false
        color: "transparent"

        property bool opening: false

        onVisibleChanged: {
            if (visible) {
                opening = false;
                Qt.callLater(() => opening = true);
            }
        }

        anchor {
            item: root
            edges: Edges.Bottom
            gravity: Edges.Bottom
            rect.x: root.width / 2
            rect.y: root.height + 10
        }

        Item {
            anchors.fill: parent
            clip: true

            Rectangle {
                width: parent.width
                height: parent.height
                color: Theme.popupBg
                border.color: Theme.borderColor
                border.width: 2
                radius: 8

                y: infoPopup.opening ? 0 : -height
                opacity: infoPopup.opening ? 1 : 0

                Behavior on y {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                ColumnLayout {
                    id: popupCol
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.deviceName || "Наушники"
                        color: Theme.textPrimary
                        font {
                            family: "JetBrainsMono Nerd Font Propo"
                            weight: 600
                            pixelSize: 13
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: {
                            let st = root.full ? "Заряжены" : (root.charging ? "Заряжается" : "Разряжается");
                            let base = root.level + "% · " + st;
                            if (root.voltage > 0)
                                base += " (" + (root.voltage / 1000).toFixed(2) + " V)";
                            return base;
                        }
                        color: Theme.textMuted
                        font {
                            family: "JetBrainsMono Nerd Font Propo"
                            weight: 500
                            pixelSize: 12
                        }
                    }
                }
            }
        }
    }
}

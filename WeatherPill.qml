// Component: WeatherPill - Центральная пилюля погоды в верхней панели, открывает Dashboard по клику
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "theme"

Rectangle {
    id: root

    signal clicked()

    property bool ok: false
    property int temp: 0
    property string icon: String.fromCodePoint(0xF0590)
    property string desc: ""
    property string city: ""
    property bool hasData: false

    implicitWidth: Math.max(96, row.implicitWidth + 26)
    implicitHeight: 41
    radius: 30
    color: mouseArea.containsMouse ? Theme.hoverBg : Theme.panelBg
    border.color: mouseArea.containsMouse ? Theme.borderBright : Theme.borderColor
    border.width: 2

    Behavior on color { ColorAnimation { duration: 150 } }
    Behavior on border.color { ColorAnimation { duration: 150 } }

    function formatTemp(t) {
        return (t > 0 ? "+" : "") + t + "°";
    }

    function applyJson(raw) {
        let trimmed = (raw || "").trim();
        if (!trimmed) return;
        try {
            let d = JSON.parse(trimmed);
            if (!d) return;
            ok = !!d.ok;
            if (d.icon) icon = d.icon;
            if (d.desc) desc = d.desc;
            if (d.city) city = d.city;
            if (d.temp !== undefined) temp = parseInt(d.temp) || 0;
            hasData = ok;
        } catch (e) {}
    }

    function refresh() {
        if (!weatherProcess.running)
            weatherProcess.running = true;
    }

    FileView {
        id: weatherCache
        path: "/tmp/qs_weather.json"
        preload: true
        watchChanges: true
        onLoaded: root.applyJson(weatherCache.text() || "")
        onFileChanged: {
            reload();
            root.applyJson(weatherCache.text() || "");
        }
    }

    Process {
        id: weatherProcess
        command: ["/home/dagai/.config/quickshell/scripts/weather.py"]
        stdout: StdioCollector {
            onStreamFinished: root.applyJson(text)
        }
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 900000 // Обновление погоды раз в 15 минут
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Text {
            text: root.icon
            color: Theme.accent
            font {
                family: "JetBrainsMono Nerd Font"
                pixelSize: 17
            }
        }

        Text {
            text: root.hasData ? root.formatTemp(root.temp) : "Погода"
            color: root.hasData ? Theme.textPrimary : Theme.textMuted
            font {
                family: "JetBrainsMono Nerd Font Propo"
                weight: 600
                pixelSize: 15
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                root.refresh();
            } else {
                root.clicked();
            }
        }
    }
}

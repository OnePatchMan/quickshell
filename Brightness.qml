// Component: Brightness - Отображает уровень яркости и открывает вертикальный слайдер с иконкой солнца
import Quickshell
import Quickshell.Io
import QtQuick
import "theme"
import QtQuick.Layouts
import QtQuick.Controls

Item {
    id: root

    implicitWidth: layout.implicitWidth
    implicitHeight: layout.implicitHeight

    property int brightness: 43

    function getSunIcon(val) {
        if (val <= 25) return "󰃞";
        if (val <= 60) return "󰃟";
        return "󰃠";
    }

    readonly property string icon: getSunIcon(brightness)

    function setBrightness(val, immediate) {
        let v = Math.max(5, Math.min(100, Math.round(val)));
        brightness = v;
        if (immediate) {
            applyTimer.stop();
            applyBrightness();
        } else {
            applyTimer.restart();
        }
    }

    function applyBrightness() {
        setProcess.command = ["/home/dagai/.config/quickshell/scripts/brightness.sh", "set", root.brightness.toString()];
        setProcess.running = true;
    }

    // Дебаунс: задержка отправки аппаратной команды на монитор (180мс),
    // чтобы исключить спам по шине I2C и мерцание/скачки яркости
    Timer {
        id: applyTimer
        interval: 180
        repeat: false
        onTriggered: root.applyBrightness()
    }

    Process {
        id: getProcess
        command: ["/home/dagai/.config/quickshell/scripts/brightness.sh", "get"]
        stdout: StdioCollector {
            onTextChanged: {
                if (applyTimer.running) return; // Не перезаписывать значение во время движения ползунка
                let v = parseInt(text.trim());
                if (!isNaN(v) && v >= 0 && v <= 100) {
                    root.brightness = v;
                }
            }
        }
    }

    Process {
        id: setProcess
        command: ["/home/dagai/.config/quickshell/scripts/brightness.sh", "set", "50"]
    }

    Component.onCompleted: {
        getProcess.running = true;
    }

    // Периодическая проверка раз в 30 секунд
    Timer {
        interval: 30000
        repeat: true
        running: true
        onTriggered: {
            if (!applyTimer.running && !getProcess.running) {
                getProcess.running = true;
            }
        }
    }

    // Виджет на панели: Иконка солнца + Процент
    RowLayout {
        id: layout
        anchors.fill: parent
        spacing: 6

        Text {
            text: root.icon
            color: Theme.textPrimary // Цвет солнца из палитры системы
            font {
                family: "JetBrainsMono Nerd Font"
                pixelSize: 17
            }
            Layout.preferredWidth: 22
            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            text: root.brightness + "%"
            color: Theme.textPrimary
            font {
                family: "JetBrainsMono Nerd Font Propo"
                weight: 500
                pixelSize: 16
            }
            Layout.preferredWidth: 42
            horizontalAlignment: Text.AlignLeft
        }
    }

    // Клик открывает слайдер, колесико мыши меняет яркость сразу на панели
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (brightPopup.visible) {
                brightPopup.opening = false;
                closeTimer.restart();
            } else {
                brightPopup.visible = true;
            }
        }
        onWheel: wheel => {
            if (wheel.angleDelta.y > 0) {
                root.setBrightness(root.brightness + 5, false);
            } else if (wheel.angleDelta.y < 0) {
                root.setBrightness(root.brightness - 5, false);
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 150
        onTriggered: brightPopup.visible = false
    }

    PopupWindow {
        id: brightPopup
        implicitWidth: 48
        implicitHeight: 170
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
            rect.x: 20
            rect.y: root.height + 10
        }

        Item {
            anchors.fill: parent
            clip: true

            Rectangle {
                id: popupRect
                width: parent.width
                height: parent.height
                color: Theme.popupBg
                border.color: Theme.borderColor
                border.width: 2
                radius: 8

                y: brightPopup.opening ? 0 : -height
                opacity: brightPopup.opening ? 1 : 0

                Behavior on y {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Slider {
                        id: brightSlider
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillHeight: true
                        orientation: Qt.Vertical
                        from: 5
                        to: 100
                        stepSize: 1
                        value: root.brightness

                        onMoved: {
                            root.setBrightness(value, false);
                        }

                        onPressedChanged: {
                            if (!pressed) {
                                root.setBrightness(value, true);
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.icon
                        color: Theme.textPrimary
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 16
                    }
                }
            }
        }
    }
}

// Component: Updates - Отображает количество доступных обновлений pacman и yay (AUR)
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "theme"

Item {
    id: root

    implicitWidth: layout.implicitWidth
    implicitHeight: layout.implicitHeight

    property int pacmanCount: 0
    property int yayCount: 0
    property var pacmanList: []
    property var yayList: []
    property bool checking: false
    property bool hasData: false
    property bool lastOk: true

    readonly property int totalCount: pacmanCount + yayCount
    readonly property string pacmanIcon: String.fromCodePoint(0xF0BAF)  // 󰮯
    readonly property string yayIcon: String.fromCodePoint(0xF08C7)     // 󰣇
    readonly property string refreshIcon: String.fromCodePoint(0xF0450) // 󰑐

    readonly property var combinedList: {
        let items = [];
        for (let i = 0; i < pacmanList.length; i++) {
            items.push({ source: "pacman", line: pacmanList[i] });
        }
        for (let j = 0; j < yayList.length; j++) {
            items.push({ source: "yay", line: yayList[j] });
        }
        return items;
    }

    function refresh() {
        if (!checkProcess.running) {
            checking = true;
            checkProcess.running = true;
        }
    }

    function applyJson(raw) {
        let trimmed = (raw || "").trim();
        if (!trimmed)
            return;
        try {
            let data = JSON.parse(trimmed);
            if (!data)
                return;
            pacmanCount = Math.max(0, parseInt(data.pacman) || 0);
            yayCount = Math.max(0, parseInt(data.yay) || 0);
            pacmanList = Array.isArray(data.pacman_list) ? data.pacman_list : [];
            yayList = Array.isArray(data.yay_list) ? data.yay_list : [];
            lastOk = data.ok !== false;
            hasData = true;
        } catch (e) {}
    }

    FileView {
        id: cacheView
        path: "/tmp/qs_updates.json"
        preload: true
        onLoaded: {
            if (!root.hasData)
                root.applyJson(cacheView.text() || "");
        }
    }

    Process {
        id: checkProcess
        command: ["/home/dagai/.config/quickshell/scripts/check_updates.py"]
        stdout: StdioCollector {
            onStreamFinished: root.applyJson(text)
        }
        onExited: (code, status) => {
            root.checking = false;
        }
    }

    Component.onCompleted: refresh()

    // Периодическая проверка обновлений каждые 15 минут
    Timer {
        interval: 900000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    RowLayout {
        id: layout
        anchors.fill: parent
        spacing: 8

        // Блок pacman
        RowLayout {
            spacing: 5

            Text {
                text: root.pacmanIcon
                color: root.pacmanCount > 0 ? Theme.accent : Theme.textMuted
                font {
                    family: "JetBrainsMono Nerd Font"
                    pixelSize: 16
                }
            }

            Text {
                text: root.hasData ? root.pacmanCount.toString() : "…"
                color: root.pacmanCount > 0 ? Theme.textPrimary : Theme.textMuted
                font {
                    family: "JetBrainsMono Nerd Font Propo"
                    weight: 500
                    pixelSize: 16
                }
            }
        }

        // Блок yay (AUR)
        RowLayout {
            spacing: 5

            Text {
                text: root.yayIcon
                color: root.yayCount > 0 ? Theme.accent : Theme.textMuted
                font {
                    family: "JetBrainsMono Nerd Font"
                    pixelSize: 16
                }
            }

            Text {
                text: root.hasData ? root.yayCount.toString() : "…"
                color: root.yayCount > 0 ? Theme.textPrimary : Theme.textMuted
                font {
                    family: "JetBrainsMono Nerd Font Propo"
                    weight: 500
                    pixelSize: 16
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                root.refresh();
                return;
            }
            if (updatesPopup.visible) {
                updatesPopup.opening = false;
                closeTimer.restart();
            } else {
                updatesPopup.visible = true;
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 150
        onTriggered: updatesPopup.visible = false
    }

    PopupWindow {
        id: updatesPopup
        implicitWidth: 360
        implicitHeight: Math.min(340, Math.max(92, popupContent.implicitHeight + 24))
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

                y: updatesPopup.opening ? 0 : -height
                opacity: updatesPopup.opening ? 1 : 0

                Behavior on y {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                ColumnLayout {
                    id: popupContent
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: "Обновления пакетов"
                                color: Theme.textPrimary
                                font {
                                    family: "JetBrainsMono Nerd Font Propo"
                                    weight: 600
                                    pixelSize: 13
                                }
                            }

                            Text {
                                text: root.checking
                                    ? "Проверка обновлений..."
                                    : (root.totalCount > 0
                                        ? ("pacman: " + root.pacmanCount + " · yay: " + root.yayCount)
                                        : (root.lastOk ? "Все пакеты актуальны" : "Ошибка проверки обновлений"))
                                color: Theme.textMuted
                                font {
                                    family: "JetBrainsMono Nerd Font Propo"
                                    weight: 500
                                    pixelSize: 12
                                }
                            }
                        }

                        Rectangle {
                            width: 28
                            height: 28
                            radius: 6
                            color: refreshMouse.containsMouse ? Theme.hoverBg : Theme.cardBg
                            border.color: Theme.borderColor
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: root.refreshIcon
                                color: root.checking ? Theme.textMuted : Theme.accent
                                font {
                                    family: "JetBrainsMono Nerd Font"
                                    pixelSize: 15
                                }
                            }

                            MouseArea {
                                id: refreshMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.refresh()
                            }
                        }
                    }

                    ListView {
                        id: pkgListView
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.combinedList.length > 0 ? Math.min(230, contentHeight) : 0
                        visible: root.combinedList.length > 0
                        clip: true
                        spacing: 4
                        model: root.combinedList

                        delegate: Rectangle {
                            required property var modelData
                            width: pkgListView.width
                            height: pkgText.implicitHeight + 8
                            radius: 5
                            color: Theme.cardBg

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    text: modelData.source === "pacman" ? root.pacmanIcon : root.yayIcon
                                    color: Theme.accent
                                    font {
                                        family: "JetBrainsMono Nerd Font"
                                        pixelSize: 13
                                    }
                                }

                                Text {
                                    id: pkgText
                                    Layout.fillWidth: true
                                    text: modelData.line
                                    color: Theme.textPrimary
                                    elide: Text.ElideMiddle
                                    font {
                                        family: "JetBrainsMono Nerd Font Propo"
                                        weight: 500
                                        pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

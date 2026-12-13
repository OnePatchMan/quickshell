// Component: Notifications - Нативный сервер уведомлений Quickshell (заменяет swaync) + всплывающие тосты
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Notifications
import "theme"

Item {
    id: root

    width: 0
    height: 0
    visible: false

    property bool dndEnabled: false
    property var server: null
    property var activeToasts: []
    property var timeMap: ({})

    readonly property var model: server ? server.trackedNotifications : null
    readonly property int count: model ? model.values.length : 0

    readonly property string icBell: String.fromCodePoint(0xF009A)      // 󰂚
    readonly property string icClose: String.fromCodePoint(0xF0156)     // 󰅖

    function formatNotifTime(id) {
        return timeMap[id] || "";
    }

    function clearAll() {
        if (!model) return;
        let list = model.values.slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i]) list[i].dismiss();
        }
        activeToasts = [];
    }

    function removeToastById(nid) {
        let next = [];
        for (let i = 0; i < activeToasts.length; i++) {
            if (activeToasts[i] && activeToasts[i].id !== nid)
                next.push(activeToasts[i]);
        }
        activeToasts = next;
    }

    function addToast(n) {
        if (!n) return;
        let ms = 5000;
        if (n.expireTimeout > 0) {
            ms = n.expireTimeout >= 100 ? n.expireTimeout : (n.expireTimeout * 1000);
            ms = Math.max(2500, Math.min(12000, ms));
        }
        let next = activeToasts.slice();
        next.unshift({ id: n.id, notif: n, expiresAt: Date.now() + ms });
        if (next.length > 4) next = next.slice(0, 4);
        activeToasts = next;
    }

    function handleIncoming(n) {
        if (!n) return;
        n.tracked = true;

        let map = Object.assign({}, timeMap);
        map[n.id] = Qt.formatDateTime(new Date(), "hh:mm");
        timeMap = map;

        n.closed.connect(() => {
            root.removeToastById(n.id);
        });

        if (!dndEnabled) {
            addToast(n);
        }
    }

    // Освобождаем org.freedesktop.Notifications от swaync, затем поднимаем NotificationServer
    Process {
        id: stopSwayncProc
        command: ["sh", "-c", "systemctl --user stop swaync.service >/dev/null 2>&1 || true; pkill -x swaync >/dev/null 2>&1 || true"]
        onExited: (code, status) => {
            if (!root.server) {
                root.server = serverComponent.createObject(root);
            }
        }
    }

    Component {
        id: serverComponent
        NotificationServer {
            keepOnReload: true
            persistenceSupported: true
            bodySupported: true
            bodyMarkupSupported: false
            actionsSupported: true
            imageSupported: true
            onNotification: n => root.handleIncoming(n)
        }
    }

    Component.onCompleted: {
        stopSwayncProc.running = true;
    }

    // Таймер автоскрытия всплывающих тостов (сами уведомления остаются в панели Dashboard)
    Timer {
        interval: 500
        repeat: true
        running: root.activeToasts.length > 0
        onTriggered: {
            let now = Date.now();
            let next = [];
            let changed = false;
            for (let i = 0; i < root.activeToasts.length; i++) {
                let item = root.activeToasts[i];
                if (item.expiresAt > now) {
                    next.push(item);
                } else {
                    changed = true;
                }
            }
            if (changed) root.activeToasts = next;
        }
    }

    // Всплывающие тосты в правом верхнем углу экрана
    PanelWindow {
        id: toastWindow
        WlrLayershell.namespace: "quickshell-notifications"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.exclusionMode: ExclusionMode.Ignore

        anchors {
            top: true
            right: true
        }
        margins {
            top: 52
            right: 14
        }

        implicitWidth: 340
        implicitHeight: Math.max(10, toastCol.implicitHeight + 4)
        visible: root.activeToasts.length > 0
        color: "transparent"

        ColumnLayout {
            id: toastCol
            width: parent.width
            spacing: 8

            Repeater {
                model: root.activeToasts
                delegate: Rectangle {
                    required property var modelData
                    readonly property var notif: modelData.notif
                    readonly property bool isCritical: notif && notif.urgency === NotificationUrgency.Critical

                    Layout.fillWidth: true
                    Layout.preferredHeight: tCol.implicitHeight + 18
                    radius: 14
                    color: Theme.popupBg
                    border.color: isCritical ? Theme.accent : Theme.borderColor
                    border.width: isCritical ? 2 : 1.5

                    ColumnLayout {
                        id: tCol
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: root.icBell
                                color: Theme.accent
                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: (notif && notif.appName) ? notif.appName : "Уведомление"
                                color: Theme.accent
                                font { family: "JetBrainsMono Nerd Font Propo"; weight: 700; pixelSize: 11 }
                            }
                            Text {
                                text: root.icClose
                                color: tCloseM.containsMouse ? Theme.textPrimary : Theme.textMuted
                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 }
                                MouseArea {
                                    id: tCloseM
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.removeToastById(modelData.id)
                                }
                            }
                        }

                        Text {
                            visible: !!(notif && notif.summary)
                            Layout.fillWidth: true
                            text: (notif && notif.summary) ? notif.summary : ""
                            color: Theme.textPrimary
                            font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 12 }
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: !!(notif && notif.body)
                            Layout.fillWidth: true
                            text: (notif && notif.body) ? notif.body : ""
                            color: Theme.textMuted
                            font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            visible: !!(notif && notif.actions && notif.actions.length > 0)
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 6

                            Repeater {
                                model: (notif && notif.actions) ? notif.actions : []
                                delegate: Rectangle {
                                    required property var modelData
                                    implicitWidth: actTxt.implicitWidth + 14
                                    height: 24
                                    radius: 6
                                    color: actM.containsMouse ? Theme.hoverBg : Theme.cardBg
                                    border.color: Theme.borderColor; border.width: 1
                                    Text {
                                        id: actTxt
                                        anchors.centerIn: parent
                                        text: modelData.text || "Открыть"
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 }
                                    }
                                    MouseArea {
                                        id: actM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            modelData.invoke();
                                            root.removeToastById(notif.id);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        onClicked: root.removeToastById(modelData.id)
                    }
                }
            }
        }
    }
}

// Component: Workspace - Отображает список рабочих столов Hyprland с единой слитной анимацией перехода
import Quickshell
import QtQuick
import "theme"
import QtQuick.Layouts
import Quickshell.Hyprland

Item {
    id: root

    implicitWidth: wsRow.implicitWidth
    implicitHeight: wsRow.implicitHeight

    readonly property int activeIndex: {
        let id = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1;
        return Math.max(0, Math.min(9, id - 1));
    }

    property int prevIndex: activeIndex
    property real startLeft: 0
    property real startRight: 0
    property real targetLeft: 0
    property real targetRight: 0
    property real animProgress: 1.0
    property bool initialized: false

    function smoothstep(u) {
        let x = Math.max(0.0, Math.min(1.0, u));
        return x * x * (3.0 - 2.0 * x);
    }

    readonly property bool movingRight: targetLeft >= startLeft
    readonly property real leadP: smoothstep(animProgress / 0.68)
    readonly property real trailP: smoothstep((animProgress - 0.16) / 0.84)

    readonly property real leftEdge: initialized
        ? (movingRight
            ? startLeft + (targetLeft - startLeft) * trailP
            : startLeft + (targetLeft - startLeft) * leadP)
        : 0

    readonly property real rightEdge: initialized
        ? (movingRight
            ? startRight + (targetRight - startRight) * leadP
            : startRight + (targetRight - startRight) * trailP)
        : 0

    readonly property real pillHeight: {
        if (!initialized || animProgress >= 1.0 || animProgress <= 0.0)
            return 24.0;
        let dip = Math.pow(Math.sin(Math.PI * animProgress), 0.85);
        return 24.0 - 18.5 * dip;
    }

    function switchToWorkspace(targetId) {
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + targetId + "\" })");
        } else {
            Hyprland.dispatch("workspace " + targetId);
        }
    }

    function animateToIndex(idx, instant) {
        let btn = wsRepeater.itemAt(idx);
        if (!btn || btn.width <= 0) return;

        let tLeft = btn.x;
        let tRight = btn.x + btn.width;

        if (instant || !initialized) {
            flowAnim.stop();
            startLeft = tLeft;
            startRight = tRight;
            targetLeft = tLeft;
            targetRight = tRight;
            animProgress = 1.0;
            initialized = true;
            prevIndex = idx;
            gooCanvas.requestPaint();
            return;
        }

        if (idx === prevIndex && !flowAnim.running) {
            startLeft = tLeft;
            startRight = tRight;
            targetLeft = tLeft;
            targetRight = tRight;
            animProgress = 1.0;
            gooCanvas.requestPaint();
            return;
        }

        let curLeft = leftEdge;
        let curRight = rightEdge;
        flowAnim.stop();

        startLeft = curLeft;
        startRight = curRight;
        targetLeft = tLeft;
        targetRight = tRight;
        prevIndex = idx;

        animProgress = 0.0;
        flowAnim.start();
    }

    onActiveIndexChanged: animateToIndex(activeIndex, false)
    onAnimProgressChanged: gooCanvas.requestPaint()

    Component.onCompleted: {
        Qt.callLater(() => animateToIndex(activeIndex, true));
    }

    // Единая слитная анимация: сужение, перелёт и раскрытие происходят одним непрерывным движением
    NumberAnimation {
        id: flowAnim
        target: root
        property: "animProgress"
        from: 0.0
        to: 1.0
        duration: 280
        easing.type: Easing.InOutCubic
    }

    // Непрерывный индикатор перехода позади номеров рабочих столов
    Canvas {
        id: gooCanvas
        anchors.fill: parent
        visible: root.initialized && root.rightEdge > root.leftEdge
        z: 0

        Connections {
            target: Theme
            function onHighlightChanged() { gooCanvas.requestPaint(); }
        }

        onPaint: {
            let ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            let x1 = root.leftEdge;
            let x2 = root.rightEdge;
            let w = x2 - x1;
            let h = root.pillHeight;
            if (w <= 1 || h <= 0.5) return;

            let topY = (height - h) / 2;
            let r = h / 2;

            ctx.fillStyle = Theme.highlight.toString();
            ctx.beginPath();
            ctx.roundedRect(x1, topY, w, h, r, r);
            ctx.fill();
        }
    }

    // [WorkspaceRowLayout] Строка контейнера рабочих столов Hyprland
    RowLayout {
        id: wsRow
        spacing: 6 // Промежуток между кнопками рабочих столов
        z: 1

        // [WorkspaceRepeater] Повторитель для создания 10 кнопок рабочих столов
        Repeater {
            id: wsRepeater
            model: 10 // Количество рабочих столов в модели

            // [WorkspaceButton] Кнопка отдельного рабочего стола
            Item {
                id: wsButton
                required property int index // Индекс элемента в повторителе (0-9)

                property var ws: (Hyprland.workspaces && Hyprland.workspaces.values)
                    ? Hyprland.workspaces.values.find(w => w.id === index + 1)
                    : null
                property bool isActive: Hyprland.focusedWorkspace
                    ? (Hyprland.focusedWorkspace.id === (index + 1))
                    : false
                property bool occupied: ws !== undefined && ws !== null

                implicitWidth: label.implicitWidth + 14 // Ширина кнопки зависит от ширины текста
                implicitHeight: 30                      // Удобная высота кликабельной зоны

                onXChanged: {
                    if (isActive && !flowAnim.running)
                        root.animateToIndex(index, true);
                }
                onWidthChanged: {
                    if (isActive && !flowAnim.running)
                        root.animateToIndex(index, true);
                }

                // Лёгкая подсветка при наведении на неактивный воркспейс
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width
                    height: 24
                    radius: 12
                    color: (!wsButton.isActive && wsMouse.containsMouse)
                        ? Qt.rgba(Theme.highlight.r, Theme.highlight.g, Theme.highlight.b, 0.18)
                        : "transparent"
                    Behavior on color { ColorAnimation { duration: 100 } }
                }

                // [WorkspaceLabel] Текст номера рабочего стола на кнопке
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: wsButton.index + 1
                    color: wsButton.isActive
                        ? Theme.textPrimary
                        : (wsMouse.containsMouse ? Theme.textPrimary : Theme.textMuted)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    font {
                        family: "SF Mono"
                        pixelSize: 17
                        weight: wsButton.isActive ? 700 : 500
                    }
                }

                // [WorkspaceMouseArea] Область клика по кнопке рабочего стола
                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.switchToWorkspace(wsButton.index + 1)
                }
            }
        }
    }

    // Прокрутка колёсиком мыши по пилюле для быстрого переключения воркспейсов
    WheelHandler {
        onWheel: event => {
            let cur = root.activeIndex + 1;
            if (event.angleDelta.y > 0 && cur > 1) {
                root.switchToWorkspace(cur - 1);
            } else if (event.angleDelta.y < 0 && cur < 10) {
                root.switchToWorkspace(cur + 1);
            }
        }
    }
}

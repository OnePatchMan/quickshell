import QtQuick
import Quickshell
import Quickshell.Hyprland

PanelWindow {
    id: toplevel

    anchors {
        top: true
        left: true
        right: true
    }

    PopupWindow {
        anchor.window: toplevel
        anchor.rect.x: parentWindow.width / 2 - width / 2
        anchor.rect.y: parentWindow.height
        width: 500
        height: 500
        visible: true
    }
}
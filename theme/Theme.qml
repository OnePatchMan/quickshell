pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: theme

    // Strictly 8 colors extracted by wallpal from current wallpaper
    property color color0: "#090d13"
    property color color1: "#242d3d"
    property color color2: "#3e495c"
    property color color3: "#4f5a6c"
    property color color4: "#6c7686"
    property color color5: "#8993a1"
    property color color6: "#bbc1cb"
    property color color7: "#f4f5f8"

    property color background: "#010102"
    property color surface: "#242d3d"
    property color border: "#3e495c"
    property color muted: "#657183"
    property color accent: "#8993a1"
    property color accentAlt: "#bbc1cb"
    property color highlight: "#bbc1cb"
    property color foreground: "#f4f5f8"

    // Translucent dark panel & card surfaces with high text readability
    readonly property color panelBg: Qt.rgba(background.r, background.g, background.b, 0.86)
    readonly property color popupBg: Qt.rgba(background.r, background.g, background.b, 0.90)
    readonly property color cardBg: Qt.rgba(surface.r, surface.g, surface.b, 0.92)
    readonly property color cardAltBg: Qt.rgba(surface.r, surface.g, surface.b, 0.96)
    readonly property color hoverBg: Qt.rgba(border.r, border.g, border.b, 0.72)
    readonly property color borderColor: Qt.rgba(border.r, border.g, border.b, 0.72)
    readonly property color borderBright: Qt.rgba(accent.r, accent.g, accent.b, 0.90)
    readonly property color dimOverlay: Qt.rgba(background.r, background.g, background.b, 0.50)
    readonly property color textPrimary: foreground
    readonly property color textSecondary: highlight
    readonly property color textMuted: muted

    function applyJson(raw) {
        try {
            var data = JSON.parse(raw);
            if (data.colors && data.colors.length >= 8) {
                color0 = data.colors[0];
                color1 = data.colors[1];
                color2 = data.colors[2];
                color3 = data.colors[3];
                color4 = data.colors[4];
                color5 = data.colors[5];
                color6 = data.colors[6];
                color7 = data.colors[7];
            }
            if (data.surface) surface = data.surface;
            if (data.border) border = data.border;
            if (data.terminal_theme) {
                var t = data.terminal_theme;
                if (t.background) background = t.background;
                if (t.foreground) foreground = t.foreground;
                if (t.muted) muted = t.muted;
                if (t.accent) accent = t.accent;
                if (t.accent_alt) accentAlt = t.accent_alt;
                if (t.highlight) highlight = t.highlight;
            } else {
                if (data.background) background = data.background;
                if (data.foreground) foreground = data.foreground;
                if (data.muted) muted = data.muted;
                if (data.accent) accent = data.accent;
            }
        } catch (e) {}
    }

    property var _paletteWatcher: FileView {
        id: paletteWatcher
        path: Quickshell.env("HOME") + "/.config/wallpicker/palette.json"
        preload: true
        watchChanges: true
        onLoaded: theme.applyJson(paletteWatcher.text() || "")
        onFileChanged: {
            reload();
            theme.applyJson(paletteWatcher.text() || "");
        }
    }
}

// Component: ControlCenter - Тонкая вертикальная боковая панель до низа экрана (по клику на логотип)
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Bluetooth
import Quickshell.Networking
import "theme"

PanelWindow {
    id: root

    WlrLayershell.namespace: "quickshell-controlcenter"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
    }

    margins {
        top: 50
        bottom: 12
        left: 14
    }

    implicitWidth: 276
    visible: false
    color: "transparent"

    property bool open: false
    property bool opening: false

    // Раскрывающиеся секции
    property bool wifiExpanded: false
    property bool btExpanded: false
    property bool pkgExpanded: false
    property var pskTargetNet: null

    // Подтверждение опасных действий питания ("" | "reboot" | "poweroff")
    property string armedPowerAction: ""

    // Телеметрия (sysinfo.sh)
    property int cpuUsage: 0
    property int ramUsage: 0
    property string ramUsedStr: "0.0"
    property string ramTotalStr: "0.0"
    property int gpuUsage: 0
    property int cpuTemp: 0
    property int gpuTemp: 0
    property int nvmeTemp: 0
    property int mbTemp: 0
    property string uptimeStr: "0 ч 0 мин"
    property bool sysBatAvailable: false
    property int sysBatLevel: 0
    property bool sysBatCharging: false

    // Наушники (headset_battery.py + Bluetooth fallback)
    property bool headsetScriptAvail: false
    property string headsetScriptName: ""
    property int headsetScriptLevel: 0
    property bool headsetScriptCharging: false
    property bool headsetHasLive: false
    property int headsetMisses: 0

    // Яркость
    property int brightness: 50

    // Пакеты
    property int pacmanCount: 0
    property int yayCount: 0
    property var pacmanList: []
    property var yayList: []
    property bool checkingUpdates: false

    // Трей (выбранная иконка по ПКМ)
    property var selectedTrayItem: null

    // Иконки (Nerd Font v3 через String.fromCodePoint)
    readonly property string icLock: String.fromCodePoint(0xF033E)      // 󰌾
    readonly property string icReboot: String.fromCodePoint(0xF0709)    // 󰜉
    readonly property string icPower: String.fromCodePoint(0xF0425)     // 󰐥
    readonly property string icWifiOn: String.fromCodePoint(0xF05A9)    // 󰖩
    readonly property string icWifiOff: String.fromCodePoint(0xF05AA)   // 󰖪
    readonly property string icBtOn: String.fromCodePoint(0xF00AF)      // 󰂯
    readonly property string icBtConn: String.fromCodePoint(0xF00B1)    // 󰂱
    readonly property string icBtOff: String.fromCodePoint(0xF00B2)     // 󰂲
    readonly property string icUp: String.fromCodePoint(0xF0143)        // 󰅃
    readonly property string icDown: String.fromCodePoint(0xF0140)      // 󰅀
    readonly property string icCheck: String.fromCodePoint(0xF012C)     // 󰄬
    readonly property string icHeadset: String.fromCodePoint(0xF02CB)   // 󰋋
    readonly property string icBolt: String.fromCodePoint(0xF140B)      // 󱐋
    readonly property string icBat: String.fromCodePoint(0xF0079)       // 󰁹
    readonly property string icBatChg: String.fromCodePoint(0xF0084)    // 󰂄
    readonly property string icVolMute: String.fromCodePoint(0xF0E08)   // 󰸈
    readonly property string icVolNone: String.fromCodePoint(0xF0581)   // 󰖁
    readonly property string icVolLow: String.fromCodePoint(0xF0580)    // 󰖀
    readonly property string icVolHigh: String.fromCodePoint(0xF057E)   // 󰕾
    readonly property string icSunLow: String.fromCodePoint(0xF00DE)    // 󰃞
    readonly property string icSunMid: String.fromCodePoint(0xF00DF)    // 󰃟
    readonly property string icSunHigh: String.fromCodePoint(0xF00E0)   // 󰃠
    readonly property string icCpu: String.fromCodePoint(0xF035B)       // 󰍛
    readonly property string icGpu: String.fromCodePoint(0xF08AE)       // 󰢮
    readonly property string icRam: String.fromCodePoint(0xF061A)       // 󰘚
    readonly property string icTemp: String.fromCodePoint(0xF050F)      // 󰔏
    readonly property string icPacman: String.fromCodePoint(0xF0BAF)    // 󰮯
    readonly property string icArch: String.fromCodePoint(0xF08C7)      // 󰣇
    readonly property string icRefresh: String.fromCodePoint(0xF0450)   // 󰑐

    // Аудио Pipewire
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool audioReady: sink && sink.ready
    readonly property bool audioMuted: audioReady && sink.audio.muted
    readonly property int audioVol: audioReady ? Math.round(sink.audio.volume * 100) : 0

    PwObjectTracker {
        objects: [root.sink]
    }

    // Bluetooth устройства и адаптер
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btEnabled: btAdapter ? btAdapter.enabled : false
    readonly property var btDevices: Bluetooth.devices ? Bluetooth.devices.values : []
    readonly property var connectedBtDevice: {
        for (let i = 0; i < btDevices.length; i++) {
            if (btDevices[i] && btDevices[i].connected)
                return btDevices[i];
        }
        return null;
    }

    // Bluetooth гарнитура (резервный источник заряда)
    readonly property var btHeadsetDevice: {
        for (let i = 0; i < btDevices.length; i++) {
            let dev = btDevices[i];
            if (!dev || !dev.connected || !dev.batteryAvailable) continue;
            let icon = (dev.icon || "").toLowerCase();
            let name = ((dev.name || "") + " " + (dev.deviceName || "")).toLowerCase();
            if (icon.indexOf("head") !== -1 || icon.indexOf("audio") !== -1
                || name.indexOf("head") !== -1 || name.indexOf("buds") !== -1
                || name.indexOf("pods") !== -1 || name.indexOf("wh-") !== -1
                || name.indexOf("wf-") !== -1) {
                return dev;
            }
        }
        return null;
    }

    readonly property bool headsetAvailable: headsetScriptAvail || btHeadsetDevice !== null
    readonly property int headsetLevel: headsetScriptAvail
        ? headsetScriptLevel
        : (btHeadsetDevice ? Math.max(0, Math.min(100, Math.round(btHeadsetDevice.battery * 100))) : 0)
    readonly property string headsetName: headsetScriptAvail
        ? headsetScriptName
        : (btHeadsetDevice ? (btHeadsetDevice.name || btHeadsetDevice.deviceName || "Наушники") : "")
    readonly property bool headsetCharging: headsetScriptAvail ? headsetScriptCharging : false

    // Wi-Fi устройство и сети
    readonly property var wifiDevice: {
        let devs = Networking.devices ? Networking.devices.values : [];
        for (let i = 0; i < devs.length; i++) {
            if (devs[i] && devs[i].type === DeviceType.Wifi)
                return devs[i];
        }
        return null;
    }
    readonly property var wifiNetworks: {
        if (!wifiDevice || !wifiDevice.networks) return [];
        let list = wifiDevice.networks.values.slice();
        list.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return (b.signalStrength || 0) - (a.signalStrength || 0);
        });
        return list.slice(0, 8);
    }
    readonly property var activeWifiNetwork: {
        for (let i = 0; i < wifiNetworks.length; i++) {
            if (wifiNetworks[i] && wifiNetworks[i].connected)
                return wifiNetworks[i];
        }
        return null;
    }

    readonly property var combinedUpdates: {
        let out = [];
        for (let i = 0; i < pacmanList.length; i++) out.push({ source: "pacman", line: pacmanList[i] });
        for (let j = 0; j < yayList.length; j++) out.push({ source: "yay", line: yayList[j] });
        return out;
    }

    function toggle() {
        if (open) close();
        else openPanel();
    }

    function openPanel() {
        open = true;
        visible = true;
        opening = false;
        armedPowerAction = "";
        selectedTrayItem = null;
        Qt.callLater(() => opening = true);
        refreshAll();
        panelContainer.forceActiveFocus();
    }

    function close() {
        open = false;
        opening = false;
        wifiExpanded = false;
        btExpanded = false;
        pkgExpanded = false;
        pskTargetNet = null;
        armedPowerAction = "";
        selectedTrayItem = null;
        if (wifiDevice) wifiDevice.scannerEnabled = false;
        closeTimer.restart();
    }

    function refreshAll() {
        if (!sysinfoProc.running) sysinfoProc.running = true;
        if (!brightGetProc.running) brightGetProc.running = true;
        if (!headsetProc.running) headsetProc.running = true;
    }

    function setBrightness(val, immediate) {
        let v = Math.max(5, Math.min(100, Math.round(val)));
        brightness = v;
        if (immediate) {
            brightApplyTimer.stop();
            applyBrightness();
        } else {
            brightApplyTimer.restart();
        }
    }

    function applyBrightness() {
        brightSetProc.command = ["/home/dagai/.config/quickshell/scripts/brightness.sh", "set", brightness.toString()];
        brightSetProc.running = true;
    }

    function parseSysinfo(raw) {
        let str = (raw || "").trim();
        let s = str.indexOf("{");
        let e = str.lastIndexOf("}");
        if (s === -1 || e <= s) return;
        try {
            let d = JSON.parse(str.substring(s, e + 1));
            if (d.cpu !== undefined) cpuUsage = d.cpu;
            if (d.ram !== undefined) ramUsage = d.ram;
            if (d.ram_used !== undefined) ramUsedStr = d.ram_used;
            if (d.ram_total !== undefined) ramTotalStr = d.ram_total;
            if (d.gpu !== undefined) gpuUsage = d.gpu;
            if (d.cpu_temp !== undefined) cpuTemp = d.cpu_temp;
            if (d.gpu_temp !== undefined) gpuTemp = d.gpu_temp;
            if (d.nvme_temp !== undefined) nvmeTemp = d.nvme_temp;
            if (d.mb_temp !== undefined) mbTemp = d.mb_temp;
            if (d.uptime) uptimeStr = d.uptime;
            if (d.battery) {
                sysBatAvailable = !!d.battery.available;
                sysBatLevel = parseInt(d.battery.level) || 0;
                sysBatCharging = !!d.battery.charging;
            }
        } catch (err) {}
    }

    function parseHeadset(raw, fromCache) {
        let trimmed = (raw || "").trim();
        if (!trimmed) return;
        try {
            let d = JSON.parse(trimmed);
            if (fromCache) {
                if (headsetHasLive) return;
                let nowSec = Date.now() / 1000;
                if (d && d.available && d.ts && (nowSec - d.ts) < 120) {
                    headsetScriptAvail = true;
                    headsetScriptName = d.name || "Наушники";
                    headsetScriptLevel = Math.max(0, Math.min(100, parseInt(d.level) || 0));
                    headsetScriptCharging = !!d.charging;
                }
                return;
            }
            headsetHasLive = true;
            if (d && d.available) {
                headsetMisses = 0;
                headsetScriptAvail = true;
                headsetScriptName = d.name || "Наушники";
                headsetScriptLevel = Math.max(0, Math.min(100, parseInt(d.level) || 0));
                headsetScriptCharging = !!d.charging;
            } else if (headsetScriptAvail) {
                headsetMisses++;
                if (headsetMisses >= 2) {
                    headsetScriptAvail = false;
                }
            }
        } catch (err) {}
    }

    function parseUpdates(raw) {
        let trimmed = (raw || "").trim();
        if (!trimmed) return;
        try {
            let d = JSON.parse(trimmed);
            if (!d) return;
            pacmanCount = Math.max(0, parseInt(d.pacman) || 0);
            yayCount = Math.max(0, parseInt(d.yay) || 0);
            pacmanList = Array.isArray(d.pacman_list) ? d.pacman_list : [];
            yayList = Array.isArray(d.yay_list) ? d.yay_list : [];
        } catch (err) {}
    }

    function triggerPowerAction(action) {
        if (action === "lock") {
            close();
            lockProc.running = true;
            return;
        }
        if (armedPowerAction === action) {
            armedPowerAction = "";
            close();
            if (action === "reboot") rebootProc.running = true;
            else if (action === "poweroff") poweroffProc.running = true;
        } else {
            armedPowerAction = action;
            powerArmResetTimer.restart();
        }
    }

    function findQuitEntry() {
        if (!trayMenuOpener.children) return null;
        let entries = trayMenuOpener.children.values;
        let patterns = ["выйти", "выход", "quit", "exit", "закрыть", "завершить", "close"];
        for (let p = 0; p < patterns.length; p++) {
            for (let i = 0; i < entries.length; i++) {
                let entry = entries[i];
                if (!entry || entry.isSeparator || entry.hasChildren || !entry.enabled) continue;
                let t = (entry.text || "").toLowerCase();
                if (t.indexOf(patterns[p]) !== -1) return entry;
            }
        }
        return null;
    }

    Timer { id: closeTimer; interval: 170; onTriggered: root.visible = false }
    Timer { id: powerArmResetTimer; interval: 3000; onTriggered: root.armedPowerAction = "" }
    Timer { id: brightApplyTimer; interval: 180; onTriggered: root.applyBrightness() }

    Timer {
        interval: 1500
        repeat: true
        running: root.visible && root.open
        onTriggered: {
            if (!sysinfoProc.running) sysinfoProc.running = true;
        }
    }

    Timer {
        interval: 900000
        repeat: true
        running: true
        onTriggered: {
            if (!updatesProc.running) {
                root.checkingUpdates = true;
                updatesProc.running = true;
            }
        }
    }

    Component.onCompleted: {
        if (!updatesProc.running) {
            root.checkingUpdates = true;
            updatesProc.running = true;
        }
    }

    FileView {
        id: headsetCacheView
        path: "/tmp/qs_headset_battery.json"
        preload: true
        watchChanges: true
        onLoaded: root.parseHeadset(headsetCacheView.text() || "", true)
        onFileChanged: {
            reload();
            root.parseHeadset(headsetCacheView.text() || "", true);
        }
    }

    FileView {
        id: updatesCacheView
        path: "/tmp/qs_updates.json"
        preload: true
        watchChanges: true
        onLoaded: root.parseUpdates(updatesCacheView.text() || "")
        onFileChanged: {
            reload();
            root.parseUpdates(updatesCacheView.text() || "");
        }
    }

    QsMenuOpener {
        id: trayMenuOpener
        menu: root.selectedTrayItem ? root.selectedTrayItem.menu : null
    }

    Process {
        id: sysinfoProc
        command: ["/home/dagai/.config/quickshell/scripts/sysinfo.sh"]
        stdout: StdioCollector { onStreamFinished: root.parseSysinfo(text) }
    }
    Process {
        id: headsetProc
        command: ["/home/dagai/.config/quickshell/scripts/headset_battery.py"]
        stdout: StdioCollector { onStreamFinished: root.parseHeadset(text, false) }
    }
    Process {
        id: brightGetProc
        command: ["/home/dagai/.config/quickshell/scripts/brightness.sh", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (brightApplyTimer.running) return;
                let v = parseInt(text.trim());
                if (!isNaN(v) && v >= 0 && v <= 100) root.brightness = v;
            }
        }
    }
    Process { id: brightSetProc; command: ["/home/dagai/.config/quickshell/scripts/brightness.sh", "set", "50"] }
    Process {
        id: updatesProc
        command: ["/home/dagai/.config/quickshell/scripts/check_updates.py"]
        stdout: StdioCollector { onStreamFinished: root.parseUpdates(text) }
        onExited: (code, status) => { root.checkingUpdates = false; }
    }
    Process { id: lockProc; command: ["hyprlock"] }
    Process { id: rebootProc; command: ["systemctl", "reboot"] }
    Process { id: poweroffProc; command: ["systemctl", "poweroff"] }
    Process { id: killTrayProc; command: ["true"] }

    Item {
        id: panelContainer
        anchors.fill: parent
        clip: true
        focus: true
        Keys.onEscapePressed: root.close()

        Rectangle {
            id: panelBg
            width: parent.width
            height: parent.height
            radius: 18
            color: Theme.popupBg
            border.color: Theme.borderColor
            border.width: 2

            x: root.opening ? 0 : -width - 16
            opacity: root.opening ? 1.0 : 0.0

            Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Flickable {
                id: flick
                anchors.fill: parent
                anchors.margins: 10
                contentWidth: width
                contentHeight: Math.max(height, contentCol.implicitHeight)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: contentCol
                    width: flick.width
                    height: flick.contentHeight
                    spacing: 8

                    // 1. ПРОФИЛЬ И КНОПКИ ПИТАНИЯ
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: headerCol.implicitHeight + 16
                        radius: 12
                        color: Theme.cardBg
                        border.color: Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: headerCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    width: 32; height: 32; radius: 16
                                    color: Theme.surface
                                    border.color: Theme.accent
                                    border.width: 1.5
                                    Image {
                                        anchors.centerIn: parent
                                        source: Qt.resolvedUrl("archqs.png")
                                        width: 20; height: 20
                                        fillMode: Image.PreserveAspectFit
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        text: Quickshell.env("USER") || "dagai"
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font Propo"; weight: 700; pixelSize: 13 }
                                    }
                                    Text {
                                        text: "up " + root.uptimeStr
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font Propo"; weight: 500; pixelSize: 10 }
                                    }
                                }
                            }

                            // 3 кнопки в ряд: Блок / Рестарт / Выкл
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true; height: 28; radius: 8
                                    color: lockBtnM.containsMouse ? Theme.hoverBg : Theme.surface
                                    border.color: Theme.borderColor; border.width: 1
                                    RowLayout {
                                        anchors.centerIn: parent; spacing: 4
                                        Text { text: root.icLock; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 } }
                                        Text { text: "Блок"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 10 } }
                                    }
                                    MouseArea {
                                        id: lockBtnM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.triggerPowerAction("lock")
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; height: 28; radius: 8
                                    color: root.armedPowerAction === "reboot" ? Theme.accent : (rebBtnM.containsMouse ? Theme.hoverBg : Theme.surface)
                                    border.color: root.armedPowerAction === "reboot" ? Theme.borderBright : Theme.borderColor
                                    border.width: 1
                                    RowLayout {
                                        anchors.centerIn: parent; spacing: 4
                                        Text {
                                            visible: root.armedPowerAction !== "reboot"
                                            text: root.icReboot
                                            color: Theme.accent
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                        }
                                        Text {
                                            text: root.armedPowerAction === "reboot" ? "Точно?" : "Рестарт"
                                            color: root.armedPowerAction === "reboot" ? Theme.background : Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 10 }
                                        }
                                    }
                                    MouseArea {
                                        id: rebBtnM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.triggerPowerAction("reboot")
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; height: 28; radius: 8
                                    color: root.armedPowerAction === "poweroff" ? "#a85c60" : (powBtnM.containsMouse ? "#3b1e21" : Theme.surface)
                                    border.color: powBtnM.containsMouse || root.armedPowerAction === "poweroff" ? "#7a373d" : Theme.borderColor
                                    border.width: 1
                                    RowLayout {
                                        anchors.centerIn: parent; spacing: 4
                                        Text {
                                            visible: root.armedPowerAction !== "poweroff"
                                            text: root.icPower
                                            color: "#e07a7e"
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                        }
                                        Text {
                                            text: root.armedPowerAction === "poweroff" ? "Точно?" : "Выкл"
                                            color: root.armedPowerAction === "poweroff" ? Theme.background : Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 10 }
                                        }
                                    }
                                    MouseArea {
                                        id: powBtnM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.triggerPowerAction("poweroff")
                                    }
                                }
                            }
                        }
                    }

                    // 2. WI-FI (компактная строка + раскрытие списка)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: wifiBlockCol.implicitHeight + 12
                        radius: 12
                        color: Networking.wifiEnabled ? Theme.cardAltBg : Theme.cardBg
                        border.color: Networking.wifiEnabled ? Theme.accent : Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: wifiBlockCol
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                spacing: 8

                                Rectangle {
                                    width: 30; height: 30; radius: 8
                                    color: Networking.wifiEnabled ? Theme.accent : Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: Networking.wifiEnabled ? root.icWifiOn : root.icWifiOff
                                        color: Networking.wifiEnabled ? Theme.background : Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        text: "Wi-Fi"
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 12 }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: !Networking.wifiEnabled
                                            ? "Выключен"
                                            : (root.activeWifiNetwork ? root.activeWifiNetwork.name : "Не подключен")
                                        color: Networking.wifiEnabled ? Theme.textSecondary : Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                    }
                                }

                                Rectangle {
                                    width: 26; height: 26; radius: 7
                                    color: wifiExpM.containsMouse ? Theme.hoverBg : Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.wifiExpanded ? root.icUp : root.icDown
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 }
                                    }
                                    MouseArea {
                                        id: wifiExpM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.wifiExpanded = !root.wifiExpanded;
                                            if (root.wifiExpanded) root.btExpanded = false;
                                            if (root.wifiDevice) root.wifiDevice.scannerEnabled = root.wifiExpanded;
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                visible: root.wifiExpanded
                                Layout.fillWidth: true
                                spacing: 3

                                Text {
                                    visible: root.wifiNetworks.length === 0
                                    text: Networking.wifiEnabled ? "Поиск сетей..." : "Wi-Fi выключен"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                    Layout.margins: 4
                                }

                                Repeater {
                                    model: root.wifiNetworks
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26
                                        radius: 6
                                        color: netRowM.containsMouse ? Theme.hoverBg : (modelData.connected ? Theme.surface : "transparent")

                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; spacing: 6
                                            Text {
                                                text: modelData.connected ? root.icCheck : root.icWifiOn
                                                color: modelData.connected ? Theme.accent : Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                            }
                                            Text {
                                                Layout.fillWidth: true; elide: Text.ElideRight
                                                text: modelData.name || "Скрытая сеть"
                                                color: modelData.connected ? Theme.textPrimary : Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font Propo"; weight: modelData.connected ? 600 : 400; pixelSize: 11 }
                                            }
                                            Text {
                                                text: Math.round((modelData.signalStrength || 0) * 100) + "%"
                                                color: Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 10 }
                                            }
                                        }

                                        MouseArea {
                                            id: netRowM
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (modelData.connected) {
                                                    modelData.disconnect();
                                                } else if (modelData.known || modelData.security === WifiSecurityType.Open) {
                                                    root.pskTargetNet = null;
                                                    modelData.connect();
                                                } else {
                                                    root.pskTargetNet = modelData;
                                                }
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    visible: root.pskTargetNet !== null
                                    Layout.fillWidth: true
                                    spacing: 4

                                    TextField {
                                        id: pskField
                                        Layout.fillWidth: true
                                        placeholderText: "Пароль: " + (root.pskTargetNet ? root.pskTargetNet.name : "")
                                        echoMode: TextInput.Password
                                        color: Theme.textPrimary
                                        placeholderTextColor: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                        background: Rectangle {
                                            color: Theme.surface; radius: 6; border.color: Theme.borderBright; border.width: 1
                                        }
                                        onAccepted: {
                                            if (root.pskTargetNet && text.length > 0) {
                                                root.pskTargetNet.connectWithPsk(text);
                                                root.pskTargetNet = null;
                                                text = "";
                                            }
                                        }
                                    }

                                    Rectangle {
                                        width: 28; height: 26; radius: 6
                                        color: Theme.accent
                                        Text {
                                            anchors.centerIn: parent
                                            text: root.icCheck
                                            color: Theme.background
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 }
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.pskTargetNet && pskField.text.length > 0) {
                                                    root.pskTargetNet.connectWithPsk(pskField.text);
                                                    root.pskTargetNet = null;
                                                    pskField.text = "";
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 3. BLUETOOTH (компактная строка + раскрытие устройств)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: btBlockCol.implicitHeight + 12
                        radius: 12
                        color: root.btEnabled ? Theme.cardAltBg : Theme.cardBg
                        border.color: root.btEnabled ? Theme.accent : Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: btBlockCol
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                spacing: 8

                                Rectangle {
                                    width: 30; height: 30; radius: 8
                                    color: root.btEnabled ? Theme.accent : Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.btEnabled ? root.icBtOn : root.icBtOff
                                        color: root.btEnabled ? Theme.background : Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.btAdapter) root.btAdapter.enabled = !root.btAdapter.enabled;
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        text: "Bluetooth"
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 12 }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: !root.btEnabled
                                            ? "Выключен"
                                            : (root.connectedBtDevice ? (root.connectedBtDevice.name || root.connectedBtDevice.deviceName) : "Не подключен")
                                        color: root.btEnabled ? Theme.textSecondary : Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                    }
                                }

                                Rectangle {
                                    width: 26; height: 26; radius: 7
                                    color: btExpM.containsMouse ? Theme.hoverBg : Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.btExpanded ? root.icUp : root.icDown
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 }
                                    }
                                    MouseArea {
                                        id: btExpM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.btExpanded = !root.btExpanded;
                                            if (root.btExpanded) {
                                                root.wifiExpanded = false;
                                                if (root.wifiDevice) root.wifiDevice.scannerEnabled = false;
                                            }
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                visible: root.btExpanded
                                Layout.fillWidth: true
                                spacing: 3

                                Text {
                                    visible: root.btDevices.length === 0
                                    text: "Нет сопряжённых устройств"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                    Layout.margins: 4
                                }

                                Repeater {
                                    model: root.btDevices
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26
                                        radius: 6
                                        color: btRowM.containsMouse ? Theme.hoverBg : (modelData.connected ? Theme.surface : "transparent")

                                        RowLayout {
                                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; spacing: 6
                                            Text {
                                                text: modelData.connected ? root.icBtConn : root.icBtOn
                                                color: modelData.connected ? Theme.accent : Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                            }
                                            Text {
                                                Layout.fillWidth: true; elide: Text.ElideRight
                                                text: modelData.name || modelData.deviceName || modelData.address
                                                color: modelData.connected ? Theme.textPrimary : Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font Propo"; weight: modelData.connected ? 600 : 400; pixelSize: 11 }
                                            }
                                            Text {
                                                visible: modelData.connected && modelData.batteryAvailable
                                                text: Math.round((modelData.battery || 0) * 100) + "%"
                                                color: Theme.accentAlt
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 600 }
                                            }
                                        }

                                        MouseArea {
                                            id: btRowM
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: modelData.connected = !modelData.connected
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 4. ЗАРЯД (Наушники и системная батарея)
                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.headsetAvailable || root.sysBatAvailable
                        Layout.preferredHeight: visible ? (batCol.implicitHeight + 14) : 0
                        radius: 12
                        color: Theme.cardBg
                        border.color: Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: batCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            ColumnLayout {
                                visible: root.headsetAvailable
                                Layout.fillWidth: true
                                spacing: 4

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text { text: root.icHeadset; color: Theme.accent; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15 } }
                                    Text {
                                        Layout.fillWidth: true; elide: Text.ElideRight
                                        text: root.headsetName || "Наушники"
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 11 }
                                    }
                                    Text {
                                        text: root.headsetCharging ? (root.headsetLevel + "% " + root.icBolt) : (root.headsetLevel + "%")
                                        color: root.headsetLevel <= 15 && !root.headsetCharging ? Theme.accentAlt : Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font"; weight: 700; pixelSize: 11 }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; height: 5; radius: 2.5; color: Theme.surface
                                    Rectangle {
                                        width: Math.max(4, parent.width * (root.headsetLevel / 100))
                                        height: parent.height; radius: 2.5
                                        color: root.headsetLevel <= 15 && !root.headsetCharging ? Theme.accentAlt : Theme.accent
                                    }
                                }
                            }

                            RowLayout {
                                visible: root.sysBatAvailable
                                Layout.fillWidth: true
                                spacing: 6
                                Text { text: root.sysBatCharging ? root.icBatChg : root.icBat; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15 } }
                                Text { Layout.fillWidth: true; text: "Аккумулятор"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 11 } }
                                Text { text: root.sysBatLevel + "%"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; weight: 700; pixelSize: 11 } }
                            }
                        }
                    }

                    // 5. ГРОМКОСТЬ И ЯРКОСТЬ (Стилизованные слайдеры)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: slidersCol.implicitHeight + 16
                        radius: 12
                        color: Theme.cardBg
                        border.color: Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: slidersCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8

                            // Громкость
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    width: 26; height: 26; radius: 7
                                    color: muteBtnM.containsMouse ? Theme.hoverBg : Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: !root.audioReady ? root.icVolNone : (root.audioMuted || root.audioVol === 0 ? root.icVolMute : (root.audioVol < 50 ? root.icVolLow : root.icVolHigh))
                                        color: root.audioMuted ? Theme.accentAlt : Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 15 }
                                    }
                                    MouseArea {
                                        id: muteBtnM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.audioReady) root.sink.audio.muted = !root.sink.audio.muted;
                                        }
                                    }
                                }

                                Slider {
                                    id: volSlider
                                    Layout.fillWidth: true
                                    implicitHeight: 20
                                    from: 0; to: 100; stepSize: 1
                                    value: root.audioVol
                                    enabled: root.audioReady
                                    onMoved: {
                                        if (root.audioReady) {
                                            root.sink.audio.volume = value / 100.0;
                                            if (value > 0 && root.sink.audio.muted) root.sink.audio.muted = false;
                                        }
                                    }
                                    background: Rectangle {
                                        x: volSlider.leftPadding
                                        y: volSlider.topPadding + volSlider.availableHeight / 2 - height / 2
                                        width: volSlider.availableWidth
                                        height: 6
                                        radius: 3
                                        color: Theme.surface
                                        Rectangle {
                                            width: volSlider.visualPosition * parent.width
                                            height: parent.height
                                            radius: 3
                                            color: root.audioMuted ? Theme.textMuted : Theme.accent
                                        }
                                    }
                                    handle: Rectangle {
                                        x: volSlider.leftPadding + volSlider.visualPosition * (volSlider.availableWidth - width)
                                        y: volSlider.topPadding + volSlider.availableHeight / 2 - height / 2
                                        width: 14; height: 14; radius: 7
                                        color: Theme.textPrimary
                                        border.color: Theme.accent
                                        border.width: 2
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 34
                                    horizontalAlignment: Text.AlignRight
                                    text: root.audioMuted ? "Mute" : (root.audioVol + "%")
                                    color: root.audioMuted ? Theme.accentAlt : Theme.textPrimary
                                    font { family: "JetBrainsMono Nerd Font"; weight: 600; pixelSize: 11 }
                                }
                            }

                            // Яркость
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    width: 26; height: 26; radius: 7
                                    color: Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.brightness <= 25 ? root.icSunLow : (root.brightness <= 60 ? root.icSunMid : root.icSunHigh)
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 15 }
                                    }
                                }

                                Slider {
                                    id: brightSlider
                                    Layout.fillWidth: true
                                    implicitHeight: 20
                                    from: 5; to: 100; stepSize: 1
                                    value: root.brightness
                                    onMoved: root.setBrightness(value, false)
                                    onPressedChanged: {
                                        if (!pressed) root.setBrightness(value, true);
                                    }
                                    background: Rectangle {
                                        x: brightSlider.leftPadding
                                        y: brightSlider.topPadding + brightSlider.availableHeight / 2 - height / 2
                                        width: brightSlider.availableWidth
                                        height: 6
                                        radius: 3
                                        color: Theme.surface
                                        Rectangle {
                                            width: brightSlider.visualPosition * parent.width
                                            height: parent.height
                                            radius: 3
                                            color: Theme.accentAlt
                                        }
                                    }
                                    handle: Rectangle {
                                        x: brightSlider.leftPadding + brightSlider.visualPosition * (brightSlider.availableWidth - width)
                                        y: brightSlider.topPadding + brightSlider.availableHeight / 2 - height / 2
                                        width: 14; height: 14; radius: 7
                                        color: Theme.textPrimary
                                        border.color: Theme.accentAlt
                                        border.width: 2
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 34
                                    horizontalAlignment: Text.AlignRight
                                    text: root.brightness + "%"
                                    color: Theme.textPrimary
                                    font { family: "JetBrainsMono Nerd Font"; weight: 600; pixelSize: 11 }
                                }
                            }
                        }
                    }

                    // 6. НАГРУЗКА И ТЕМПЕРАТУРА
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: statsCol.implicitHeight + 16
                        radius: 12
                        color: Theme.cardBg
                        border.color: Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: statsCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 5

                            Rectangle {
                                Layout.fillWidth: true; height: 28; radius: 7; color: Theme.surface
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                                    Text { text: root.icCpu; color: Theme.accent; font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 } }
                                    Text { text: "CPU"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 11 } }
                                    Item { Layout.fillWidth: true }
                                    Text { text: root.cpuUsage + "%"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; weight: 700; pixelSize: 11 } }
                                    Text { text: root.cpuTemp + "°C"; color: root.cpuTemp > 80 ? Theme.accentAlt : Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; weight: 600; pixelSize: 11 } }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true; height: 28; radius: 7; color: Theme.surface
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                                    Text { text: root.icGpu; color: Theme.accent; font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 } }
                                    Text { text: "GPU"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 11 } }
                                    Item { Layout.fillWidth: true }
                                    Text { text: root.gpuUsage + "%"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; weight: 700; pixelSize: 11 } }
                                    Text { text: root.gpuTemp + "°C"; color: root.gpuTemp > 80 ? Theme.accentAlt : Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; weight: 600; pixelSize: 11 } }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true; height: 28; radius: 7; color: Theme.surface
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                                    Text { text: root.icRam; color: Theme.highlight; font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 } }
                                    Text { text: "RAM"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 11 } }
                                    Item { Layout.fillWidth: true }
                                    Text { text: root.ramUsage + "%"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; weight: 700; pixelSize: 11 } }
                                    Text { text: root.ramUsedStr + "/" + root.ramTotalStr + "G"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; pixelSize: 10 } }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true; height: 28; radius: 7; color: Theme.surface
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                                    Text { text: root.icTemp; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 } }
                                    Text { text: "SSD / MB"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 11 } }
                                    Item { Layout.fillWidth: true }
                                    Text { text: root.nvmeTemp + "° / " + root.mbTemp + "°"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; weight: 600; pixelSize: 11 } }
                                }
                            }
                        }
                    }

                    // 7. ПАКЕТЫ (pacman и yay)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: pkgCol.implicitHeight + 14
                        radius: 12
                        color: Theme.cardBg
                        border.color: Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: pkgCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text { text: root.icPacman; color: root.pacmanCount > 0 ? Theme.accent : Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 } }
                                Text { text: root.pacmanCount.toString(); color: root.pacmanCount > 0 ? Theme.textPrimary : Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; weight: 700; pixelSize: 12 } }

                                Text { text: "·"; color: Theme.textMuted }

                                Text { text: root.icArch; color: root.yayCount > 0 ? Theme.accent : Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 } }
                                Text { text: root.yayCount.toString(); color: root.yayCount > 0 ? Theme.textPrimary : Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; weight: 700; pixelSize: 12 } }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    width: 24; height: 24; radius: 6
                                    color: pkgRefM.containsMouse ? Theme.hoverBg : Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.icRefresh
                                        color: root.checkingUpdates ? Theme.textMuted : Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                    }
                                    MouseArea {
                                        id: pkgRefM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!updatesProc.running) {
                                                root.checkingUpdates = true;
                                                updatesProc.running = true;
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: root.combinedUpdates.length > 0
                                    width: 24; height: 24; radius: 6
                                    color: pkgExpM.containsMouse ? Theme.hoverBg : Theme.surface
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.pkgExpanded ? root.icUp : root.icDown
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                    }
                                    MouseArea {
                                        id: pkgExpM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.pkgExpanded = !root.pkgExpanded
                                    }
                                }
                            }

                            ListView {
                                visible: root.pkgExpanded && root.combinedUpdates.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: visible ? Math.min(120, contentHeight) : 0
                                clip: true
                                spacing: 3
                                model: root.combinedUpdates
                                delegate: Rectangle {
                                    required property var modelData
                                    width: ListView.view.width
                                    height: 22
                                    radius: 5
                                    color: Theme.surface
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; spacing: 5
                                        Text {
                                            text: modelData.source === "pacman" ? root.icPacman : root.icArch
                                            color: Theme.accent
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 11 }
                                        }
                                        Text {
                                            Layout.fillWidth: true; elide: Text.ElideMiddle
                                            text: modelData.line
                                            color: Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Гибкий разделитель, чтобы панель красиво заполняла всю высоту до низа экрана
                    Item {
                        Layout.fillHeight: true
                        Layout.minimumHeight: 4
                    }

                    // 8. СИСТЕМНЫЙ ТРЕЙ ВНИЗУ БОКОВОЙ ПАНЕЛИ
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: trayCol.implicitHeight + 16
                        radius: 12
                        color: Theme.cardBg
                        border.color: Theme.borderColor
                        border.width: 1

                        ColumnLayout {
                            id: trayCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "Системный трей"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 11 }
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    visible: SystemTray.items.values.length === 0
                                    text: "Пусто"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8
                                visible: SystemTray.items.values.length > 0

                                Repeater {
                                    model: SystemTray.items
                                    delegate: Item {
                                        id: trayDelegate
                                        required property var modelData
                                        width: 28; height: 28

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 7
                                            color: (root.selectedTrayItem === trayDelegate.modelData || trayItemM.containsMouse) ? Theme.hoverBg : Theme.surface
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            width: 18; height: 18
                                            source: trayDelegate.modelData.icon
                                            fillMode: Image.PreserveAspectFit
                                        }

                                        MouseArea {
                                            id: trayItemM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                            onClicked: mouse => {
                                                if (mouse.button === Qt.RightButton) {
                                                    root.selectedTrayItem = (root.selectedTrayItem === trayDelegate.modelData) ? null : trayDelegate.modelData;
                                                } else if (mouse.button === Qt.MiddleButton) {
                                                    trayDelegate.modelData.secondaryActivate();
                                                    root.close();
                                                } else {
                                                    trayDelegate.modelData.activate();
                                                    root.close();
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                visible: root.selectedTrayItem !== null
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true; elide: Text.ElideRight
                                    text: root.selectedTrayItem ? (root.selectedTrayItem.tooltipTitle || root.selectedTrayItem.id || "Приложение") : ""
                                    color: Theme.textPrimary
                                    font { family: "JetBrainsMono Nerd Font Propo"; weight: 600; pixelSize: 10 }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Rectangle {
                                        Layout.fillWidth: true; height: 24; radius: 6
                                        color: trayOpenM.containsMouse ? Theme.hoverBg : Theme.surface
                                        Text { anchors.centerIn: parent; text: "Открыть"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                                        MouseArea {
                                            id: trayOpenM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.selectedTrayItem) root.selectedTrayItem.activate();
                                                root.close();
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true; height: 24; radius: 6
                                        color: trayMenuM.containsMouse ? Theme.hoverBg : Theme.surface
                                        Text { anchors.centerIn: parent; text: "Меню"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                                        MouseArea {
                                            id: trayMenuM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.selectedTrayItem) root.selectedTrayItem.secondaryActivate();
                                                root.close();
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true; height: 24; radius: 6
                                        color: trayQuitM.containsMouse ? "#3b1e21" : Theme.surface
                                        Text { anchors.centerIn: parent; text: "Выйти"; color: "#e07a7e"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                                        MouseArea {
                                            id: trayQuitM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.selectedTrayItem) {
                                                    let q = root.findQuitEntry();
                                                    if (q) {
                                                        q.triggered();
                                                    } else {
                                                        let t = "";
                                                        if (root.selectedTrayItem.tooltipTitle) t = root.selectedTrayItem.tooltipTitle.toLowerCase();
                                                        else if (root.selectedTrayItem.id) t = root.selectedTrayItem.id.split("_")[0].toLowerCase();
                                                        if (t) {
                                                            killTrayProc.command = ["killall", t];
                                                            killTrayProc.running = true;
                                                        }
                                                    }
                                                }
                                                root.selectedTrayItem = null;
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
    }
}

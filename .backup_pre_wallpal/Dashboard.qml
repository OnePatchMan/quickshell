// Component: Dashboard - Полноэкранное меню-дашборд в стиле Bento Grid с палитрой системы
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

PanelWindow {
    id: root

    // WlrLayershell: Overlay поверх всех окон и панели
    WlrLayershell.namespace: "quickshell-dashboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opening ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    
    // Игнорируем исключительные зоны панели, чтобы окно покрывало весь экран
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    // Эффект фонового размытия Wayland
    BackgroundEffect.blurRegion: Region {}

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: false

    // Состояние открытия/закрытия
    property bool opening: false

    // Данные датчиков загрузки и температур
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
    property bool readingMode: false

    // Аудио и микрофон через Pipewire
    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audioSource: Pipewire.defaultAudioSource

    readonly property bool isAudioMuted: audioSink && audioSink.audio ? audioSink.audio.muted : false
    readonly property int audioVol: audioSink && audioSink.audio ? Math.round(audioSink.audio.volume * 100) : 0

    readonly property bool isMicMuted: audioSource && audioSource.audio ? audioSource.audio.muted : false
    readonly property int micVol: audioSource && audioSource.audio ? Math.round(audioSource.audio.volume * 100) : 0

    PwObjectTracker {
        objects: [
            root.audioSink,
            root.audioSource
        ]
    }

    // [MprisPlayer] Управление медиа и переключение источников
    property string selectedPlayerId: ""

    // Звуковая волна и отслеживание позиции трека
    readonly property bool isPlaying: root.player ? (root.player.playbackState === MprisPlaybackState.Playing) : false
    property real knownTrackLength: 0
    property real baseTrackLength: 0
    property string currentTrackTitle: ""
    property string currentTrackUrl: ""
    property int posTickCount: 0

    function checkYouTubeUrl() {
        if (!root.player || !root.player.metadata) return;
        let url = root.player.metadata["xesam:url"] || "";
        if (url && (url.indexOf("youtube.com/watch") !== -1 || url.indexOf("youtu.be/") !== -1)) {
            if (url !== root.currentTrackUrl) {
                root.currentTrackUrl = url;
                ytLengthProcess.command = ["/home/dagai/.config/quickshell/scripts/yt_length.sh", url];
                ytLengthProcess.running = true;
            }
        }
    }

    function updateTrackLength() {
        if (!player) return;
        if (baseTrackLength > 0) {
            knownTrackLength = baseTrackLength;
            return;
        }
        if (player.lengthSupported) {
            let l = getCleanSeconds(player.length);
            if (l > 0) {
                knownTrackLength = l;
                return;
            }
        }
        if (player.metadata && player.metadata["mpris:length"]) {
            let ml = getCleanSeconds(player.metadata["mpris:length"]);
            if (ml > 0) {
                knownTrackLength = ml;
                return;
            }
        }
    }

    function getCleanSeconds(val) {
        if (!val || isNaN(val) || val <= 0) return 0;
        if (val > 500000) return val / 1000000.0;
        if (val > 50000) return val / 1000.0;
        return val;
    }

    function formatTime(sec) {
        if (!sec || isNaN(sec) || sec <= 0) return "0:00";
        let s = Math.floor(sec);
        let m = Math.floor(s / 60);
        s = s % 60;
        let h = Math.floor(m / 60);
        m = m % 60;
        if (h > 0) {
            return h + ":" + (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
        }
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
    }

    readonly property real trackLength: {
        if (baseTrackLength > 0) return baseTrackLength;
        if (root.player && root.player.lengthSupported) {
            let l = root.getCleanSeconds(root.player.length);
            if (l > 0) return l;
        }
        if (root.player && root.player.metadata && root.player.metadata["mpris:length"]) {
            let ml = root.getCleanSeconds(root.player.metadata["mpris:length"]);
            if (ml > 0) return ml;
        }
        if (knownTrackLength > 0) return knownTrackLength;
        return 0;
    }

    property real trackPosition: 0
    property bool isSeeking: false

    // Позиция для отображения (корректно обрабатывает циклы повтора YouTube MSE)
    readonly property real displayPosition: {
        let pos = root.trackPosition;
        let len = root.trackLength;
        if (len > 0) {
            if (pos >= len) {
                let rem = pos % len;
                return rem >= 0 ? rem : 0;
            }
            return Math.max(0, pos);
        }
        return Math.max(0, pos);
    }

    function sendSeek(sec) {
        if (!root.player) return;
        let p = root.getPlayerParam();
        if (p) {
            seekProcess.command = ["playerctl", "-p", p, "position", sec.toFixed(1)];
        } else {
            seekProcess.command = ["playerctl", "position", sec.toFixed(1)];
        }
        seekProcess.running = true;

        if (root.player.canSeek && root.player.positionSupported) {
            try {
                root.player.position = sec;
            } catch(e) {}
        }
    }

    function seekToRatio(ratio) {
        if (!root.player || root.trackLength <= 0) return;
        let targetSec = Math.max(0, Math.min(root.trackLength, ratio * root.trackLength));
        root.trackPosition = targetSec;
        root.sendSeek(targetSec);
    }

    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onPositionChanged() {
            if (root.player && !root.isSeeking) {
                let p = root.getCleanSeconds(root.player.position);
                if (p > 0) {
                    if (p > root.trackPosition || (root.trackPosition > 5.0 && p < 2.0) || Math.abs(p - root.trackPosition) > 3.0) {
                        root.trackPosition = p;
                    }
                }
                root.updateTrackLength();
            }
        }
        function onLengthChanged() {
            root.updateTrackLength();
        }
        function onMetadataChanged() {
            root.checkYouTubeUrl();
            root.updateTrackLength();
        }
        function onTrackTitleChanged() {
            let newTitle = (root.player && root.player.trackTitle) ? root.player.trackTitle : "";
            if (newTitle !== root.currentTrackTitle) {
                root.currentTrackTitle = newTitle;
                root.currentTrackUrl = "";
                root.baseTrackLength = 0;
                root.knownTrackLength = 0;
                root.trackPosition = 0;
            }
            root.checkYouTubeUrl();
            root.updateTrackLength();
        }
        function onPlaybackStateChanged() {
            if (root.player && !root.isSeeking) {
                let p = root.getCleanSeconds(root.player.position);
                if (p > 0 && Math.abs(p - root.trackPosition) > 2.0) root.trackPosition = p;
                root.checkYouTubeUrl();
                root.updateTrackLength();
            }
        }
    }

    Timer {
        id: posTimer
        interval: 500
        repeat: true
        running: root.visible && root.opening && root.isPlaying
        onTriggered: {
            if (root.player) {
                root.checkYouTubeUrl();
                root.updateTrackLength();
                if (!root.isSeeking) {
                    let cur = root.getCleanSeconds(root.player.position);
                    let len = root.trackLength;

                    if (cur > 0) {
                        if (cur < root.trackPosition - 2.5 || (root.trackPosition > 5.0 && cur < 2.0)) {
                            root.trackPosition = cur;
                        } else if (cur > root.trackPosition) {
                            root.trackPosition = cur;
                        } else {
                            root.trackPosition = root.trackPosition + 0.5;
                        }
                    } else {
                        root.trackPosition = root.trackPosition + 0.5;
                    }

                    if (len > 0 && root.trackPosition >= len) {
                        root.trackPosition = root.trackPosition % len;
                    }
                }
            }
        }
    }

    // Фаза анимации бегущей звуковой волны (строго зациклена: 0 -> 2*PI с целочисленными гармониками)
    Item {
        id: waveAnim
        property real phase: 0
    }

    // Таймер обновления фазы волны с умеренной частотой (~13 FPS)
    // Устраняет 144 FPS непрерывный рендер-луп композитора Hyprland и снижает нагрузку до <1-2%
    Timer {
        id: waveTimer
        interval: 75
        repeat: true
        running: root.isPlaying && root.opening && root.visible
        onTriggered: {
            waveAnim.phase = (waveAnim.phase + 0.147) % (Math.PI * 2);
        }
    }

    function getPlayerId(p) {
        if (!p) return "";
        return p.dbusName || p.identity || p.desktopEntry || "";
    }

    function getPlayerDisplayName(p) {
        if (!p) return "Медиа";
        let id = (p.identity || p.desktopEntry || p.dbusName || "").toLowerCase();
        if (id.indexOf("spotify") !== -1) return "Spotify";
        if (id.indexOf("firefox") !== -1) return "Firefox";
        if (id.indexOf("chrome") !== -1 || id.indexOf("chromium") !== -1) return "Chrome";
        if (id.indexOf("mpv") !== -1) return "MPV";
        if (id.indexOf("vlc") !== -1) return "VLC";
        return p.identity || p.desktopEntry || "Плеер";
    }

    function getPlayerIcon(p) {
        if (!p) return "󰝚";
        let id = (p.identity || p.desktopEntry || p.dbusName || "").toLowerCase();
        if (id.indexOf("spotify") !== -1) return "󰓇";
        if (id.indexOf("firefox") !== -1) return "󰈹";
        if (id.indexOf("chrome") !== -1 || id.indexOf("chromium") !== -1) return "󰊯";
        if (id.indexOf("telegram") !== -1) return "󰀂";
        if (id.indexOf("mpv") !== -1 || id.indexOf("vlc") !== -1) return "󰕼";
        return "󰝚";
    }

    function selectPlayer(p) {
        if (!p) return;
        selectedPlayerId = getPlayerId(p);
    }

    function cyclePlayerSource() {
        let list = availablePlayers;
        if (list.length <= 1) return;
        let curr = player ? getPlayerId(player) : "";
        let idx = -1;
        for (let i = 0; i < list.length; i++) {
            if (getPlayerId(list[i]) === curr) {
                idx = i;
                break;
            }
        }
        let nextIdx = (idx + 1) % list.length;
        selectedPlayerId = getPlayerId(list[nextIdx]);
    }

    readonly property var availablePlayers: {
        if (!Mpris.players || !Mpris.players.values) return [];
        let res = [];
        let seen = {};
        let list = Mpris.players.values;
        for (let i = 0; i < list.length; i++) {
            let p = list[i];
            if (p && (p.identity || p.desktopEntry || p.dbusName)) {
                let id = getPlayerId(p);
                if (!seen[id]) {
                    seen[id] = true;
                    res.push(p);
                }
            }
        }
        return res;
    }

    readonly property var player: {
        let list = availablePlayers;
        if (list.length === 0) return null;

        // 1. Проверяем выбранный вручную плеер
        if (selectedPlayerId !== "") {
            for (let i = 0; i < list.length; i++) {
                if (getPlayerId(list[i]) === selectedPlayerId) {
                    return list[i];
                }
            }
        }

        // 2. Ищем плеер, который прямо сейчас воспроизводит звук (Playing)
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].playbackState === MprisPlaybackState.Playing) return list[i];
        }

        // 3. Ищем Spotify
        for (let i = 0; i < list.length; i++) {
            let id = (list[i].identity || "").toLowerCase();
            let de = (list[i].desktopEntry || "").toLowerCase();
            if (id.indexOf("spotify") !== -1 || de.indexOf("spotify") !== -1) return list[i];
        }

        // 4. Первый доступный плеер
        return list[0];
    }

    // [Actions] Управление окном
    function open() {
        visible = true;
        opening = true;
        checkYouTubeUrl();
        updateTrackLength();
        if (player) {
            let cur = getCleanSeconds(player.position);
            if (cur > 0) trackPosition = cur;
        }
        if (!trackInfoProcess.running) trackInfoProcess.running = true;
        sysinfoProcess.running = true;
        readingModeProcess.running = true;
        bentoContainer.forceActiveFocus();
    }

    function toggleReadingMode() {
        readingToggleProcess.running = true;
    }

    function close() {
        opening = false;
        closeTimer.restart();
    }

    function toggle() {
        if (visible && opening) {
            close();
        } else {
            open();
        }
    }

    function toggleAudioMute() {
        if (audioSink && audioSink.audio) {
            audioSink.audio.muted = !audioSink.audio.muted;
        } else {
            muteSinkProcess.running = true;
        }
    }

    function toggleMicMute() {
        if (audioSource && audioSource.audio) {
            audioSource.audio.muted = !audioSource.audio.muted;
        } else {
            muteSourceProcess.running = true;
        }
    }

    function getPlayerParam() {
        if (!player) return "";
        if (player.dbusName) {
            return player.dbusName.replace(/^org\.mpris\.MediaPlayer2\./, "");
        }
        return player.identity || player.desktopEntry || "";
    }

    // Управление воспроизведением (нативно + таргетированный вызов playerctl)
    function togglePlayPause() {
        let handled = false;
        if (player && player.canTogglePlaying) {
            try {
                player.togglePlaying();
                handled = true;
            } catch(e) {}
        }
        if (!handled) {
            let p = getPlayerParam();
            if (p) {
                playPauseProcess.command = ["playerctl", "-p", p, "play-pause"];
            } else {
                playPauseProcess.command = ["playerctl", "play-pause"];
            }
            playPauseProcess.running = true;
        }
    }

    function playNext() {
        let handled = false;
        if (player && player.canGoNext) {
            try {
                player.next();
                handled = true;
            } catch(e) {}
        }
        if (!handled) {
            let p = getPlayerParam();
            if (p) {
                nextProcess.command = ["playerctl", "-p", p, "next"];
            } else {
                nextProcess.command = ["playerctl", "next"];
            }
            nextProcess.running = true;
        }
    }

    function playPrevious() {
        let handled = false;
        if (player && player.canGoPrevious) {
            try {
                player.previous();
                handled = true;
            } catch(e) {}
        }
        if (!handled) {
            let p = getPlayerParam();
            if (p) {
                prevProcess.command = ["playerctl", "-p", p, "previous"];
            } else {
                prevProcess.command = ["playerctl", "previous"];
            }
            prevProcess.running = true;
        }
    }

    function toggleShuffle() {
        if (player && player.shuffleSupported) {
            try { player.shuffle = !player.shuffle; } catch(e) {}
        }
        let p = getPlayerParam();
        if (p) {
            shuffleProcess.command = ["playerctl", "-p", p, "shuffle", "toggle"];
        } else {
            shuffleProcess.command = ["playerctl", "shuffle", "toggle"];
        }
        shuffleProcess.running = true;
    }

    function cycleLoop() {
        if (player && player.loopSupported) {
            try {
                if (player.loopState === MprisLoopState.None) player.loopState = MprisLoopState.Playlist;
                else if (player.loopState === MprisLoopState.Playlist) player.loopState = MprisLoopState.Track;
                else player.loopState = MprisLoopState.None;
            } catch(e) {}
        }
        let p = getPlayerParam();
        if (p) {
            loopProcess.command = ["playerctl", "-p", p, "loop", "Track"];
        } else {
            loopProcess.command = ["playerctl", "loop", "Track"];
        }
        loopProcess.running = true;
    }

    // Разбор системных показателей
    function parseSysinfo(raw) {
        if (!raw) return;
        let str = raw.trim();
        let start = str.indexOf("{");
        let end = str.lastIndexOf("}");
        if (start === -1 || end === -1 || end <= start) return;
        try {
            let s = JSON.parse(str.substring(start, end + 1));
            if (s) {
                if (s.cpu !== undefined) root.cpuUsage = s.cpu;
                if (s.ram !== undefined) root.ramUsage = s.ram;
                if (s.ram_used !== undefined) root.ramUsedStr = s.ram_used;
                if (s.ram_total !== undefined) root.ramTotalStr = s.ram_total;
                if (s.gpu !== undefined) root.gpuUsage = s.gpu;
                if (s.cpu_temp !== undefined) root.cpuTemp = s.cpu_temp;
                if (s.gpu_temp !== undefined) root.gpuTemp = s.gpu_temp;
                if (s.nvme_temp !== undefined) root.nvmeTemp = s.nvme_temp;
                if (s.mb_temp !== undefined) root.mbTemp = s.mb_temp;
                if (s.uptime) root.uptimeStr = s.uptime;
            }
        } catch (e) {
            console.log("parseSysinfo error:", e);
        }
    }

    Timer {
        id: closeTimer
        interval: 180
        onTriggered: {
            root.visible = false;
        }
    }

    Timer {
        id: statsTimer
        interval: 1500
        repeat: true
        running: root.visible
        onTriggered: {
            if (!sysinfoProcess.running) {
                sysinfoProcess.running = true;
            }
        }
    }

    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }

    Process {
        id: sysinfoProcess
        command: ["/home/dagai/.config/quickshell/scripts/sysinfo.sh"]
        stdout: StdioCollector {
            id: sysinfoOut
            onTextChanged: root.parseSysinfo(text)
        }
        onExited: (code, status) => {
            root.parseSysinfo(sysinfoOut.text);
        }
    }

    // Системные процессы
    Process { id: muteSinkProcess; command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"] }
    Process { id: muteSourceProcess; command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"] }
    Process { id: poweroffProcess; command: ["systemctl", "poweroff"] }
    Process { id: rebootProcess; command: ["systemctl", "reboot"] }
    Process { id: lockProcess; command: ["hyprlock"] }
    Process {
        id: readingModeProcess
        command: ["/home/dagai/.config/quickshell/scripts/reading_mode.sh", "status"]
        stdout: StdioCollector {
            onTextChanged: root.readingMode = (text.trim() === "1")
        }
    }
    Process {
        id: readingToggleProcess
        command: ["/home/dagai/.config/quickshell/scripts/reading_mode.sh", "toggle"]
        stdout: StdioCollector {
            onTextChanged: root.readingMode = (text.trim() === "1")
        }
    }

    // Универсальные MPRIS процессы
    Process { id: playPauseProcess; command: ["playerctl", "play-pause"] }
    Process { id: nextProcess; command: ["playerctl", "next"] }
    Process { id: prevProcess; command: ["playerctl", "previous"] }
    Process { id: shuffleProcess; command: ["playerctl", "shuffle", "toggle"] }
    Process { id: loopProcess; command: ["playerctl", "loop", "Track"] }
    Process {
        id: ytLengthProcess
        command: ["/home/dagai/.config/quickshell/scripts/yt_length.sh", ""]
        stdout: StdioCollector {
            onTextChanged: {
                if (!text) return;
                let val = parseFloat(text.trim());
                if (!isNaN(val) && val > 0) {
                    root.baseTrackLength = val;
                    root.knownTrackLength = val;
                }
            }
        }
    }
    Process {
        id: trackInfoProcess
        command: ["playerctl", "-a", "metadata", "--format", "{{playerName}} {{mpris:length}}"]
        stdout: StdioCollector {
            onTextChanged: {
                if (!text || root.baseTrackLength > 0) return;
                let lines = text.trim().split("\n");
                let curP = root.getPlayerParam().toLowerCase();
                for (let i = 0; i < lines.length; i++) {
                    let parts = lines[i].trim().split(/\s+/);
                    if (parts.length >= 2) {
                        let pName = parts[0].toLowerCase();
                        if (!curP || pName.indexOf(curP) !== -1 || curP.indexOf(pName) !== -1) {
                            let len = parseFloat(parts[1]);
                            if (!isNaN(len) && len > 0) {
                                let cleanLen = root.getCleanSeconds(len);
                                if (cleanLen > 0 && root.knownTrackLength <= 0) {
                                    root.knownTrackLength = cleanLen;
                                }
                            }
                            break;
                        }
                    }
                }
            }
        }
    }
    Process { id: seekProcess; command: ["playerctl", "position", "0"] }

    // [Backdrop] Размывающий темный фон на весь экран
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "#6b08080a"
        opacity: root.opening ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // [BentoContainer] Главная сетка карточек Bento Grid (по центру экрана)
    Item {
        id: bentoContainer
        anchors.centerIn: parent
        width: 1120
        height: 440

        scale: root.opening ? 1.0 : 0.94
        opacity: root.opening ? 1.0 : 0.0

        Behavior on scale {
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Закрытие по Escape
        focus: true
        Keys.onEscapePressed: root.close()

        // Равномерное мягкое свечение/тень вокруг всего дашборда для эффекта парения
        RectangularGlow {
            anchors.fill: parent
            glowRadius: 26
            spread: 0.12
            color: "#80000000"
            cornerRadius: 36
            cached: true
        }

        RowLayout {
            anchors.fill: parent
            spacing: 14

            // ==========================================
            // 1. ЛЕВАЯ КОЛОНКА (Профиль + Ресурсы)
            // ==========================================
            ColumnLayout {
                Layout.preferredWidth: 250
                Layout.fillHeight: true
                spacing: 14

                // [Card: Profile]
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 180

                    // Равномерная размытая тень со всех сторон
                    RectangularGlow {
                        anchors.fill: parent
                        glowRadius: 14
                        spread: 0.12
                        color: "#77000000"
                        cornerRadius: 24
                        cached: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: "#d918191a"
                        border.color: "#1e1e1b"
                        border.width: 1.2

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 8

                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                width: 68; height: 68
                                radius: 34
                                color: "#22211e"
                                border.color: "#705A55"
                                border.width: 2.5

                                Image {
                                    anchors.centerIn: parent
                                    source: Qt.resolvedUrl("archqs.png")
                                    width: 44; height: 44
                                    fillMode: Image.PreserveAspectFit
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: Quickshell.env("USER") || "dagai"
                                color: "#E0DFDD"
                                font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 17; weight: 700 }
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 6
                                Rectangle { width: 7; height: 7; radius: 3.5; color: "#705A55" }
                                Text {
                                    text: "@archlinux"
                                    color: "#8E8B84"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12 }
                                }
                            }
                        }
                    }
                }

                // [Card: Resources] Шкалы ЦП (#F9EDD0), ОЗУ (#676a6e), ГПУ (#645C58), SSD
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Равномерная размытая тень со всех сторон
                    RectangularGlow {
                        anchors.fill: parent
                        glowRadius: 14
                        spread: 0.12
                        color: "#77000000"
                        cornerRadius: 24
                        cached: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: "#d918191a"
                        border.color: "#1e1e1b"
                        border.width: 1.2

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 10

                            Text {
                                text: "Ресурсы системы"
                                color: "#CFD2D6"
                                font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 13; weight: 700 }
                            }

                            // ЦП (#F9EDD0)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "󰍛"; color: "#F9EDD0"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 } }
                                Rectangle {
                                    Layout.fillWidth: true; height: 10; radius: 5; color: "#22211e"
                                    Rectangle {
                                        width: Math.max(parent.width * (root.cpuUsage / 100), 5); height: parent.height; radius: 5
                                        color: "#F9EDD0"
                                        Behavior on width { NumberAnimation { duration: 300 } }
                                    }
                                }
                                Text {
                                    text: root.cpuUsage + "%"
                                    color: "#F9EDD0"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.weight: 700
                                    Layout.preferredWidth: 30
                                }
                            }

                            // ОЗУ (#676a6e)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "󰘚"; color: "#676a6e"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 } }
                                Rectangle {
                                    Layout.fillWidth: true; height: 10; radius: 5; color: "#22211e"
                                    Rectangle {
                                        width: Math.max(parent.width * (root.ramUsage / 100), 5); height: parent.height; radius: 5
                                        color: "#676a6e"
                                        Behavior on width { NumberAnimation { duration: 300 } }
                                    }
                                }
                                Text {
                                    text: root.ramUsage + "%"
                                    color: "#676a6e"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.weight: 700
                                    Layout.preferredWidth: 30
                                }
                            }

                            // ГПУ (#645C58)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "󰢮"; color: "#645C58"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 } }
                                Rectangle {
                                    Layout.fillWidth: true; height: 10; radius: 5; color: "#22211e"
                                    Rectangle {
                                        width: Math.max(parent.width * (root.gpuUsage / 100), 5); height: parent.height; radius: 5
                                        color: "#645C58"
                                        Behavior on width { NumberAnimation { duration: 300 } }
                                    }
                                }
                                Text {
                                    text: root.gpuUsage + "%"
                                    color: "#645C58"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.weight: 700
                                    Layout.preferredWidth: 30
                                }
                            }

                            // SSD
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text { text: "󰋊"; color: "#92a4a9"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 } }
                                Rectangle {
                                    Layout.fillWidth: true; height: 10; radius: 5; color: "#22211e"
                                    Rectangle {
                                        width: Math.max(parent.width * (Math.min(root.nvmeTemp, 100) / 100), 5); height: parent.height; radius: 5
                                        color: "#92a4a9"
                                        Behavior on width { NumberAnimation { duration: 300 } }
                                    }
                                }
                                Text {
                                    text: root.nvmeTemp + "°"
                                    color: "#92a4a9"
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 11
                                    font.weight: 700
                                    Layout.preferredWidth: 30
                                }
                            }
                        }
                    }
                }
            }

            // ==========================================
            // 2. ЦЕНТРАЛЬНАЯ КОЛОНКА (Часы + Температуры + Музыка)
            // ==========================================
            ColumnLayout {
                Layout.preferredWidth: 600
                Layout.fillHeight: true
                spacing: 14

                // Верхний ряд: Часы и Температуры (Компактные 140px)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 140
                    Layout.fillHeight: false
                    spacing: 14

                    // [Card: Clock & Uptime]
                    Item {
                        Layout.preferredWidth: 270
                        Layout.fillHeight: true

                        // Равномерная размытая тень со всех сторон
                        RectangularGlow {
                            anchors.fill: parent
                            glowRadius: 14
                            spread: 0.12
                            color: "#77000000"
                            cornerRadius: 24
                            cached: true
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 16
                            color: "#d918191a"
                            border.color: "#1e1e1b"
                            border.width: 1.2

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 4

                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 2
                                    Text {
                                        text: Qt.formatDateTime(sysClock.date, "hh:mm")
                                        color: "#FFFFFF"
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 34; weight: 800 }
                                    }
                                    Text {
                                        text: ":" + Qt.formatDateTime(sysClock.date, "ss")
                                        color: "#705A55"
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 18; weight: 700 }
                                        Layout.alignment: Qt.AlignTop
                                        Layout.topMargin: 3
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Qt.formatDateTime(sysClock.date, "dddd, d MMMM")
                                    color: "#8E8B84"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12; weight: 500 }
                                }

                                Item { Layout.fillHeight: true }

                                // Аптайм плашка
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8
                                    Text { text: "󱎫"; color: "#aa9e8e"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 } }
                                    Text { text: "Время работы: " + root.uptimeStr; color: "#aa9e8e"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12; weight: 600 } }
                                }
                            }
                        }
                    }

                    // [Card: Temperatures]
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // Равномерная размытая тень со всех сторон
                        RectangularGlow {
                            anchors.fill: parent
                            glowRadius: 14
                            spread: 0.12
                            color: "#77000000"
                            cornerRadius: 24
                            cached: true
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 16
                            color: "#d918191a"
                            border.color: "#1e1e1b"
                            border.width: 1.2

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 8

                                RowLayout {
                                    spacing: 8
                                    Text { text: "󰔏"; color: "#aa9e8e"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 17 } }
                                    Text { text: "Температура модулей"; color: "#CFD2D6"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 13; weight: 700 } }
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    // Процессор (#F9EDD0)
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: "#20201d"; border.color: "#2a2924"; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "ЦП"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.cpuTemp + " °C"; color: root.cpuTemp > 85 ? "#a85c60" : "#F9EDD0"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }

                                    // Видеокарта (#645C58)
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: "#20201d"; border.color: "#2a2924"; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "ГПУ"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.gpuTemp + " °C"; color: root.gpuTemp > 85 ? "#a85c60" : "#645C58"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }

                                    // NVMe SSD
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: "#20201d"; border.color: "#2a2924"; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "NVMe"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.nvmeTemp + " °C"; color: root.nvmeTemp > 70 ? "#a85c60" : "#92a4a9"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }

                                    // Материнская плата
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: "#20201d"; border.color: "#2a2924"; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "Плата"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.mbTemp + " °C"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // [Card: Music Player] С обложкой, переключением источников и стильными кнопками
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Равномерная размытая тень со всех сторон
                    RectangularGlow {
                        anchors.fill: parent
                        glowRadius: 14
                        spread: 0.12
                        color: "#77000000"
                        cornerRadius: 24
                        cached: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: "#d918191a"
                        border.color: "#1e1e1b"
                        border.width: 1.2

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 18

                            // Обложка трека / видео (YouTube / Spotify) со скруглёнными краями
                            Rectangle {
                                id: coverCard
                                Layout.preferredWidth: 140
                                Layout.preferredHeight: 140
                                radius: 12
                                color: "#22211e"
                                border.color: "#2d2b27"
                                border.width: 1

                                Item {
                                    id: coverWrapper
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    visible: root.player && root.player.trackArtUrl && coverImg.status === Image.Ready

                                    Image {
                                        id: coverImg
                                        anchors.fill: parent
                                        source: (root.player && root.player.trackArtUrl) ? root.player.trackArtUrl : ""
                                        fillMode: Image.PreserveAspectCrop
                                        visible: false
                                    }

                                    Rectangle {
                                        id: coverMask
                                        anchors.fill: parent
                                        radius: 11
                                        visible: false
                                    }

                                    OpacityMask {
                                        anchors.fill: parent
                                        source: coverImg
                                        maskSource: coverMask
                                    }
                                }

                                // Заглушка если обложки нет
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰝚"
                                    color: "#705A55"
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 44 }
                                    visible: !root.player || !root.player.trackArtUrl || coverImg.status !== Image.Ready
                                }
                            }

                            // Информация и кнопки
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                                // Переключатель источников (Spotify, Firefox, mpv и др.)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: "Источник:"
                                        color: "#8E8B84"
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 }
                                        visible: root.availablePlayers.length > 0
                                    }

                                    Repeater {
                                        model: root.availablePlayers
                                        delegate: Rectangle {
                                            id: srcPill
                                            required property var modelData
                                            required property int index

                                            readonly property bool isSelected: root.player && (root.getPlayerId(root.player) === root.getPlayerId(modelData))
                                            readonly property bool isPlaying: modelData && modelData.playbackState === MprisPlaybackState.Playing

                                            implicitWidth: pillRow.implicitWidth + 16
                                            implicitHeight: 24
                                            radius: 12
                                            color: isSelected ? "#705A55" : (srcMouse.containsMouse ? "#292823" : "#1f1f1c")
                                            border.color: isSelected ? "#8c726c" : (srcMouse.containsMouse ? "#3d3b34" : "#262521")
                                            border.width: 1

                                            Behavior on color { ColorAnimation { duration: 120 } }
                                            Behavior on border.color { ColorAnimation { duration: 120 } }

                                            RowLayout {
                                                id: pillRow
                                                anchors.centerIn: parent
                                                spacing: 6

                                                Text {
                                                    text: root.getPlayerIcon(modelData)
                                                    color: isSelected ? "#FFFFFF" : (isPlaying ? "#7DAA96" : "#8E8B84")
                                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 12 }
                                                }

                                                Text {
                                                    text: root.getPlayerDisplayName(modelData)
                                                    color: isSelected ? "#FFFFFF" : "#CFD2D6"
                                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: isSelected ? 700 : 500 }
                                                }

                                                // Индикатор активности
                                                Rectangle {
                                                    visible: !isSelected && isPlaying
                                                    width: 5; height: 5; radius: 2.5
                                                    color: "#7DAA96"
                                                }
                                            }

                                            MouseArea {
                                                id: srcMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root.selectPlayer(modelData);
                                                }
                                            }
                                        }
                                    }

                                    // Кнопка быстрого переключения источников
                                    Rectangle {
                                        visible: root.availablePlayers.length > 1
                                        width: 24; height: 24
                                        radius: 12
                                        color: cycleM.containsMouse ? "#705A55" : "#1f1f1c"
                                        border.color: cycleM.containsMouse ? "#8c726c" : "#262521"
                                        border.width: 1
                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰑌"
                                            color: cycleM.containsMouse ? "#FFFFFF" : "#705A55"
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                        }

                                        MouseArea {
                                            id: cycleM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.cyclePlayerSource()
                                        }
                                    }

                                    // Если нет запущенных плееров
                                    Text {
                                        text: "󰝚 Нет активных плееров"
                                        color: "#6b6862"
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                        visible: root.availablePlayers.length === 0
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                // Заголовок трека / видео
                                Text {
                                    Layout.fillWidth: true
                                    text: (root.player && root.player.trackTitle) ? root.player.trackTitle : "Нет активного воспроизведения"
                                    color: "#FFFFFF"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 16; weight: 700 }
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                }

                                // Автор / канал
                                Text {
                                    Layout.fillWidth: true
                                    text: (root.player && root.player.trackArtist) ? root.player.trackArtist : "Воспроизведите музыку или видео"
                                    color: "#8E8B84"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 13 }
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Item { Layout.fillHeight: true }

                                // Таймлайн с ровной четкой полосой и плавными прозрачными волнами
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    spacing: 10

                                    // Текущее время трека (с учетом циклов повтора)
                                    Text {
                                        text: root.formatTime(root.displayPosition)
                                        color: "#8E8B84"
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 11; weight: 600 }
                                        Layout.preferredWidth: 38
                                        horizontalAlignment: Text.AlignRight
                                    }

                                    // Интерактивный контейнер таймлайна
                                    Item {
                                        id: waveContainer
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: false

                                        readonly property real progressRatio: root.trackLength > 0 ? Math.min(1.0, Math.max(0.0, root.displayPosition / root.trackLength)) : 0.0

                                        // Аппаратно ускоренная на GPU звуковая волна с мягкой полупрозрачностью
                                        ShaderEffect {
                                            id: waveShader
                                            anchors.fill: parent
                                            property real phase: waveAnim.phase
                                            property real progressRatio: waveContainer.progressRatio
                                            property real isPlaying: root.isPlaying ? 1.0 : 0.0
                                            property real uWidth: parent.width
                                            property real uHeight: parent.height
                                            fragmentShader: Qt.resolvedUrl("shaders/wave.frag.qsb")
                                            visible: waveContainer.progressRatio > 0.005
                                        }

                                        // Ровная четкая полоса: несыгранная часть (темная, жирнее: 6px)
                                        Rectangle {
                                            id: trackBg
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 6
                                            radius: 3
                                            color: "#24221f"
                                            border.color: "#33302b"
                                            border.width: 1
                                        }

                                        // Ровная четкая полоса: сыгранная часть (ЗАМЕТНО СВЕТЛЕЕ, жирнее: 6px)
                                        Rectangle {
                                            id: trackPlayed
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 6
                                            radius: 3
                                            width: Math.max(0, Math.min(parent.width, parent.width * waveContainer.progressRatio))
                                            color: "#EDE0DC"

                                            Behavior on width {
                                                enabled: !root.isSeeking
                                                NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
                                            }
                                        }

                                        // Ползунок на границе пройденной части
                                        Rectangle {
                                            id: playheadThumb
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: Math.max(0, Math.min(parent.width - width, trackPlayed.width - width / 2))
                                            width: waveMouse.containsMouse || root.isSeeking ? 14 : 11
                                            height: width
                                            radius: width / 2
                                            color: "#FFFFFF"
                                            border.color: "#705A55"
                                            border.width: 2.5
                                            visible: waveContainer.progressRatio > 0.005

                                            Behavior on width { NumberAnimation { duration: 100 } }
                                            Behavior on height { NumberAnimation { duration: 100 } }
                                        }

                                        // Интерактивная перемотка
                                        MouseArea {
                                            id: waveMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor

                                            function getRatio(mx) {
                                                return Math.max(0, Math.min(1.0, mx / Math.max(1, width)));
                                            }

                                            onPressed: mouse => {
                                                root.isSeeking = true;
                                                let r = getRatio(mouse.x);
                                                root.trackPosition = r * root.trackLength;
                                            }

                                            onPositionChanged: mouse => {
                                                if (root.isSeeking) {
                                                    let r = getRatio(mouse.x);
                                                    root.trackPosition = r * root.trackLength;
                                                }
                                            }

                                            onReleased: mouse => {
                                                if (root.isSeeking) {
                                                    let r = getRatio(mouse.x);
                                                    root.seekToRatio(r);
                                                    seekReleaseTimer.restart();
                                                }
                                            }

                                            onCanceled: {
                                                root.isSeeking = false;
                                            }
                                        }

                                        Timer {
                                            id: seekReleaseTimer
                                            interval: 200
                                            repeat: false
                                            onTriggered: {
                                                root.isSeeking = false;
                                            }
                                        }
                                    }

                                    // Общая длительность
                                    Text {
                                        text: root.formatTime(root.trackLength)
                                        color: "#8E8B84"
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 11; weight: 600 }
                                        Layout.preferredWidth: 38
                                        horizontalAlignment: Text.AlignLeft
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                // Кнопки управления (Переключение, Play/Pause, Shuffle, Loop)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 16

                                    // Смешивание (Shuffle)
                                    Text {
                                        text: "󰒞"
                                        color: (root.player && root.player.shuffle) ? "#FFFFFF" : (shufM.containsMouse ? "#FFFFFF" : "#705A55")
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        MouseArea {
                                            id: shufM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.toggleShuffle()
                                        }
                                    }

                                    // Предыдущий трек
                                    Text {
                                        text: "󰒮"
                                        color: prevM.containsMouse ? "#FFFFFF" : "#705A55"
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        MouseArea {
                                            id: prevM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.playPrevious()
                                        }
                                    }

                                    // Воспроизведение / Пауза (Круглая кнопка с цветом #705A55)
                                    Rectangle {
                                        width: 42; height: 42
                                        radius: 21
                                        color: playM.containsMouse ? "#8c726c" : "#705A55"
                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: (root.player && root.player.playbackState === MprisPlaybackState.Playing) ? "󰏤" : "󰐊"
                                            color: "#FFFFFF"
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 }
                                        }

                                        MouseArea {
                                            id: playM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.togglePlayPause()
                                        }
                                    }

                                    // Следующий трек
                                    Text {
                                        text: "󰒭"
                                        color: nextM.containsMouse ? "#FFFFFF" : "#705A55"
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        MouseArea {
                                            id: nextM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.playNext()
                                        }
                                    }

                                    // Зацикливание (Loop)
                                    Text {
                                        text: (root.player && root.player.loopState === MprisLoopState.Track) ? "󰑘" : "󰑖"
                                        color: (root.player && root.player.loopState !== MprisLoopState.None) ? "#FFFFFF" : (loopM.containsMouse ? "#FFFFFF" : "#705A55")
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        MouseArea {
                                            id: loopM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.cycleLoop()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ==========================================
            // 3. ПРАВАЯ КОЛОНКА (Кнопки звука/питания + ОЗУ)
            // ==========================================
            ColumnLayout {
                Layout.preferredWidth: 230
                Layout.fillHeight: true
                spacing: 12

                // 2x2 кнопки: Звук, Микрофон, Блокировка, Рестарт (высота 202px)
                GridLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 202
                    Layout.fillHeight: false
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    // Звук
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 96
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 20; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 14
                            color: root.isAudioMuted ? (sndM.containsMouse ? "#442428" : "#361d21") : (sndM.containsMouse ? "#272622" : "#d918191a")
                            border.color: root.isAudioMuted ? "#7a373d" : "#1e1e1b"; border.width: 1.2
                            Behavior on color { ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 4
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isAudioMuted ? "󰸈" : "󰕾"; color: root.isAudioMuted ? "#a85c60" : "#7DAA96"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Звук"; color: "#CFD2D6"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isAudioMuted ? "Выкл" : (root.audioVol + "%"); color: root.isAudioMuted ? "#a85c60" : "#7DAA96"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                            }
                            MouseArea { id: sndM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleAudioMute() }
                        }
                    }

                    // Микрофон
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 96
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 20; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 14
                            color: root.isMicMuted ? (micM.containsMouse ? "#442428" : "#361d21") : (micM.containsMouse ? "#272622" : "#d918191a")
                            border.color: root.isMicMuted ? "#7a373d" : "#1e1e1b"; border.width: 1.2
                            Behavior on color { ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 4
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isMicMuted ? "󰍭" : "󰍬"; color: root.isMicMuted ? "#a85c60" : "#92a4a9"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Микрофон"; color: "#CFD2D6"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isMicMuted ? "Выкл" : "Вкл"; color: root.isMicMuted ? "#a85c60" : "#92a4a9"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                            }
                            MouseArea { id: micM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleMicMute() }
                        }
                    }

                    // Блокировка
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 96
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 20; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 14
                            color: lockM.containsMouse ? "#262522" : "#d918191a"
                            border.color: lockM.containsMouse ? "#403e39" : "#1e1e1b"; border.width: 1.2
                            Behavior on color { ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 4
                                Text { Layout.alignment: Qt.AlignHCenter; text: "󰌾"; color: "#aa9e8e"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Блокировка"; color: "#CFD2D6"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Hyprlock"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                            }
                            MouseArea { id: lockM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); lockProcess.running = true; } }
                        }
                    }

                    // Рестарт
                    Item {
                        Layout.fillWidth: true; Layout.preferredHeight: 96
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 20; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 14
                            color: rebM.containsMouse ? "#2e2a22" : "#d918191a"
                            border.color: rebM.containsMouse ? "#554c38" : "#1e1e1b"; border.width: 1.2
                            Behavior on color { ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 4
                                Text { Layout.alignment: Qt.AlignHCenter; text: "󰜉"; color: "#b88a68"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Рестарт"; color: "#CFD2D6"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Reboot"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                            }
                            MouseArea { id: rebM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); rebootProcess.running = true; } }
                        }
                    }
                }

                // ПОДНЯТАЯ ВКЛАДКА: Память ОЗУ (#676a6e) (высота 108px)
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 108
                    Layout.fillHeight: false

                    RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 20; cached: true }
                    Rectangle {
                        anchors.fill: parent; radius: 14
                        color: "#d918191a"
                        border.color: "#1e1e1b"; border.width: 1.2

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Text { text: "󰘚"; color: "#676a6e"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 } }
                                Text { text: "Память ОЗУ"; color: "#CFD2D6"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12; weight: 600 } }
                                Item { Layout.fillWidth: true }
                                Text { text: root.ramUsedStr + " / " + root.ramTotalStr + " GB"; color: "#676a6e"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 11; weight: 700 } }
                            }

                            // Прогресс-бар ОЗУ
                            Rectangle {
                                Layout.fillWidth: true; height: 8; radius: 4; color: "#22211e"
                                Rectangle {
                                    width: Math.max(parent.width * (root.ramUsage / 100), 5); height: parent.height; radius: 4
                                    color: "#676a6e"
                                    Behavior on width { NumberAnimation { duration: 300 } }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "Загрузка"; color: "#8E8B84"; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 } }
                                Item { Layout.fillWidth: true }
                                Text { text: root.ramUsage + "%"; color: "#676a6e"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 11; weight: 700 } }
                            }
                        }
                    }
                }

                // Ряд: Режим чтения + Выключение (высота 96px)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 96
                    Layout.fillHeight: false
                    spacing: 10

                    // Режим чтения
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RectangularGlow {
                            anchors.fill: parent
                            glowRadius: 10
                            spread: 0.12
                            color: root.readingMode ? "#70705a55" : "#60000000"
                            cornerRadius: 20
                            cached: true
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: root.readingMode ? (readM.containsMouse ? "#3a342b" : "#2e2922") : (readM.containsMouse ? "#272622" : "#d918191a")
                            border.color: root.readingMode ? "#705A55" : (readM.containsMouse ? "#403e39" : "#1e1e1b")
                            border.width: 1.2
                            Behavior on color { ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "󱀞"
                                    color: root.readingMode ? "#F9EDD0" : "#aa9e8e"
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 }
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "Чтение"
                                    color: "#CFD2D6"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 }
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: root.readingMode ? "Вкл" : "Выкл"
                                    color: root.readingMode ? "#F9EDD0" : "#8E8B84"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                }
                            }
                            MouseArea {
                                id: readM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleReadingMode()
                            }
                        }
                    }

                    // Выключение
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 20; cached: true }
                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: powM.containsMouse ? "#3b1e21" : "#d918191a"
                            border.color: powM.containsMouse ? "#5c2b30" : "#1e1e1b"
                            border.width: 1.2
                            Behavior on color { ColorAnimation { duration: 120 } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 4
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "󰐥"
                                    color: "#a85c60"
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 22 }
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "Выключение"
                                    color: "#FFFFFF"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 }
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "Power off"
                                    color: "#a85c60"
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                }
                            }
                            MouseArea {
                                id: powM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.close();
                                    poweroffProcess.running = true;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

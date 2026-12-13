// Component: Dashboard - Полноэкранное меню-дашборд в стиле Bento Grid с палитрой системы
import QtQuick
import "theme"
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
    visible: true

    // Состояние открытия/закрытия (окно остаётся mapped, чтобы Hyprland layersIn не сдвигал его слева направо)
    property bool isOpen: false
    property bool opening: false

    mask: Region {
        item: root.opening ? backdrop : null
    }
    updatesEnabled: root.isOpen || openAnim.running || closeAnim.running

    // Данные датчиков загрузки и температур
    property int cpuUsage: 0
    property var cpuCores: []
    property string cpuFreq: "0.00"
    property string loadAvg: "0.00 0.00 0.00"
    property int ramUsage: 0
    property string ramUsedStr: "0.0"
    property string ramTotalStr: "0.0"
    property int swapUsage: 0
    property string swapUsedStr: "0.0"
    property string swapTotalStr: "0.0"
    property int gpuUsage: 0
    property int cpuTemp: 0
    property int gpuTemp: 0
    property int nvmeTemp: 0
    property int mbTemp: 0
    property int diskUsage: 0
    property string diskUsedStr: "0"
    property string diskTotalStr: "0"
    property string netRx: "0 KB/s"
    property string netTx: "0 KB/s"
    property var topProcs: []
    property var cpuHistory: []
    property var gpuHistory: []
    property string uptimeStr: "0 ч 0 мин"
    property bool readingMode: false

    // Погода
    property bool weatherOk: false
    property string weatherCity: ""
    property int weatherTemp: 0
    property int weatherFeels: 0
    property int weatherHumidity: 0
    property int weatherWind: 0
    property string weatherDesc: "Нет данных"
    property string weatherIcon: String.fromCodePoint(0xF0590)
    property var weatherForecast: []
    property string weatherUpdatedAt: ""

    // Уведомления (передаётся из shell.qml)
    property var notifications: null

    // Аудио, микрофон и потоки отдельных окон/приложений через Pipewire
    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property var audioSource: Pipewire.defaultAudioSource

    PwNodeLinkTracker {
        id: sinkLinkTracker
        node: root.audioSink
    }

    readonly property var audioStreams: {
        let seen = {};
        let res = [];
        function tryAdd(n) {
            if (!n || seen[n.id]) return;
            if (!n.audio) return;
            if (!n.isStream) return;
            if (n.type === PwNodeType.AudioInStream || n.type === PwNodeType.VideoSource || n.type === PwNodeType.VideoSink) return;
            seen[n.id] = true;
            res.push(n);
        }

        if (sinkLinkTracker.linkGroups) {
            for (let i = 0; i < sinkLinkTracker.linkGroups.length; i++) {
                let lg = sinkLinkTracker.linkGroups[i];
                if (lg && lg.source) tryAdd(lg.source);
            }
        }
        if (Pipewire.nodes && Pipewire.nodes.values) {
            let list = Pipewire.nodes.values;
            for (let j = 0; j < list.length; j++) {
                tryAdd(list[j]);
            }
        }
        return res;
    }

    readonly property var trackedAudioNodes: {
        let res = [];
        if (audioSink) res.push(audioSink);
        if (audioSource) res.push(audioSource);
        for (let i = 0; i < audioStreams.length; i++) {
            res.push(audioStreams[i]);
        }
        return res;
    }

    readonly property bool isAudioMuted: audioSink && audioSink.audio ? audioSink.audio.muted : false
    readonly property int audioVol: audioSink && audioSink.audio ? Math.round(audioSink.audio.volume * 100) : 0

    readonly property bool isMicMuted: audioSource && audioSource.audio ? audioSource.audio.muted : false
    readonly property int micVol: audioSource && audioSource.audio ? Math.round(audioSource.audio.volume * 100) : 0

    PwObjectTracker {
        objects: root.trackedAudioNodes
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
        running: root.isOpen && root.opening && root.isPlaying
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
        running: root.isPlaying && root.opening && root.isOpen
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
                let raw = ((p.identity || "") + " " + (p.desktopEntry || "") + " " + (p.dbusName || "")).toLowerCase();
                if (raw.indexOf("skwd") !== -1) continue;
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
        closeAnim.stop();
        closeTimer.stop();
        bentoContainer.scale = 0.80;
        bentoContainer.opacity = 0.0;
        backdrop.opacity = 0.0;
        isOpen = true;
        opening = true;
        checkYouTubeUrl();
        updateTrackLength();
        if (player) {
            let cur = getCleanSeconds(player.position);
            if (cur > 0) trackPosition = cur;
        }
        cpuUsage = 0;
        ramUsage = 0;
        gpuUsage = 0;
        diskUsage = 0;
        if (cpuCores.length > 0) {
            cpuCores = cpuCores.map(() => 0);
        }
        if (!trackInfoProcess.running) trackInfoProcess.running = true;
        sysinfoProcess.running = true;
        readingModeProcess.running = true;
        bentoContainer.forceActiveFocus();
        Qt.callLater(() => {
            if (root.isOpen && root.opening)
                openAnim.restart();
        });
    }

    function applyWeatherJson(raw) {
        let trimmed = (raw || "").trim();
        if (!trimmed) return;
        try {
            let d = JSON.parse(trimmed);
            if (!d) return;
            weatherOk = !!d.ok;
            weatherCity = d.city || "";
            weatherTemp = parseInt(d.temp) || 0;
            weatherFeels = parseInt(d.feels_like) || 0;
            weatherHumidity = parseInt(d.humidity) || 0;
            weatherWind = parseInt(d.wind) || 0;
            weatherDesc = d.desc || "Нет данных";
            weatherIcon = d.icon || String.fromCodePoint(0xF0590);
            weatherForecast = Array.isArray(d.forecast) ? d.forecast : [];
            weatherUpdatedAt = d.updated_at || "";
        } catch (e) {}
    }

    function formatSignedTemp(t) {
        return (t > 0 ? "+" : "") + t + "°";
    }

    function toggleReadingMode() {
        readingToggleProcess.running = true;
    }

    function close() {
        openAnim.stop();
        opening = false;
        closeAnim.restart();
        closeTimer.restart();
    }

    function toggle() {
        if (isOpen && opening) {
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
                if (Array.isArray(s.cpu_cores)) root.cpuCores = s.cpu_cores;
                if (s.cpu_freq !== undefined) root.cpuFreq = s.cpu_freq;
                if (s.load_avg !== undefined) root.loadAvg = s.load_avg;
                if (s.ram !== undefined) root.ramUsage = s.ram;
                if (s.ram_used !== undefined) root.ramUsedStr = s.ram_used;
                if (s.ram_total !== undefined) root.ramTotalStr = s.ram_total;
                if (s.swap !== undefined) root.swapUsage = s.swap;
                if (s.swap_used !== undefined) root.swapUsedStr = s.swap_used;
                if (s.swap_total !== undefined) root.swapTotalStr = s.swap_total;
                if (s.gpu !== undefined) root.gpuUsage = s.gpu;
                if (s.cpu_temp !== undefined) root.cpuTemp = s.cpu_temp;
                if (s.gpu_temp !== undefined) root.gpuTemp = s.gpu_temp;
                if (s.nvme_temp !== undefined) root.nvmeTemp = s.nvme_temp;
                if (s.mb_temp !== undefined) root.mbTemp = s.mb_temp;
                if (s.disk !== undefined) root.diskUsage = s.disk;
                if (s.disk_used !== undefined) root.diskUsedStr = s.disk_used;
                if (s.disk_total !== undefined) root.diskTotalStr = s.disk_total;
                if (s.net_rx !== undefined) root.netRx = s.net_rx;
                if (s.net_tx !== undefined) root.netTx = s.net_tx;
                if (Array.isArray(s.top_procs)) root.topProcs = s.top_procs;
                if (s.uptime) root.uptimeStr = s.uptime;

                let ch = root.cpuHistory.slice();
                ch.push(root.cpuUsage);
                if (ch.length > 36) ch.shift();
                root.cpuHistory = ch;

                let gh = root.gpuHistory.slice();
                gh.push(root.gpuUsage);
                if (gh.length > 36) gh.shift();
                root.gpuHistory = gh;

                if (loadSparkline) loadSparkline.requestPaint();
            }
        } catch (e) {
            console.log("parseSysinfo error:", e);
        }
    }

    Timer {
        id: closeTimer
        interval: 210
        onTriggered: {
            root.isOpen = false;
        }
    }

    Timer {
        id: statsTimer
        interval: 1500
        repeat: true
        running: root.isOpen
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
            onStreamFinished: root.parseSysinfo(text)
        }
    }

    // Системные процессы
    Process { id: muteSinkProcess; command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"] }
    Process { id: muteSourceProcess; command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"] }
    Process { id: poweroffProcess; command: ["systemctl", "poweroff"] }
    Process { id: rebootProcess; command: ["systemctl", "reboot"] }
    Process { id: lockProcess; command: ["hyprlock"] }

    // Погода и уведомления
    FileView {
        id: weatherCacheView
        path: "/tmp/qs_weather.json"
        preload: true
        watchChanges: true
        onLoaded: root.applyWeatherJson(weatherCacheView.text() || "")
        onFileChanged: {
            reload();
            root.applyWeatherJson(weatherCacheView.text() || "");
        }
    }

    Process {
        id: weatherRefreshProc
        command: ["/home/dagai/.config/quickshell/scripts/weather.py"]
        stdout: StdioCollector {
            onStreamFinished: root.applyWeatherJson(text)
        }
    }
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
        visible: root.isOpen
        color: Theme.dimOverlay
        opacity: 0.0

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: backdrop
            property: "opacity"
            to: 1.0
            duration: 180
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: bentoContainer
            property: "scale"
            to: 1.0
            duration: 220
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: bentoContainer
            property: "opacity"
            to: 1.0
            duration: 200
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation {
            target: backdrop
            property: "opacity"
            to: 0.0
            duration: 180
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: bentoContainer
            property: "scale"
            to: 0.94
            duration: 200
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: bentoContainer
            property: "opacity"
            to: 0.0
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    // [BentoContainer] Главная сетка карточек Bento Grid (по центру экрана)
    Item {
        id: bentoContainer
        anchors.centerIn: parent
        visible: root.isOpen
        width: 1220
        height: 560
        transformOrigin: Item.Center

        scale: 0.80
        opacity: 0.0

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
            // 1. ЛЕВАЯ КОЛОНКА (Погода + Точная стата нагрузки)
            // ==========================================
            ColumnLayout {
                Layout.preferredWidth: 330
                Layout.fillHeight: true
                spacing: 14

                // [Card: Weather] Погода и краткий прогноз
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 176
                    Layout.fillHeight: false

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
                        color: Theme.popupBg
                        border.color: Theme.borderColor
                        border.width: 1.2

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: root.weatherIcon
                                    color: Theme.accent
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 32 }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    RowLayout {
                                        spacing: 8
                                        Text {
                                            text: root.weatherOk ? root.formatSignedTemp(root.weatherTemp) : "--°"
                                            color: Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 24; weight: 800 }
                                        }
                                        Text {
                                            text: root.weatherCity || "Погода"
                                            color: Theme.textMuted
                                            font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12; weight: 600 }
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }
                                    Text {
                                        text: root.weatherDesc
                                        color: Theme.textSecondary
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 500 }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                Rectangle {
                                    width: 26; height: 26; radius: 7
                                    color: wRefM.containsMouse ? Theme.hoverBg : Theme.cardBg
                                    border.color: Theme.borderColor; border.width: 1
                                    Text {
                                        anchors.centerIn: parent
                                        text: String.fromCodePoint(0xF0450)
                                        color: weatherRefreshProc.running ? Theme.textMuted : Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 }
                                    }
                                    MouseArea {
                                        id: wRefM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!weatherRefreshProc.running) weatherRefreshProc.running = true;
                                        }
                                    }
                                }
                            }

                            // Детали: ощущается, влажность, ветер
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Text {
                                    text: "Ощущ. " + root.formatSignedTemp(root.weatherFeels)
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                }
                                Text {
                                    text: String.fromCodePoint(0xF058E) + " " + root.weatherHumidity + "%"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                }
                                Text {
                                    text: String.fromCodePoint(0xF059D) + " " + root.weatherWind + " км/ч"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                }
                            }

                            // Прогноз на ближайшие интервалы
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 6

                                Repeater {
                                    model: root.weatherForecast
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 9
                                        color: Theme.cardBg
                                        border.color: Theme.borderColor
                                        border.width: 1

                                        ColumnLayout {
                                            anchors.centerIn: parent
                                            spacing: 2
                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: modelData.time || ""
                                                color: Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 10 }
                                            }
                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: modelData.icon || String.fromCodePoint(0xF0590)
                                                color: Theme.accent
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 15 }
                                            }
                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: root.formatSignedTemp(parseInt(modelData.temp) || 0)
                                                color: Theme.textPrimary
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 11; weight: 700 }
                                            }
                                        }
                                    }
                                }

                                Text {
                                    visible: root.weatherForecast.length === 0
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: "Прогноз загружается..."
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                }
                            }
                        }
                    }
                }

                // [Card: Detailed Telemetry] Точная статистика нагрузки системы
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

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
                        color: Theme.popupBg
                        border.color: Theme.borderColor
                        border.width: 1.2

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 7

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "Нагрузка системы"
                                    color: Theme.textPrimary
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 13; weight: 700 }
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: root.cpuFreq + " GHz"
                                    color: Theme.accent
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 11; weight: 700 }
                                }
                            }

                            // Живой график истории CPU и GPU
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 46
                                Layout.fillHeight: false
                                radius: 8
                                color: Theme.cardBg
                                border.color: Theme.borderColor
                                border.width: 1

                                Canvas {
                                    id: loadSparkline
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    onPaint: {
                                        let ctx = getContext("2d");
                                        ctx.clearRect(0, 0, width, height);
                                        function drawLine(arr, strokeColor, fillAlpha) {
                                            if (!arr || arr.length < 2) return;
                                            let step = width / Math.max(1, arr.length - 1);
                                            ctx.beginPath();
                                            for (let i = 0; i < arr.length; i++) {
                                                let x = i * step;
                                                let y = height - (Math.max(0, Math.min(100, arr[i])) / 100.0) * (height - 4) - 2;
                                                if (i === 0) ctx.moveTo(x, y);
                                                else ctx.lineTo(x, y);
                                            }
                                            ctx.strokeStyle = strokeColor;
                                            ctx.lineWidth = 2;
                                            ctx.stroke();

                                            if (fillAlpha > 0) {
                                                ctx.lineTo(width, height);
                                                ctx.lineTo(0, height);
                                                ctx.closePath();
                                                ctx.fillStyle = Qt.rgba(strokeColor.r, strokeColor.g, strokeColor.b, fillAlpha);
                                                ctx.fill();
                                            }
                                        }
                                        drawLine(root.gpuHistory, Theme.textMuted, 0.10);
                                        drawLine(root.cpuHistory, Theme.accent, 0.18);
                                    }
                                }

                                RowLayout {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.margins: 5
                                    spacing: 10
                                    Text {
                                        text: "CPU " + root.cpuUsage + "%"
                                        color: Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 }
                                    }
                                    Text {
                                        text: "GPU " + root.gpuUsage + "%"
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 }
                                    }
                                }
                            }

                            // 4 шкалы (CPU / RAM / GPU / SSD) с иконкой сверху и инверсией цвета при заполнении
                            RowLayout {
                                id: resBarsRow
                                Layout.fillWidth: true
                                Layout.preferredHeight: 68
                                Layout.fillHeight: false
                                spacing: 6

                                readonly property var barIcons: [
                                    String.fromCodePoint(0xF035B), // CPU 󰍛
                                    String.fromCodePoint(0xF061A), // RAM 󰘚
                                    String.fromCodePoint(0xF08AE), // GPU 󰢮
                                    String.fromCodePoint(0xF02CA)  // SSD 󰋊
                                ]

                                Repeater {
                                    model: 4
                                    delegate: Rectangle {
                                        id: barBg
                                        required property int index
                                        readonly property int barVal: index === 0 ? root.cpuUsage
                                            : (index === 1 ? root.ramUsage
                                            : (index === 2 ? root.gpuUsage : root.diskUsage))
                                        readonly property color barCol: index === 0 ? Theme.accent
                                            : (index === 1 ? Theme.highlight
                                            : (index === 2 ? Theme.accentAlt : Theme.textPrimary))
                                        readonly property string barIcon: resBarsRow.barIcons[index]

                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 8
                                        color: Theme.cardBg
                                        border.color: Theme.borderColor
                                        border.width: 1
                                        clip: true

                                        // Иконка сверху (обычный цвет над незаполненным фоном)
                                        Text {
                                            id: normIcon
                                            anchors.top: parent.top
                                            anchors.topMargin: 6
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: barBg.barIcon
                                            color: barBg.barCol
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 }
                                        }

                                        // Процент снизу (обычный цвет над незаполненным фоном)
                                        Text {
                                            id: normPct
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 5
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: barBg.barVal + "%"
                                            color: Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 }
                                        }

                                        // Заливка снизу вверх с попиксельной инверсией иконки и текста
                                        Rectangle {
                                            id: fillRect
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: Math.max(0, parent.height * (Math.max(0, Math.min(100, barBg.barVal)) / 100.0))
                                            color: barBg.barCol
                                            clip: true

                                            Behavior on height { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                y: normIcon.y - fillRect.y
                                                text: barBg.barIcon
                                                color: Theme.background
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 }
                                            }

                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                y: normPct.y - fillRect.y
                                                text: barBg.barVal + "%"
                                                color: Theme.background
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 }
                                            }
                                        }
                                    }
                                }
                            }

                            // Загрузка по ядрам CPU (C1..Cn)
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 20
                                Layout.fillHeight: false
                                spacing: 4
                                visible: root.cpuCores.length > 0

                                Repeater {
                                    model: root.cpuCores.length
                                    delegate: Rectangle {
                                        id: coreBarItem
                                        required property int index
                                        readonly property int coreVal: (root.cpuCores && root.cpuCores[index] !== undefined) ? root.cpuCores[index] : 0
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 5
                                        color: Theme.cardBg
                                        clip: true

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(0, parent.width * (Math.max(0, Math.min(100, coreBarItem.coreVal)) / 100.0))
                                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                                            Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "C" + (coreBarItem.index + 1) + " " + coreBarItem.coreVal + "%"
                                            color: Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 9; weight: 600 }
                                        }
                                    }
                                }
                            }

                            // RAM / Disk / Swap
                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 6
                                rowSpacing: 5

                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 7; color: Theme.cardBg
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7; spacing: 4
                                        Text { text: "RAM"; color: Theme.highlight; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 700 } }
                                        Item { Layout.fillWidth: true }
                                        Text { text: root.ramUsedStr + "/" + root.ramTotalStr + "G"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 } }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 7; color: Theme.cardBg
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7; spacing: 4
                                        Text { text: "SSD /"; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 700 } }
                                        Item { Layout.fillWidth: true }
                                        Text { text: root.diskUsage + "% (" + root.diskUsedStr + "G)"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 } }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 7; color: Theme.cardBg
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7; spacing: 4
                                        Text { text: "↓"; color: Theme.accent; font { family: "JetBrainsMono Nerd Font"; pixelSize: 11; weight: 700 } }
                                        Text { text: root.netRx; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; pixelSize: 10 } }
                                        Item { Layout.fillWidth: true }
                                        Text { text: "↑ " + root.netTx; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; pixelSize: 10 } }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 7; color: Theme.cardBg
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7; spacing: 4
                                        Text { text: "LA"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 } }
                                        Item { Layout.fillWidth: true }
                                        Text { text: root.loadAvg; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; pixelSize: 10 } }
                                    }
                                }
                            }

                            // Топ-3 процессов по CPU
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 3

                                Text {
                                    text: "Топ процессов"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 }
                                }

                                Repeater {
                                    model: root.topProcs
                                    delegate: RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: modelData.name || ""
                                            color: Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                        }
                                        Text {
                                            text: (modelData.cpu || "0") + "% CPU"
                                            color: Theme.accent
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 600 }
                                        }
                                        Text {
                                            text: (modelData.mem || "0") + "% MEM"
                                            color: Theme.textMuted
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 10 }
                                        }
                                    }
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
                Layout.preferredWidth: 530
                Layout.fillHeight: true
                spacing: 14

                // Верхний ряд: Часы и Температуры (Компактные 145px)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 145
                    Layout.fillHeight: false
                    spacing: 14

                    // [Card: Clock & Uptime]
                    Item {
                        Layout.preferredWidth: 235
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
                            color: Theme.popupBg
                            border.color: Theme.borderColor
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
                                        color: Theme.textPrimary
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 34; weight: 800 }
                                    }
                                    Text {
                                        text: ":" + Qt.formatDateTime(sysClock.date, "ss")
                                        color: Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 18; weight: 700 }
                                        Layout.alignment: Qt.AlignTop
                                        Layout.topMargin: 3
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Qt.formatDateTime(sysClock.date, "dddd, d MMMM")
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12; weight: 500 }
                                }

                                Item { Layout.fillHeight: true }

                                // Аптайм плашка
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8
                                    Text { text: "󱎫"; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 } }
                                    Text { text: "Время работы: " + root.uptimeStr; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12; weight: 600 } }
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
                            color: Theme.popupBg
                            border.color: Theme.borderColor
                            border.width: 1.2

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 8

                                RowLayout {
                                    spacing: 8
                                    Text { text: "󰔏"; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 17 } }
                                    Text { text: "Температура модулей"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 13; weight: 700 } }
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    columns: 2
                                    columnSpacing: 8
                                    rowSpacing: 8

                                    // Процессор (#F9EDD0)
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: Theme.cardBg; border.color: Theme.borderColor; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "ЦП"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.cpuTemp + " °C"; color: root.cpuTemp > 85 ? "#a85c60" : Theme.textPrimary; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }

                                    // Видеокарта (#645C58)
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: Theme.cardBg; border.color: Theme.borderColor; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "ГПУ"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.gpuTemp + " °C"; color: root.gpuTemp > 85 ? "#a85c60" : Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }

                                    // NVMe SSD
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: Theme.cardBg; border.color: Theme.borderColor; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "NVMe"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.nvmeTemp + " °C"; color: root.nvmeTemp > 70 ? "#a85c60" : Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }

                                    // Материнская плата
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 10; color: Theme.cardBg; border.color: Theme.borderColor; border.width: 1
                                        RowLayout {
                                            anchors.fill: parent; anchors.margins: 8; spacing: 6
                                            Text { text: "Плата"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 } }
                                            Item { Layout.fillWidth: true }
                                            Text { text: root.mbTemp + " °C"; color: Theme.textMuted; font { family: "JetBrainsMono Nerd Font"; pixelSize: 15; weight: 700 } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // [Card: Music Player] Верхняя половина (50%)
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 1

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
                        color: Theme.popupBg
                        border.color: Theme.borderColor
                        border.width: 1.2

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 14

                            // Обложка трека / видео (YouTube / Spotify) со скруглёнными краями
                            Rectangle {
                                id: coverCard
                                Layout.preferredWidth: 118
                                Layout.preferredHeight: 118
                                Layout.alignment: Qt.AlignVCenter
                                radius: 12
                                color: Theme.cardBg
                                border.color: Theme.hoverBg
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
                                    color: Theme.accent
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 38 }
                                    visible: !root.player || !root.player.trackArtUrl || coverImg.status !== Image.Ready
                                }
                            }

                            // Информация и кнопки
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 4

                                // Переключатель источников (Spotify, Firefox, mpv и др.)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: "Источник:"
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 }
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

                                            implicitWidth: pillRow.implicitWidth + 14
                                            implicitHeight: 22
                                            radius: 11
                                            color: isSelected ? Theme.accent : (srcMouse.containsMouse ? Theme.hoverBg : Theme.cardBg)
                                            border.color: isSelected ? Theme.accentAlt : Theme.hoverBg
                                            border.width: 1

                                            Behavior on color { ColorAnimation { duration: 120 } }
                                            Behavior on border.color { ColorAnimation { duration: 120 } }

                                            RowLayout {
                                                id: pillRow
                                                anchors.centerIn: parent
                                                spacing: 5

                                                Text {
                                                    text: root.getPlayerIcon(modelData)
                                                    color: isSelected ? Theme.textPrimary : (isPlaying ? Theme.accent : Theme.textMuted)
                                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 11 }
                                                }

                                                Text {
                                                    text: root.getPlayerDisplayName(modelData)
                                                    color: Theme.textPrimary
                                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: isSelected ? 700 : 500 }
                                                }

                                                Rectangle {
                                                    visible: !isSelected && isPlaying
                                                    width: 5; height: 5; radius: 2.5
                                                    color: Theme.accent
                                                }
                                            }

                                            MouseArea {
                                                id: srcMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.selectPlayer(modelData)
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: root.availablePlayers.length > 1
                                        width: 22; height: 22
                                        radius: 11
                                        color: cycleM.containsMouse ? Theme.accent : Theme.cardBg
                                        border.color: cycleM.containsMouse ? Theme.accentAlt : Theme.hoverBg
                                        border.width: 1
                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰑌"
                                            color: cycleM.containsMouse ? Theme.textPrimary : Theme.accent
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 12 }
                                        }

                                        MouseArea {
                                            id: cycleM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.cyclePlayerSource()
                                        }
                                    }

                                    Text {
                                        text: "󰝚 Нет активных плееров"
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11 }
                                        visible: root.availablePlayers.length === 0
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                // Заголовок трека / видео
                                Text {
                                    Layout.fillWidth: true
                                    text: (root.player && root.player.trackTitle) ? root.player.trackTitle : "Нет активного воспроизведения"
                                    color: Theme.textPrimary
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 14; weight: 700 }
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                // Автор / канал
                                Text {
                                    Layout.fillWidth: true
                                    text: (root.player && root.player.trackArtist) ? root.player.trackArtist : "Воспроизведите музыку или видео"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12 }
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Item { Layout.fillHeight: true }

                                // Таймлайн с ровной четкой полосой и плавными прозрачными волнами
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 28
                                    spacing: 8

                                    Text {
                                        text: root.formatTime(root.displayPosition)
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 600 }
                                        Layout.preferredWidth: 36
                                        horizontalAlignment: Text.AlignRight
                                    }

                                    Item {
                                        id: waveContainer
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        clip: false

                                        readonly property real progressRatio: root.trackLength > 0 ? Math.min(1.0, Math.max(0.0, root.displayPosition / root.trackLength)) : 0.0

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

                                        Rectangle {
                                            id: trackBg
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 5
                                            radius: 2.5
                                            color: Theme.cardBg
                                            border.color: Theme.borderColor
                                            border.width: 1
                                        }

                                        Rectangle {
                                            id: trackPlayed
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 5
                                            radius: 2.5
                                            width: Math.max(0, Math.min(parent.width, parent.width * waveContainer.progressRatio))
                                            color: Theme.textPrimary

                                            Behavior on width {
                                                enabled: !root.isSeeking
                                                NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
                                            }
                                        }

                                        Rectangle {
                                            id: playheadThumb
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: Math.max(0, Math.min(parent.width - width, trackPlayed.width - width / 2))
                                            width: waveMouse.containsMouse || root.isSeeking ? 12 : 10
                                            height: width
                                            radius: width / 2
                                            color: Theme.textPrimary
                                            border.color: Theme.accent
                                            border.width: 2
                                            visible: waveContainer.progressRatio > 0.005

                                            Behavior on width { NumberAnimation { duration: 100 } }
                                            Behavior on height { NumberAnimation { duration: 100 } }
                                        }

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

                                    Text {
                                        text: root.formatTime(root.trackLength)
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 600 }
                                        Layout.preferredWidth: 36
                                        horizontalAlignment: Text.AlignLeft
                                    }
                                }

                                // Кнопки управления (Shuffle, Prev, Play/Pause, Next, Loop)
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 16

                                    Text {
                                        text: "󰒞"
                                        color: (root.player && root.player.shuffle) ? Theme.textPrimary : (shufM.containsMouse ? Theme.textPrimary : Theme.accent)
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 18 }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        MouseArea {
                                            id: shufM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.toggleShuffle()
                                        }
                                    }

                                    Text {
                                        text: "󰒮"
                                        color: prevM.containsMouse ? Theme.textPrimary : Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        MouseArea {
                                            id: prevM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.playPrevious()
                                        }
                                    }

                                    Rectangle {
                                        width: 34; height: 34
                                        radius: 17
                                        color: playM.containsMouse ? Theme.accentAlt : Theme.accent
                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: (root.player && root.player.playbackState === MprisPlaybackState.Playing) ? "󰏤" : "󰐊"
                                            color: Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 18 }
                                        }

                                        MouseArea {
                                            id: playM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.togglePlayPause()
                                        }
                                    }

                                    Text {
                                        text: "󰒭"
                                        color: nextM.containsMouse ? Theme.textPrimary : Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                        MouseArea {
                                            id: nextM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.playNext()
                                        }
                                    }

                                    Text {
                                        text: (root.player && root.player.loopState === MprisLoopState.Track) ? "󰑘" : "󰑖"
                                        color: (root.player && root.player.loopState !== MprisLoopState.None) ? Theme.textPrimary : (loopM.containsMouse ? Theme.textPrimary : Theme.accent)
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 18 }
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

                // [Card: Volume Mixer] Нижняя половина (50%) — микшер громкости отдельных окон и приложений
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: 1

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
                        color: Theme.popupBg
                        border.color: Theme.borderColor
                        border.width: 1.2

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            // Заголовок + компактный общий регулятор системы справа
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: String.fromCodePoint(0xF057E) // 󰕾
                                    color: Theme.accent
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 }
                                }
                                Text {
                                    text: "Микшер окон"
                                    color: Theme.textPrimary
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 13; weight: 700 }
                                }

                                Item { Layout.fillWidth: true }

                                // Общая громкость системы в шапке
                                Rectangle {
                                    width: 22; height: 22; radius: 6
                                    color: masterMuteM.containsMouse ? Theme.hoverBg : Theme.cardBg
                                    Text {
                                        anchors.centerIn: parent
                                        text: root.isAudioMuted ? String.fromCodePoint(0xF0E08) : String.fromCodePoint(0xF057E)
                                        color: root.isAudioMuted ? "#a85c60" : Theme.accent
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 12 }
                                    }
                                    MouseArea {
                                        id: masterMuteM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleAudioMute()
                                    }
                                }

                                Slider {
                                    id: masterSlider
                                    Layout.preferredWidth: 110
                                    implicitHeight: 16
                                    from: 0; to: 100; stepSize: 1
                                    value: root.audioVol
                                    enabled: !!(root.audioSink && root.audioSink.ready && root.audioSink.audio)
                                    onMoved: {
                                        if (root.audioSink && root.audioSink.audio) {
                                            root.audioSink.audio.volume = value / 100.0;
                                            if (value > 0 && root.audioSink.audio.muted) root.audioSink.audio.muted = false;
                                        }
                                    }
                                    background: Rectangle {
                                        x: masterSlider.leftPadding
                                        y: masterSlider.topPadding + masterSlider.availableHeight / 2 - height / 2
                                        width: masterSlider.availableWidth
                                        height: 4; radius: 2
                                        color: Theme.cardBg
                                        Rectangle {
                                            width: masterSlider.visualPosition * parent.width
                                            height: parent.height; radius: 2
                                            color: root.isAudioMuted ? Theme.textMuted : Theme.accent
                                        }
                                    }
                                    handle: Rectangle {
                                        x: masterSlider.leftPadding + masterSlider.visualPosition * (masterSlider.availableWidth - width)
                                        y: masterSlider.topPadding + masterSlider.availableHeight / 2 - height / 2
                                        width: 10; height: 10; radius: 5
                                        color: Theme.textPrimary
                                        border.color: Theme.accent; border.width: 2
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 32
                                    horizontalAlignment: Text.AlignRight
                                    text: root.isAudioMuted ? "Mute" : (root.audioVol + "%")
                                    color: root.isAudioMuted ? "#a85c60" : Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 }
                                }
                            }

                            // Список отдельных окон / приложений со звуком
                            ListView {
                                id: mixerListView
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                visible: root.audioStreams.length > 0
                                clip: true
                                spacing: 5
                                model: root.audioStreams

                                delegate: Rectangle {
                                    id: mixRow
                                    required property var modelData
                                    readonly property bool isReady: modelData && modelData.audio && modelData.ready
                                    readonly property bool isMuted: isReady ? modelData.audio.muted : false
                                    readonly property int volPct: isReady ? Math.round(modelData.audio.volume * 100) : 0
                                    readonly property string nodeLabel: {
                                        if (!modelData) return "";
                                        let props = modelData.properties || ({});
                                        let app = props["application.name"] || modelData.nickname || modelData.description || modelData.name || "Окно";
                                        let media = props["media.name"] || "";
                                        if (media && media !== app && media !== "Playback" && media !== "AudioStream")
                                            return app + " · " + media;
                                        return app;
                                    }

                                    width: mixerListView.width
                                    height: 32
                                    radius: 8
                                    color: Theme.cardBg
                                    border.color: Theme.borderColor
                                    border.width: 1

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        spacing: 8

                                        Rectangle {
                                            width: 22; height: 22; radius: 6
                                            color: mixMuteM.containsMouse ? Theme.hoverBg : Theme.surface
                                            Text {
                                                anchors.centerIn: parent
                                                text: mixRow.isMuted ? String.fromCodePoint(0xF0E08) : String.fromCodePoint(0xF0386) // 󰸈 / 󰎆
                                                color: mixRow.isMuted ? "#a85c60" : Theme.accent
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                            }
                                            MouseArea {
                                                id: mixMuteM
                                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (mixRow.isReady) mixRow.modelData.audio.muted = !mixRow.modelData.audio.muted;
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.preferredWidth: 175
                                            elide: Text.ElideRight
                                            text: mixRow.nodeLabel
                                            color: mixRow.isMuted ? Theme.textMuted : Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 500 }
                                        }

                                        Slider {
                                            id: mixSlider
                                            Layout.fillWidth: true
                                            implicitHeight: 18
                                            from: 0
                                            to: 100
                                            stepSize: 1
                                            value: mixRow.volPct
                                            enabled: mixRow.isReady
                                            onMoved: {
                                                if (mixRow.isReady) {
                                                    mixRow.modelData.audio.volume = value / 100.0;
                                                    if (value > 0 && mixRow.modelData.audio.muted) {
                                                        mixRow.modelData.audio.muted = false;
                                                    }
                                                }
                                            }
                                            background: Rectangle {
                                                x: mixSlider.leftPadding
                                                y: mixSlider.topPadding + mixSlider.availableHeight / 2 - height / 2
                                                width: mixSlider.availableWidth
                                                height: 5
                                                radius: 2.5
                                                color: Theme.surface
                                                Rectangle {
                                                    width: mixSlider.visualPosition * parent.width
                                                    height: parent.height
                                                    radius: 2.5
                                                    color: mixRow.isMuted ? Theme.textMuted : Theme.accent
                                                }
                                            }
                                            handle: Rectangle {
                                                x: mixSlider.leftPadding + mixSlider.visualPosition * (mixSlider.availableWidth - width)
                                                y: mixSlider.topPadding + mixSlider.availableHeight / 2 - height / 2
                                                width: 12; height: 12; radius: 6
                                                color: Theme.textPrimary
                                                border.color: Theme.accent
                                                border.width: 2
                                            }
                                        }

                                        Text {
                                            Layout.preferredWidth: 34
                                            horizontalAlignment: Text.AlignRight
                                            text: mixRow.isMuted ? "Mute" : (mixRow.volPct + "%")
                                            color: mixRow.isMuted ? "#a85c60" : Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 }
                                        }
                                    }
                                }
                            }

                            // Заглушка если ни одно окно сейчас не воспроизводит звук
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                visible: root.audioStreams.length === 0

                                Text {
                                    anchors.centerIn: parent
                                    text: "Нет активных окон со звуком"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12 }
                                }
                            }
                        }
                    }
                }
            }

            // ==========================================
            // 3. ПРАВАЯ КОЛОНКА (Уведомления + Быстрые действия)
            // ==========================================
            ColumnLayout {
                Layout.preferredWidth: 332
                Layout.fillHeight: true
                spacing: 14

                // [Card: Notifications] Центр уведомлений
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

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
                        color: Theme.popupBg
                        border.color: Theme.borderColor
                        border.width: 1.2

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: String.fromCodePoint(0xF009A) // 󰂚
                                    color: Theme.accent
                                    font { family: "JetBrainsMono Nerd Font"; pixelSize: 16 }
                                }
                                Text {
                                    text: "Уведомления"
                                    color: Theme.textPrimary
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 13; weight: 700 }
                                }
                                Rectangle {
                                    readonly property int badgeCount: root.notifications ? root.notifications.count : 0
                                    visible: badgeCount > 0
                                    width: Math.max(20, badgeTxt.implicitWidth + 10)
                                    height: 18; radius: 9
                                    color: Theme.accent
                                    Text {
                                        id: badgeTxt
                                        anchors.centerIn: parent
                                        text: parent.badgeCount
                                        color: Theme.background
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 10; weight: 700 }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Не беспокоить (DND)
                                Rectangle {
                                    readonly property bool isDnd: root.notifications ? root.notifications.dndEnabled : false
                                    width: 26; height: 26; radius: 7
                                    color: isDnd ? Theme.accent : (dndM.containsMouse ? Theme.hoverBg : Theme.cardBg)
                                    border.color: Theme.borderColor; border.width: 1
                                    Text {
                                        anchors.centerIn: parent
                                        text: parent.isDnd ? String.fromCodePoint(0xF009B) : String.fromCodePoint(0xF009A) // 󰂛 / 󰂚
                                        color: parent.isDnd ? Theme.background : Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 }
                                    }
                                    MouseArea {
                                        id: dndM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.notifications) root.notifications.dndEnabled = !root.notifications.dndEnabled;
                                        }
                                    }
                                }

                                // Очистить все
                                Rectangle {
                                    width: 26; height: 26; radius: 7
                                    color: clrM.containsMouse ? Theme.hoverBg : Theme.cardBg
                                    border.color: Theme.borderColor; border.width: 1
                                    Text {
                                        anchors.centerIn: parent
                                        text: String.fromCodePoint(0xF039F) // 󰎟
                                        color: Theme.textMuted
                                        font { family: "JetBrainsMono Nerd Font"; pixelSize: 14 }
                                    }
                                    MouseArea {
                                        id: clrM
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.notifications) root.notifications.clearAll();
                                        }
                                    }
                                }
                            }

                            // Список уведомлений прямо внутри дашборда
                            ListView {
                                id: notifListView
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                visible: root.notifications && root.notifications.count > 0
                                clip: true
                                spacing: 6
                                model: root.notifications ? root.notifications.model : null

                                delegate: Rectangle {
                                    required property var modelData
                                    width: notifListView.width
                                    height: nCol.implicitHeight + 14
                                    radius: 10
                                    color: Theme.cardBg
                                    border.color: Theme.borderColor
                                    border.width: 1

                                    ColumnLayout {
                                        id: nCol
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 3

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Text {
                                                text: modelData.appName || "Система"
                                                color: Theme.accent
                                                font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 700 }
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                visible: root.notifications && root.notifications.formatNotifTime(modelData.id) !== ""
                                                text: root.notifications ? root.notifications.formatNotifTime(modelData.id) : ""
                                                color: Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 9 }
                                            }
                                            Text {
                                                text: String.fromCodePoint(0xF0156) // 󰅖
                                                color: nCloseM.containsMouse ? Theme.textPrimary : Theme.textMuted
                                                font { family: "JetBrainsMono Nerd Font"; pixelSize: 13 }
                                                MouseArea {
                                                    id: nCloseM
                                                    anchors.fill: parent
                                                    anchors.margins: -4
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: modelData.dismiss()
                                                }
                                            }
                                        }

                                        Text {
                                            visible: !!(modelData.summary)
                                            Layout.fillWidth: true
                                            text: modelData.summary || ""
                                            color: Theme.textPrimary
                                            font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 11; weight: 600 }
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        Text {
                                            visible: !!(modelData.body)
                                            Layout.fillWidth: true
                                            text: modelData.body || ""
                                            color: Theme.textMuted
                                            font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10 }
                                            wrapMode: Text.Wrap
                                            maximumLineCount: 3
                                            elide: Text.ElideRight
                                        }

                                        RowLayout {
                                            visible: !!(modelData.actions && modelData.actions.length > 0)
                                            Layout.fillWidth: true
                                            Layout.topMargin: 2
                                            spacing: 4

                                            Repeater {
                                                model: modelData.actions || []
                                                delegate: Rectangle {
                                                    required property var modelData
                                                    implicitWidth: dActTxt.implicitWidth + 12
                                                    height: 22
                                                    radius: 5
                                                    color: dActM.containsMouse ? Theme.hoverBg : Theme.surface
                                                    border.color: Theme.borderColor; border.width: 1
                                                    Text {
                                                        id: dActTxt
                                                        anchors.centerIn: parent
                                                        text: modelData.text || "Открыть"
                                                        color: Theme.textPrimary
                                                        font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 9; weight: 600 }
                                                    }
                                                    MouseArea {
                                                        id: dActM
                                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: modelData.invoke()
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Заглушка если уведомлений нет
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                visible: !root.notifications || root.notifications.count === 0

                                Text {
                                    anchors.centerIn: parent
                                    text: (root.notifications && root.notifications.dndEnabled)
                                        ? "Режим «Не беспокоить»"
                                        : "Нет новых уведомлений"
                                    color: Theme.textMuted
                                    font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 12 }
                                }
                            }
                        }
                    }
                }

                // [Card: Quick Actions] 3x2: Звук, Микрофон, Чтение, Блокировка, Рестарт, Выключение
                GridLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 162
                    Layout.fillHeight: false
                    columns: 3
                    columnSpacing: 8
                    rowSpacing: 8

                    // Звук
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 18; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 13
                            color: root.isAudioMuted ? (sndM.containsMouse ? "#442428" : "#361d21") : (sndM.containsMouse ? Theme.hoverBg : Theme.popupBg)
                            border.color: root.isAudioMuted ? "#7a373d" : Theme.borderColor; border.width: 1.2
                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 3
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isAudioMuted ? "󰸈" : "󰕾"; color: root.isAudioMuted ? "#a85c60" : Theme.accent; font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isAudioMuted ? "Выкл" : (root.audioVol + "%"); color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 } }
                            }
                            MouseArea { id: sndM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleAudioMute() }
                        }
                    }

                    // Микрофон
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 18; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 13
                            color: root.isMicMuted ? (micM.containsMouse ? "#442428" : "#361d21") : (micM.containsMouse ? Theme.hoverBg : Theme.popupBg)
                            border.color: root.isMicMuted ? "#7a373d" : Theme.borderColor; border.width: 1.2
                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 3
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isMicMuted ? "󰍭" : "󰍬"; color: root.isMicMuted ? "#a85c60" : Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: root.isMicMuted ? "Выкл" : "Микро"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 } }
                            }
                            MouseArea { id: micM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleMicMute() }
                        }
                    }

                    // Режим чтения
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: root.readingMode ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.44) : "#60000000"; cornerRadius: 18; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 13
                            color: root.readingMode ? Theme.hoverBg : (readM.containsMouse ? Theme.hoverBg : Theme.popupBg)
                            border.color: root.readingMode ? Theme.accent : Theme.borderColor; border.width: 1.2
                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 3
                                Text { Layout.alignment: Qt.AlignHCenter; text: "󱀞"; color: root.readingMode ? Theme.textPrimary : Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Чтение"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 } }
                            }
                            MouseArea { id: readM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggleReadingMode() }
                        }
                    }

                    // Блокировка
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 18; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 13
                            color: lockM.containsMouse ? Theme.hoverBg : Theme.popupBg
                            border.color: Theme.borderColor; border.width: 1.2
                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 3
                                Text { Layout.alignment: Qt.AlignHCenter; text: "󰌾"; color: Theme.accentAlt; font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Блок"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 } }
                            }
                            MouseArea { id: lockM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); lockProcess.running = true; } }
                        }
                    }

                    // Рестарт
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 18; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 13
                            color: rebM.containsMouse ? Theme.hoverBg : Theme.popupBg
                            border.color: rebM.containsMouse ? Theme.borderBright : Theme.borderColor; border.width: 1.2
                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 3
                                Text { Layout.alignment: Qt.AlignHCenter; text: "󰜉"; color: Theme.accent; font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Рестарт"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 } }
                            }
                            MouseArea { id: rebM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); rebootProcess.running = true; } }
                        }
                    }

                    // Выключение
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        RectangularGlow { anchors.fill: parent; glowRadius: 10; spread: 0.12; color: "#60000000"; cornerRadius: 18; cached: true }
                        Rectangle {
                            anchors.fill: parent; radius: 13
                            color: powM.containsMouse ? "#3b1e21" : Theme.popupBg
                            border.color: powM.containsMouse ? "#5c2b30" : Theme.borderColor; border.width: 1.2
                            ColumnLayout {
                                anchors.centerIn: parent; spacing: 3
                                Text { Layout.alignment: Qt.AlignHCenter; text: "󰐥"; color: "#a85c60"; font { family: "JetBrainsMono Nerd Font"; pixelSize: 20 } }
                                Text { Layout.alignment: Qt.AlignHCenter; text: "Выкл"; color: Theme.textPrimary; font { family: "JetBrainsMono Nerd Font Propo"; pixelSize: 10; weight: 600 } }
                            }
                            MouseArea { id: powM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.close(); poweroffProcess.running = true; } }
                        }
                    }
                }
            }
        }
    }
}

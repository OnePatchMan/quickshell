// Component: Local - Индикатор текущей раскладки клавиатуры
import QtQuick
import "theme"
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// [LocalWidget] Текстовый компонент отображения активной раскладки клавиатуры
Text {
    id: layoutText

    property bool hasLiveEvent: false
    property int retryCount: 0

    text: "EN" // Значение по умолчанию до ответа hyprctl
    color: Theme.textPrimary // Цвет текста раскладки

    font {
        family: "MesloLGS NF"   // Семейство шрифта
        letterSpacing: -0.5     // Межбуквенный интервал
        pixelSize: 17           // Размер шрифта в пикселях
        weight: Font.Bold       // Жирное начертание шрифта
    }

    // formatLayout(name) — вспомогательная функция форматирования названия раскладки ("Russian" -> "RU")
    function formatLayout(name) {
        if (!name) return "??";                     // Возвращает заглушку при отсутствии имени
        return name.substring(0, 2).toUpperCase();  // Берет первые 2 символа и приводит к верхнему регистру
    }

    function applyDevicesJson(raw) {
        if (hasLiveEvent) return;
        let trimmed = (raw || "").trim();
        if (!trimmed) return;
        try {
            let data = JSON.parse(trimmed);
            let keyboards = data && data.keyboards ? data.keyboards : [];
            let fallback = null;
            for (let i = 0; i < keyboards.length; i++) {
                let kb = keyboards[i];
                if (kb && kb.main && kb.active_keymap) {
                    layoutText.text = layoutText.formatLayout(kb.active_keymap);
                    return;
                }
                if (!fallback && kb && kb.active_keymap) {
                    fallback = kb.active_keymap;
                }
            }
            if (fallback) {
                layoutText.text = layoutText.formatLayout(fallback);
            }
        } catch (e) {}
    }

    // Запрашиваем текущую раскладку через hyprctl (в Quickshell 0.3.0 нет Hyprland.devices)
    Process {
        id: devicesProcess
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: layoutText.applyDevicesJson(text)
        }
        onExited: (code, status) => {
            if (code !== 0 && !layoutText.hasLiveEvent && layoutText.retryCount < 3) {
                layoutText.retryCount++;
                retryTimer.restart();
            }
        }
    }

    Timer {
        id: retryTimer
        interval: 400
        repeat: false
        onTriggered: {
            if (!layoutText.hasLiveEvent && !devicesProcess.running)
                devicesProcess.running = true;
        }
    }

    Component.onCompleted: {
        devicesProcess.running = true;
    }

    // [HyprlandEventConnections] Отлавливаем событие переключения раскладки от Hyprland
    Connections {
        target: Hyprland // Целевой объект для прослушивания сигналов

        // onRawEvent(event) — обработчик сырых событий Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout") {
                layoutText.hasLiveEvent = true;
                // event.data содержит строку вида: "keyboard-device-name,Layout Name"
                let parts = event.data.split(",");
                if (parts.length > 1) {
                    layoutText.text = layoutText.formatLayout(parts.slice(1).join(",").trim());
                }
            }
        }
    }
}
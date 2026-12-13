// Component: Local - Индикатор текущей раскладки клавиатуры
import QtQuick
import Quickshell
import Quickshell.Hyprland

// [LocalWidget] Текстовый компонент отображения активной раскладки клавиатуры
Text {
    id: layoutText
    
    // Получаем текущую раскладку при старте с главной клавиатуры
    text: {
        for (let dev of Hyprland.devices.keyboards) {
            if (dev.main) return formatLayout(dev.activeKeymap);
        }
        return "EN"; // Значение по умолчанию, если основная клавиатура не найдена
    }
    
    color: "#F9EDD0" // Цвет текста раскладки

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

    // [HyprlandEventConnections] Отлавливаем событие переключения раскладки от Hyprland
    Connections {
        target: Hyprland // Целевой объект для прослушивания сигналов

        // onRawEvent(event) — обработчик сырых событий Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout") {
                // event.data содержит строку вида: "keyboard-device-name,Layout Name"
                let parts = event.data.split(",");
                if (parts.length > 1) {
                    layoutText.text = layoutText.formatLayout(parts[1].trim());
                }
            }
        }
    }
}
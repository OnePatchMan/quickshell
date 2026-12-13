// Component: Tray - Кнопка-переключатель системного трея с всплывающим меню (TrayMenu.qml)
import QtQuick
import "theme"

// [TrayButton] Кнопка трея в баре: показывает значок 󰍝/󰍠 и по клику раскрывает [TrayMenu]
Rectangle {
    id: root

    implicitWidth: 26          // Ширина кнопки трея
    implicitHeight: 26         // Высота кнопки трея
    radius: 13                 // Радиус скругления = половина размера (круглая кнопка)
    
    // Подсветка кнопки при наведении курсора или когда меню открыто
    color: trayButton.containsMouse || trayMenu.open ? Theme.hoverBg : "transparent"

    // [TrayIcon] Значок-стрелка на кнопке: 󰍝 (F035D) когда меню открыто, 󰍠 (F0360) когда закрыто
    Text {
        anchors.centerIn: parent                    // Значок всегда по центру кнопки
        text: trayMenu.open ? "󰍝" : "󰍠"             // Значок меняется в зависимости от состояния меню
        color: Theme.textPrimary                            // Цвет значка
        font.family: "JetBrainsMono Nerd Font Mono" // Шрифт с глифами иконки
        font.pixelSize: 15                          // Размер значка в пикселях
    }

    // [TrayClickArea] Область клика по кнопке: ловит наведение и клик, переключает меню
    MouseArea {
        id: trayButton
        anchors.fill: parent               // Область занимает всю кнопку
        hoverEnabled: true                 // Включает containsMouse для подсветки
        cursorShape: Qt.PointingHandCursor // Курсор-рука при наведении

        // onClicked — переключение видимости меню трея
        onClicked: {
            trayMenu.toggle(); // Вызов функции открытия/закрытия меню
        }
    }

    // [TrayMenu] Всплывающее меню с иконками трея (реализация в TrayMenu.qml)
    TrayMenu {
        id: trayMenu
        anchorItem: root // Меню привязывается к кнопке трея и выпадает под ней
    }
}

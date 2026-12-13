// Component: ShellRoot - Главное окно верхнего бара и общая компоновка виджетов
import Quickshell
import QtQuick
import "theme"
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pipewire

// [ShellRootComponentAlt] Альтернативный вариант главной оболочки Quickshell
ShellRoot {
    // Корневое окно верхней панели (PanelWindow создает поверхностное окно Wayland)
    PanelWindow {
        id: panel

        // Привязываем окно к верху экрана на всю ширину
        anchors {
            top: true   // Привязка к верхнему краю экрана
            left: true  // Привязка к левому краю экрана
            right: true // Привязка к правому краю экрана
        }

        implicitHeight: 40   // Неявная высота окна панели
        color: 'transparent' // Прозрачный цвет окна Wayland

        // [PanelContentContainerAlt] Контейнер содержимого панели
        Item {
            anchors.fill: parent // Заполняет всю площадь панели

            // [BackgroundRectangleAlt] Основной фон верхней панели с эффектом полупрозрачности
            Rectangle {
                anchors.top: parent.top     // Привязка к верху контейнера
                anchors.left: parent.left   // Привязка к левому краю контейнера
                anchors.right: parent.right // Привязка к правому краю контейнера
                height: 40                  // Высота фона панели
                color: Theme.panelBg          // Полупрозрачный темный фон под стеклянный блюр
                border.color: Theme.hoverBg     // Цвет обводки рамки
                border.width: 1             // Толщина обводки рамки

                // [BottomDividerLine] Тонкая линия-подчеркивание снизу панели для визуального разделения
                Rectangle {
                    anchors.left: parent.left   // Привязка линии к левому краю
                    anchors.right: parent.right // Привязка линии к правому краю
                    anchors.bottom: parent.bottom // Привязка линии к низу панели
                    height: 2                   // Высота линии-разделителя
                    color: Theme.borderColor            // Цвет линии-разделителя
                }
            }

            // [MainRowLayoutAlt] Основной контейнер (строка) для размещения виджетов на панели
            RowLayout {
                anchors.top: parent.top     // Привязка к верху контейнера
                anchors.left: parent.left   // Привязка к левому краю контейнера
                anchors.right: parent.right // Привязка к правому краю контейнера
                height: 40                  // Высота строки виджетов
                spacing: 7                  // Промежуток между виджетами
                anchors.leftMargin: 14      // Отступ строки слева
                anchors.rightMargin: 14     // Отступ строки справа

                // Левая часть панели: Логотип и рабочие столы
                Logo { }
                Workspace { }

                // [SpacerItemAlt] Растягивающийся элемент для разделения левой и правой групп виджетов
                Item {
                    Layout.fillWidth: true // Занимает всё доступное пространство
                    opacity: 0.0           // Полностью прозрачный разделитель
                }
                
                // [RightGroupRowAlt] Правая часть панели: системные виджеты (часы, трей, звук и т.д.)
                RowLayout {
                    spacing: 20 // Промежуток между системными виджетами
                    Local { }   // Виджет раскладки клавиатуры
                    Clock { }   // Виджет часов
                    Tray { }    // Виджет трея
                    Volume { }  // Виджет громкости
                    //Test { } // Тестовый виджет (отключен)
                }
            }
        }
    }
}
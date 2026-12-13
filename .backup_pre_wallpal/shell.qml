// Component: ShellRoot - Главное окно верхнего бара и общая компоновка виджетов
import Quickshell
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire

// [ShellRootComponent] Корневой компонент оболочки Quickshell
ShellRoot {
    // Центральное полноэкранное меню-дашборд
    Dashboard {
        id: dashboard
    }

    // IPC-обработчик для вызова из Hyprland (qs ipc call dashboard toggle)
    IpcHandler {
        target: "dashboard"
        function toggle(): void {
            dashboard.toggle();
        }
    }

    // Корневое окно верхней панели (PanelWindow создает поверхностное окно Wayland)
    PanelWindow {
        id: panel

        // Привязываем окно к верху экрана на всю ширину
        anchors {
            top: true   // Привязка к верхнему краю экрана
            left: true  // Привязка к левому краю экрана
            right: true // Привязка к правому краю экрана
        }

        implicitHeight: 44   // Неявная высота окна панели
        color: 'transparent' // Прозрачный цвет окна Wayland

        // [PanelContentContainer] Контейнер содержимого панели
        Item {
            anchors.fill: parent // Заполняет всю площадь панели
            opacity: dashboard.opening ? 0.0 : 1.0
            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }

            // [BackgroundRectangle] Основной фон верхней панели с эффектом полупрозрачности
            Rectangle {
                anchors.top: parent.top     // Привязка к верху контейнера
                anchors.left: parent.left   // Привязка к левому краю контейнера
                anchors.right: parent.right // Привязка к правому краю контейнера
                height: 40                  // Высота фона панели
                color: 'transparent'        // Полупрозрачный темный фон под стеклянный блюр
            }

            // [MainRowLayout] Основной контейнер (строка) для размещения виджетов на панели
            RowLayout {
                anchors.top: parent.top     // Привязка к верху контейнера
                anchors.left: parent.left   // Привязка к левому краю контейнера
                anchors.right: parent.right // Привязка к правому краю контейнера
                height: 40                  // Высота строки виджетов
                spacing: 7                  // Промежуток между группами виджетов
                anchors.leftMargin: 14      // Отступ строки слева
                anchors.rightMargin: 14     // Отступ строки справа

                // [LeftGroupContainer] Левая часть панели: Логотип и рабочие столы
                Rectangle {
                    anchors.top: parent.top     // Привязка к верху строки
                    anchors.left: parent.left   // Привязка к левому краю строки
                    anchors.topMargin: 3        // Отступ сверху от края строки
                    width: 62                  // Ширина контейнера левой группы
                    height: 41                  // Высота контейнера левой группы
                    color: '#cc18191a'          // Полупрозрачный темный фон под стеклянный блюр
                    border.color: '#111213'     // Цвет обводки рамки
                    border.width: 2             // Толщина обводки рамки
                    radius: 30                  // Радиус скругления углов контейнера

                    // [LeftGroupRow] Строка внутренних элементов левой группы
                    RowLayout {
                        anchors.centerIn: parent // Расположение по центру контейнера группы

                        Logo {
                            onClicked: dashboard.toggle()
                        }
                    }
                }

                Rectangle {
                    anchors.top: parent.top     // Привязка к верху строки
                    anchors.left: parent.left   // Привязка к левому краю строки
                    anchors.topMargin: 3        // Отступ сверху от края строки
                    anchors.leftMargin: 67
                    width: 350                  // Ширина контейнера левой группы
                    height: 41                  // Высота контейнера левой группы
                    color: '#cc18191a'          // Полупрозрачный темный фон под стеклянный блюр
                    border.color: '#111213'     // Цвет обводки рамки
                    border.width: 2             // Толщина обводки рамки
                    radius: 30                  // Радиус скругления углов контейнера

                    // [LeftGroupRow] Строка внутренних элементов левой группы
                    RowLayout {
                        anchors.centerIn: parent // Расположение по центру контейнера группы

                        Workspace { }            // Виджет рабочих столов
                    }
                }

                // [SpacerItem] Растягивающийся элемент для разделения левой и правой групп виджетов
                Item {
                    Layout.fillWidth: true // Занимает всё доступное пространство между группами
                    opacity: 0.0           // Полностью прозрачный разделитель
                }
                
                // [RightGroupContainer] Правая часть панели: системные виджеты (часы, трей, яркость, звук и т.д.)
                Rectangle {
                    anchors.top: parent.top     // Привязка к верху строки
                    anchors.right: parent.right // Привязка к правому краю строки
                    anchors.topMargin: 3        // Отступ сверху от края строки
                    width: Math.max(385, rightGroupRow.implicitWidth + 30) // Авто-ширина с запасом под ползунок яркости
                    height: 41                  // Высота контейнера правой группы
                    color: '#cc18191a'          // Полупрозрачный темный фон под стеклянный блюр
                    border.color: '#111213'     // Цвет обводки рамки
                    border.width: 2             // Толщина обводки рамки
                    radius: 30                  // Радиус скругления углов контейнера

                    // [RightGroupRow] Строка системных виджетов в правой группе
                    RowLayout {
                        id: rightGroupRow
                        anchors.centerIn: parent // Расположение по центру контейнера группы

                        spacing: 10              // Промежуток между системными виджетами
                        Local { }                // Виджет раскладки клавиатуры
                        Clock { }                // Виджет часов
                        Tray { }                 // Виджет трея
                        Brightness { }           // Ползунок яркости с иконкой солнца
                        Volume { }               // Виджет громкости звука
                    }
                }
            }
        }
    }
}
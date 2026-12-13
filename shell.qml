// Component: ShellRoot - Главное окно верхнего бара и общая компоновка виджетов
import Quickshell
import QtQuick
import "theme"
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire

// [ShellRootComponent] Корневой компонент оболочки Quickshell
ShellRoot {
    // Сервис уведомлений (забирает org.freedesktop.Notifications у swaync)
    Notifications {
        id: notificationsCenter
    }

    // Центральное полноэкранное меню-дашборд
    Dashboard {
        id: dashboard
        notifications: notificationsCenter
    }

    // Тонкая вертикальная боковая панель по клику на логотип
    ControlCenter {
        id: controlCenter
    }

    // IPC-обработчик для вызова из Hyprland (qs ipc call dashboard toggle)
    IpcHandler {
        target: "dashboard"
        function toggle(): void {
            if (controlCenter.open) controlCenter.close();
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
                    id: logoPill
                    Layout.preferredWidth: 62   // Ширина контейнера левой группы
                    Layout.preferredHeight: 41  // Высота контейнера левой группы
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 3         // Отступ сверху от края строки
                    color: Theme.panelBg          // Полупрозрачный темный фон под стеклянный блюр
                    border.color: Theme.borderColor     // Цвет обводки рамки
                    border.width: 2             // Толщина обводки рамки
                    radius: 30                  // Радиус скругления углов контейнера

                    // [LeftGroupRow] Строка внутренних элементов левой группы
                    RowLayout {
                        anchors.centerIn: parent // Расположение по центру контейнера группы

                        Logo {
                            onClicked: {
                                if (dashboard.opening) dashboard.close();
                                controlCenter.toggle();
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 350  // Ширина контейнера рабочих столов
                    Layout.preferredHeight: 41  // Высота контейнера рабочих столов
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 3         // Отступ сверху от края строки
                    color: Theme.panelBg          // Полупрозрачный темный фон под стеклянный блюр
                    border.color: Theme.borderColor     // Цвет обводки рамки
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
                
                // [RightGroupContainer] Правая часть панели: раскладка, время и день недели
                Rectangle {
                    Layout.preferredWidth: Math.max(150, rightGroupRow.implicitWidth + 30)
                    Layout.preferredHeight: 41  // Высота контейнера правой группы
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 3         // Отступ сверху от края строки
                    color: Theme.panelBg          // Полупрозрачный темный фон под стеклянный блюр
                    border.color: Theme.borderColor     // Цвет обводки рамки
                    border.width: 2             // Толщина обводки рамки
                    radius: 30                  // Радиус скругления углов контейнера

                    // [RightGroupRow] Строка виджетов в правой группе
                    RowLayout {
                        id: rightGroupRow
                        anchors.centerIn: parent // Расположение по центру контейнера группы

                        spacing: 10              // Промежуток между виджетами
                        Local { }                // Виджет раскладки клавиатуры
                        Clock { }                // Виджет времени и дня недели
                    }
                }
            }

            // [CenterWeatherPill] Пилюля погоды строго по центру панели, открывает Dashboard
            WeatherPill {
                anchors.top: parent.top
                anchors.topMargin: 3
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: {
                    if (controlCenter.open) controlCenter.close();
                    dashboard.toggle();
                }
            }
        }
    }
}
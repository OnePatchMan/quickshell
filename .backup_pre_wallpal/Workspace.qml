// Component: Workspace - Отображает список рабочих столов Hyprland и управляет их переключением
import Quickshell
import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland

// [WorkspaceRowLayout] Строка контейнера рабочих столов Hyprland
RowLayout {
    spacing: 6 // Промежуток между кнопками рабочих столов

    // [WorkspaceRepeater] Повторитель для создания 10 кнопок рабочих столов
    Repeater {
        model: 10 // Количество рабочих столов в модели

        // [WorkspaceButton] Кнопка отдельного рабочего стола
        Rectangle {
            id: wsButton
            required property int index // Индекс элемента в повторителе (0-9)

            property var ws: Hyprland.workspace.values.find(w => w.id === index + 1) // Объект рабочего стола из Hyprland
            property bool isActive: Hyprland.focusedWorkspace?.id === (index + 1)   // Флаг активного рабочего стола

            implicitWidth: label.implicitWidth + 14 // Ширина кнопки зависит от ширины текста
            implicitHeight: 22                      // Фиксированная высота кнопки рабочего стола
            radius: 6                               // Скругление углов кнопки

            color: isActive ? '#676a6e' : "transparent" // Цвет фона меняется в зависимости от активности
        
            // Анимация изменения цвета фона кнопки
            Behavior on color {
                ColorAnimation { duration: 75 } // Длительность анимации цвета
            }

            // [WorkspaceLabel] Текст номера рабочего стола на кнопке
            Text {
                id: label
                anchors.centerIn: parent               // Текст по центру кнопки
                text: wsButton.index + 1               // Отображаемый номер рабочего стола (1-10)
                color: wsButton.isActive ? '#FAF4D9' : '#645C58' // Цвет текста зависит от активности

                font {
                    family: "SF Mono"  // Семейство шрифта номера
                    pixelSize: 17      // Размер шрифта в пикселях
                    weight: 500        // Плотность шрифта
                }
            }

            // [WorkspaceMouseArea] Область клика по кнопке рабочего стола
            MouseArea {
                anchors.fill: parent // Заполняет всю кнопку рабочего стола
                // onClicked — переключение на выбранный рабочий стол в Hyprland
                onClicked: {
                    Hyprland.dispatch("workspace " + (wsButton.index + 1)); // Вызов команды смены workspace
                }
            }
        }
    }
}
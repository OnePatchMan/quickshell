// Component: Logo - Отображает логотип/иконку и открывает кастомное меню-дашборд при клике
import QtQuick
import "theme"
import Quickshell
import Quickshell.Io

// [LogoWidget] Кнопка-логотип для вызова кастомного меню-дашборда
Rectangle {
    id: root

    // Сигнал клика для вызова дашборда в shell.qml
    signal clicked()

    color: mouseArea.containsMouse ? Theme.accent : Theme.cardBg // Подсветка при наведении
    implicitWidth:  45  // Ширина кнопки логотипа
    implicitHeight: 33  // Высота кнопки логотипа
    radius: 50           // Радиус скругления углов кнопки

    Behavior on color {
        ColorAnimation { duration: 150 }
    }

    // [LogoImage] Изображение логотипа (картинка archqs.png)
    Image {
        anchors.centerIn: parent                // Картинка по центру кнопки
        source: Qt.resolvedUrl("archqs.png")    // Путь к файлу изображения логотипа
        width: 27; height: 27                   // Размеры изображения логотипа
        fillMode: Image.PreserveAspectFit       // Сохранение пропорций изображения
        
        onStatusChanged: {
            if (status === Image.Error) {
                console.log("Ошибка загрузки картинки: " + source)
            }
        }
    }

    // [LogoMouseArea] Область взаимодействия мыши для логотипа
    MouseArea {
        id: mouseArea
        anchors.fill: parent               // Заполняет всю кнопку логотипа
        hoverEnabled: true                 // Включает отслеживание наведения курсора
        cursorShape: Qt.PointingHandCursor // Изменяет курсор на руку при наведении
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        // onClicked — обработчик клика по логотипу: левый клик открывает дашборд, правый клик — SwayNC
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                swayncProcess.running = true;
            } else {
                root.clicked();
            }
        }
    }

    // [SwayncProcess] Запасной вызов swaync по правому клику
    Process {
        id: swayncProcess
        command: ["swaync-client", "-t", "-sw"]
    }
}

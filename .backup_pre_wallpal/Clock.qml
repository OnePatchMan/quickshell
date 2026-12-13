// Component: Clock - Отображает время (часы, минуты, секунды) и открывает всплывающее окно календаря по клику
import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

// [ClockWidget] Виджет часов в правой группе панели, по клику открывает [CalendarPopup]
Item {
    id: clockRoot
    implicitWidth: textItem.implicitWidth   // Ширина виджета: по ширине текста времени
    implicitHeight: textItem.implicitHeight // Высота виджета: по высоте текста времени

    // [ClockText] Текст времени в панели: значок + "чч:мм:сс"
    Text {
        id: textItem
        text: "󱑂 " + Qt.formatDateTime(clock.date, "hh:mm:ss") // Значок часов + текущее время из [SystemClock]
        color: "#705A55" // Цвет текста времени

        font{
            family: "MesloLGS NF"     // Шрифт текста
            letterSpacing: -0.5       // Небольшое уплотнение букв
            pixelSize: 17             // Размер текста
            weight: 700               // Жирное начертание
        }
    }

    // [SystemClock] Источник точного времени системы
    SystemClock{
        id: clock
        precision: SystemClock.Seconds // Обновляться раз в секунду
    }

    // [ClockClickArea] Зона клика по виджету: открывает/закрывает [CalendarPopup]
    MouseArea {
        anchors.fill: parent                 // Зона = весь виджет
        cursorShape: Qt.PointingHandCursor   // Курсор-рука при наведении
        onClicked: {
            if (calendarPopup.visible) {     // Календарь открыт — закрываем
                calendarPopup.opening = false // Прячем панель за верхнюю границу
                closeTimer.restart()          // Окно скрывается после завершения анимации
            } else {                          // Календарь закрыт — открываем
                calendarPopup.visible = true
            }
        }
    }

    // [CalendarCloseTimer] Таймер задержки закрытия: дает анимации спрятать панель до скрытия окна
    Timer {
        id: closeTimer
        interval: 150                        // Задержка = длительность анимации
        onTriggered: calendarPopup.visible = false // Скрываем окно календаря
    }

    // [CalendarPopup] Всплывающее окно календаря: привязано к [ClockWidget], выпадает сверху вниз
    PopupWindow {
        id: calendarPopup
        width: 300            // Ширина окна календаря
        height: 280           // Высота окна календаря
        visible: false        // Изначально скрыто
        color: "transparent"  // Фон окна прозрачный, виден только [CalendarBackground]

        property bool opening: false // Анимация выпадения: true после показа

        onVisibleChanged: {                          // При каждом показе перезапускаем анимацию
            if (visible) {
                opening = false                      // Панель мгновенно прячется за верхней границей
                Qt.callLater(() => opening = true)   // И на следующем кадре выкатывается вниз
            }
        }

        anchor {
            item: clockRoot          // Якорь — виджет часов в панели
            edges: Edges.Bottom      // Прижимаемся к нижней грани виджета
            gravity: Edges.Bottom    // Окно растет вниз от виджета
            rect.x: 170              // Смещение точки привязки по горизонтали
            rect.y: 32               // Смещение точки привязки по вертикали (ниже часов)
        }

        Item {
            anchors.fill: parent // Контейнер на всё окно
            clip: true           // Обрезает содержимое: панель выезжает из-под верхней грани

            // [CalendarBackground] Фон календаря (сам выезжающий прямоугольник)
            Rectangle {
                id: popupBg
                width: parent.width     // Ширина контейнера
                height: parent.height   // Высота контейнера
                color: "#d9181818"      // Полупрозрачный стеклянный фон с блюром
                border.color: "#111213" // Обводка как у главной панели
                border.width: 2         // Толщина обводки — 2px
                radius: 8               // Скругление углов

                // Панель выкатывается сверху вниз: из-за clip виден только её выезжающий край
                y: calendarPopup.opening ? 0 : -height // При открытии 0, до анимации спрятана выше окна
                opacity: calendarPopup.opening ? 1 : 0 // Появление с прозрачности

                Behavior on y {                              // Плавный выезд по вертикали
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {                        // Плавное проявление
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                property int animDirection: 1 // Направление последнего перелистывания: 1 = вперед, -1 = назад

                //[CalendarContent] Содержимое календаря: шапка, дни недели, сетка дней
                ColumnLayout {
                    anchors.fill: parent // Заполняет фон календаря
                    anchors.margins: 12  // Отступы от краев фона
                    spacing: 8           // Промежутки между блоками

                    // [CalendarHeader] Шапка календаря: заголовок "Месяц Год" + кнопки переключения
                    RowLayout {
                        Layout.fillWidth: true // Шапка на всю ширину календаря

                        // [MonthYearTitle] Заголовок с названием месяца и годом
                        Text {
                            text: Qt.formatDateTime(new Date(grid.year, grid.month, 1), "MMMM yyyy") // Текущий показанный месяц из [MonthGrid]
                            color: "#F9EDD0"               // Цвет заголовка
                            font.pixelSize: 15             // Размер шрифта
                            font.bold: true                // Жирный заголовок
                            Layout.fillWidth: true         // Занимает все свободное место в шапке
                            horizontalAlignment: Text.AlignHLeft // Текст прижат влево
                            verticalAlignment: Text.AlignVCenter  // Текст по центру вертикали
                            Layout.alignment: Qt.AlignVCenter     // Блок по центру вертикали шапки
                        }

                        // [MonthNavRow] Кнопки переключения месяцев
                        Row {
                            spacing: 8                    // Промежуток между кнопками
                            Layout.alignment: Qt.AlignVCenter // Кнопки по центру вертикали шапки

                            // [MonthPrevButton] Кнопка "предыдущий месяц"
                            Text {
                                text: ""                       // Глиф-стрелка влево
                                color: "#705A55"               // Цвет кнопки
                                font.family: "MesloLGS NF"     // Шрифт с нужными глифами
                                font.pixelSize: 16             // Размер глифа
                                MouseArea {
                                    anchors.fill: parent              // Зона = вся кнопка
                                    cursorShape: Qt.PointingHandCursor // Курсор-рука
                                    onClicked: {
                                        popupBg.animDirection = -1;   // Анимация перелистывания: справа налево
                                        slideAnim.restart();          // Запускаем [MonthSlideAnimation]
                                        grid.month = grid.month - 1;  // Переключаем [MonthGrid] на месяц назад
                                    }
                                }
                            }

                            // [MonthNextButton] Кнопка "следующий месяц"
                            Text {
                                text: ""                       // Глиф-стрелка вправо
                                color: "#705A55"               // Цвет кнопки
                                font.family: "MesloLGS NF"     // Шрифт с нужными глифами
                                font.pixelSize: 16             // Размер глифа
                                MouseArea {
                                    anchors.fill: parent              // Зона = вся кнопка
                                    cursorShape: Qt.PointingHandCursor // Курсор-рука
                                    onClicked: {
                                        popupBg.animDirection = 1;    // Анимация перелистывания: слева направо
                                        slideAnim.restart();          // Запускаем [MonthSlideAnimation]
                                        grid.month = grid.month + 1;  // Переключаем [MonthGrid] на месяц вперед
                                    }
                                }
                            }
                        }
                    }

                    // [DayOfWeekHeader] Строка с сокращенными названиями дней недели
                    DayOfWeekRow {
                        Layout.fillWidth: true     // Строка на всю ширину календаря
                        locale: grid.locale        // Локаль как у [MonthGrid] (ru_RU)
                        delegate: Text {
                            text: model.shortSymbol             // Сокращенное название дня ("пн", "вт"...)
                            horizontalAlignment: Text.AlignHCenter // Название по центру ячейки
                            color: "#705A55"                    // Цвет названий
                            font.pixelSize: 12                  // Размер шрифта
                            font.bold: true                     // Жирные названия
                        }
                    }

                    // [MonthGridArea] Область сетки дней: обрезает сетку при анимации перелистывания
                    Item {
                        Layout.fillWidth: true  // Область на всю ширину календаря
                        Layout.fillHeight: true // Область занимает всю оставшуюся высоту
                        clip: true              // Обрезает сетку при выезде за границы

                        // [MonthGrid] Сетка дней показываемого месяца
                        MonthGrid {
                            id: grid
                            width: parent.width    // Сетка на всю ширину области
                            height: parent.height  // Сетка на всю высоту области
                            month: new Date().getMonth()   // Начальный месяц — текущий
                            year: new Date().getFullYear() // Начальный год — текущий
                            locale: Qt.locale("ru_RU")     // Русская локаль (неделя, названия)

                            // [DayCellText] Отдельное число в сетке
                            delegate: Text {
                                required property var model // Данные дня: число, месяц, today и т.д.
                                text: model.day                                // Число дня
                                horizontalAlignment: Text.AlignHCenter         // Число по центру ячейки
                                verticalAlignment: Text.AlignVCenter           // Число по центру вертикали
                                color: {
                                    if (model.month !== grid.month) return "#505050" // Чужой месяц — тусклое число
                                    if (model.today) return "#7DAA96"                // Сегодняшний день — акцентный цвет
                                    if (model.date && model.date.getDay() === 5) return "#e06c75" // Красный для пятниц
                                    return "#CFD2D6"                                 // Обычный день
                                }
                                font.pixelSize: 13        // Размер числа
                                font.bold: model.today    // Сегодняшнее число — жирное

                                // [TodayHighlight] Кружок-подсветка под сегодняшним числом
                                Rectangle {
                                    anchors.centerIn: parent         // Кружок по центру числа
                                    width: 24                        // Диаметр кружка
                                    height: 24                       // Диаметр кружка
                                    color: model.today ? "#2a3a34" : "transparent" // Заливка только у сегодняшнего дня
                                    radius: 4                        // Скругление кружка
                                    z: -1                            // Кружок под текстом числа
                                }
                            }
                        }

                        // [MonthSlideAnimation] Анимация перелистывания месяца (сдвиг + проявление сетки)
                        ParallelAnimation {
                            id: slideAnim
                            NumberAnimation {
                                target: grid                                 // Анимируем [MonthGrid]
                                property: "x"                                // Сдвиг по горизонтали
                                from: parent.width * popupBg.animDirection * 0.3 // Старт: 30% ширины в сторону перелистывания
                                to: 0                                        // Финиш: сетка на месте
                                duration: 180                                // Длительность сдвига
                                easing.type: Easing.OutCubic                 // Плавное затухание
                            }
                            NumberAnimation {
                                target: grid                                 // Анимируем [MonthGrid]
                                property: "opacity"                          // Прозрачность сетки
                                from: 0                                      // Старт: полностью прозрачна
                                to: 1                                        // Финиш: непрозрачна
                                duration: 180                                // Длительность проявления
                                easing.type: Easing.OutCubic                 // Плавное затухание
                            }
                        }
                    }
                }
            }
        }
    }
}

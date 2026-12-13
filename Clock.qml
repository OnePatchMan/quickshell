// Component: Clock - Отображает время (часы, минуты, секунды) и открывает всплывающее окно календаря по клику
import Quickshell
import Quickshell.Wayland
import QtQuick
import "theme"
import QtQuick.Layouts
import QtQuick.Controls

// [ClockWidget] Виджет часов в правой группе панели, по клику открывает [CalendarPopup]
Item {
    id: clockRoot
    implicitWidth: textItem.implicitWidth   // Ширина виджета: по ширине текста времени
    implicitHeight: textItem.implicitHeight // Высота виджета: по высоте текста времени

    readonly property var weekdays: ["Воскресенье", "Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота"]

    function shiftMonth(delta) {
        let d = new Date(grid.year, grid.month + delta, 1);
        popupBg.animDirection = delta > 0 ? 1 : -1;
        slideAnim.restart();
        grid.year = d.getFullYear();
        grid.month = d.getMonth();
    }

    function resetToToday() {
        let now = new Date();
        let diff = (now.getFullYear() - grid.year) * 12 + (now.getMonth() - grid.month);
        if (diff === 0) return;
        popupBg.animDirection = diff > 0 ? 1 : -1;
        slideAnim.restart();
        grid.year = now.getFullYear();
        grid.month = now.getMonth();
    }

    // [ClockText] Текст времени в панели: значок + "чч:мм:сс · День"
    Text {
        id: textItem
        text: "󱑂 " + Qt.formatDateTime(clock.date, "hh:mm:ss") + " · " + clockRoot.weekdays[clock.date.getDay()] // Значок часов + время + день недели
        color: Theme.accent // Цвет текста времени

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
            rect.x: Math.max(clockRoot.width / 2, clockRoot.width - calendarPopup.width / 2)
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
                color: Theme.popupBg      // Полупрозрачный стеклянный фон с блюром
                border.color: Theme.borderColor // Обводка как у главной панели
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

                        // [MonthYearTitle] Заголовок с названием месяца и годом (клик возвращает к текущему месяцу)
                        Text {
                            text: Qt.formatDateTime(new Date(grid.year, grid.month, 1), "MMMM yyyy") // Текущий показанный месяц из [MonthGrid]
                            color: Theme.textPrimary               // Цвет заголовка
                            font.pixelSize: 15             // Размер шрифта
                            font.bold: true                // Жирный заголовок
                            Layout.fillWidth: true         // Занимает все свободное место в шапке
                            horizontalAlignment: Text.AlignHLeft // Текст прижат влево
                            verticalAlignment: Text.AlignVCenter  // Текст по центру вертикали
                            Layout.alignment: Qt.AlignVCenter     // Блок по центру вертикали шапки

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: clockRoot.resetToToday()
                            }
                        }

                        // [MonthNavRow] Кнопки переключения месяцев
                        Row {
                            spacing: 6                    // Промежуток между кнопками
                            Layout.alignment: Qt.AlignVCenter // Кнопки по центру вертикали шапки

                            // [MonthPrevButton] Кнопка "предыдущий месяц"
                            Rectangle {
                                width: 24
                                height: 24
                                radius: 6
                                color: prevMonthMouse.containsMouse ? Theme.hoverBg : Theme.cardBg
                                border.color: Theme.borderColor
                                border.width: 1

                                Text {
                                    anchors.centerIn: parent
                                    text: String.fromCodePoint(0xF0141) // 󰅁
                                    color: Theme.accent
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 15
                                }

                                MouseArea {
                                    id: prevMonthMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: clockRoot.shiftMonth(-1)
                                }
                            }

                            // [MonthNextButton] Кнопка "следующий месяц"
                            Rectangle {
                                width: 24
                                height: 24
                                radius: 6
                                color: nextMonthMouse.containsMouse ? Theme.hoverBg : Theme.cardBg
                                border.color: Theme.borderColor
                                border.width: 1

                                Text {
                                    anchors.centerIn: parent
                                    text: String.fromCodePoint(0xF0142) // 󰅂
                                    color: Theme.accent
                                    font.family: "JetBrainsMono Nerd Font"
                                    font.pixelSize: 15
                                }

                                MouseArea {
                                    id: nextMonthMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: clockRoot.shiftMonth(1)
                                }
                            }
                        }
                    }

                    // [CalendarBody] Общая область шапки дней недели и сетки дней (с фоном колонки пятницы)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // [FridayColumnBg] Выделение всей колонки пятницы (5-я колонка, индекс 4)
                        Rectangle {
                            x: (parent.width / 7) * 4 + 2
                            y: 0
                            width: Math.max(0, (parent.width / 7) - 4)
                            height: parent.height
                            radius: 8
                            color: Qt.rgba(1.0, 1.0, 1.0, 0.09)
                            border.color: Qt.rgba(1.0, 0.24, 0.30, 0.55)
                            border.width: 1
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 4

                            // [DayOfWeekHeader] Буквы дней недели над каждой из 7 колонок
                            Row {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 20
                                spacing: 0

                                Repeater {
                                    model: ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
                                    delegate: Text {
                                        required property string modelData
                                        required property int index
                                        width: parent.width / 7
                                        height: parent.height
                                        text: modelData
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                        color: index === 4 ? "#ff2e3b" : Theme.accent
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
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
                                    spacing: 0
                                    month: new Date().getMonth()   // Начальный месяц — текущий
                                    year: new Date().getFullYear() // Начальный год — текущий
                                    locale: Qt.locale("ru_RU")     // Русская локаль (неделя с понедельника)

                                    // [DayCellText] Отдельное число в сетке
                                    delegate: Text {
                                        required property var model // Данные дня: число, месяц, today и т.д.
                                        text: model.day                                // Число дня
                                        horizontalAlignment: Text.AlignHCenter         // Число по центру ячейки
                                        verticalAlignment: Text.AlignVCenter           // Число по центру вертикали
                                        color: {
                                            if (model.month !== grid.month) return Theme.textMuted // Чужой месяц — тусклое число
                                            if (model.today) return Theme.textPrimary              // Сегодняшний день — контрастный светлый
                                            if (model.date && model.date.getDay() === 5) return "#ff2e3b" // Ярко-красный для пятницы
                                            return Theme.textPrimary                               // Обычный день
                                        }
                                        font.pixelSize: 13        // Размер числа
                                        font.bold: model.today || (model.month === grid.month && model.date && model.date.getDay() === 5)

                                        // [TodayHighlight] Подсветка под сегодняшним числом
                                        Rectangle {
                                            anchors.centerIn: parent         // По центру числа
                                            width: 24
                                            height: 24
                                            color: model.today ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : "transparent"
                                            border.color: model.today ? Theme.accent : "transparent"
                                            border.width: model.today ? 1 : 0
                                            radius: 6
                                            z: -1
                                        }
                                    }
                                }

                                // Перемотка месяцев колесиком мыши
                                WheelHandler {
                                    onWheel: event => {
                                        if (event.angleDelta.y > 0) clockRoot.shiftMonth(-1);
                                        else if (event.angleDelta.y < 0) clockRoot.shiftMonth(1);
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
    }
}

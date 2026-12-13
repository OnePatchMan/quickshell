// Component: TrayMenu - Всплывающее меню с иконками системного трея
import QtQuick
import "theme"
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Io

// [TrayMenuController] Контроллер меню трея: хранит состояние и владеет обоими окнами
QtObject {
    id: root

    property bool open: false            // Открыта ли панель менюшки (переключается [TrayButton])
    property Item anchorItem: null       // Кнопка в баре, к которой привязана и под которой раскрывается панель
    property var activeItem: null        // Элемент трея, для которого открыто контекстное меню (ПКМ по иконке)
    property Item activeAnchor: null     // Делегат иконки в панели, к которому привязывается контекстное меню

    // onOpenChanged — срабатывает при переключении open: при закрытии панели сворачиваем и контекстное меню
    onOpenChanged: if (!open) closeAll();

    // toggle() — открыть/закрыть панель менюшки (вызывается из [TrayButton])
    function toggle() {
        open = !open;
    }

    // closeAll() — полное закрытие: панель + контекстное меню (после выбора действия или клика по иконке)
    function closeAll() {
        open = false;
        activeItem = null;
        activeAnchor = null;
    }

    // [TrayProcessKiller] Процесс для завершения приложений (запасной вариант закрытия через killall)
    property Process processKiller: Process {}

    // [TrayAppMenuOpener] Открыватель собственного меню приложения в трее (DBusMenu)
    property QsMenuOpener appMenuOpener: QsMenuOpener {
        menu: root.activeItem ? root.activeItem.menu : null // Меню выбранного элемента трея
    }

    // findQuitEntry() — ищет в собственном меню приложения пункт выхода ("Выйти", "Quit" и т.п.)
    function findQuitEntry() {
        if (!appMenuOpener.children) return null;            // Меню не открыто/не существует
        var entries = appMenuOpener.children.values;         // Все пункты меню приложения
        var patterns = ["выйти", "выход", "quit", "exit", "закрыть", "завершить", "close"]; // Что ищем
        for (var p = 0; p < patterns.length; p++) {          // Перебираем шаблоны названий
            for (var i = 0; i < entries.length; i++) {       // Перебираем пункты меню
                var entry = entries[i];
                // Пропускаем разделители, отключенные пункты и подменю
                if (!entry || entry.isSeparator || entry.hasChildren || !entry.enabled) continue;
                var text = (entry.text || "").toLowerCase(); // Текст пункта в нижнем регистре
                if (text.indexOf(patterns[p]) !== -1) return entry; // Совпадение найдено
            }
        }
        return null; // Штатного пункта выхода нет
    }

    // [TrayPopup] Панель менюшки с иконками трея: привязана к [TrayButton], выпадает сверху вниз
    property PopupWindow popupWindow: PopupWindow {
        id: trayPopup
        visible: root.open                                        // Видна только когда меню открыто
        color: "transparent"                                      // Фон окна прозрачный
        implicitWidth: trayRow.implicitWidth + 24                 // Ширина: ряд иконок + внутренние отступы
        implicitHeight: trayRow.implicitHeight + 14               // Высота: ряд иконок + внутренние отступы

        property bool opening: false                              // Анимация выпадения: true после показа
        onVisibleChanged: {                                       // При каждом показе перезапускаем анимацию
            if (visible) {
                opening = false                                   // Панель мгновенно прячется за верхней границей
                Qt.callLater(() => trayPopup.opening = true)      // И на следующем кадре выкатывается вниз
            }
        }

        anchor {
            item: root.anchorItem                                 // Якорь — кнопка [TrayButton] в баре
            edges: Edges.Bottom                                   // Прижимаемся к нижней грани кнопки
            gravity: Edges.Bottom                                 // Панель растет вниз от кнопки
            rect.x: root.anchorItem ? root.anchorItem.width / 2 : 0 // Точка привязки: центр кнопки по горизонтали
            rect.y: root.anchorItem ? root.anchorItem.height + 8 : 0 // Точка привязки: 8px ниже кнопки
        }

        Item {
            anchors.fill: parent // Контейнер на всё окно
            clip: true           // Обрезает содержимое: панель выезжает из-под верхней грани

            // [TrayPopupBackground] Фон панели менюшки (сам выезжающий прямоугольник)
            Rectangle {
                id: popupRect
                width: parent.width          // Ширина контейнера
                height: parent.height        // Высота контейнера
                color: Theme.background             // Тёмный фон панели
                border.color: Theme.borderColor      // Обводка как у главной панели
                border.width: 2              // Толщина обводки — 2px
                radius: 8                    // Скругление углов

                // Панель выкатывается сверху вниз: из-за clip виден только её выезжающий край
                y: trayPopup.opening ? 0 : -height // При открытии 0, до анимации спрятана выше окна
                opacity: trayPopup.opening ? 1 : 0 // Появление с прозрачности

                Behavior on y {                              // Плавный выезд по вертикали
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {                        // Плавное проявление
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                // [TrayPopupClickTrap] Ловушка кликов: не дает кликам внутри панели уйти в окна под ней
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton // Ловим обе кнопки мыши
                    onClicked: (mouse) => mouse.accepted = true     // Гасим клик
                    onPressed: (mouse) => mouse.accepted = true     // Гасим и нажатие
                }

                // [TrayIconsRow] Горизонтальный ряд иконок всех приложений из системного трея
                RowLayout {
                    id: trayRow
                    anchors.centerIn: parent // Ряд по центру панели
                    spacing: 14              // Промежуток между иконками

                    Repeater {
                        model: SystemTray.items // Все элементы системного трея

                        // [TrayIconEntry] Иконка одного приложения трея
                        delegate: Item {
                            id: trayDelegate
                            required property var modelData // Данные конкретного элемента трея

                            implicitWidth: 20   // Ширина ячейки иконки
                            implicitHeight: 20  // Высота ячейки иконки

                            // [TrayIconHighlight] Подсветка иконки при наведении
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -5 // Зона подсветки чуть больше самой иконки
                                radius: 5           // Скругленный квадратик подсветки
                                color: Theme.hoverBg    // Цвет подсветки
                                visible: iconMouse.containsMouse // Видна только при наведении
                            }

                            // [TrayIconImage] Картинка иконки приложения
                            Image {
                                anchors.centerIn: parent            // По центру ячейки
                                width: 20                           // Ширина иконки
                                height: 20                          // Высота иконки
                                source: trayDelegate.modelData.icon // Иконка из элемента трея
                                fillMode: Image.PreserveAspectFit   // Не искажать пропорции
                            }

                            // [TrayIconClickArea] Зона клика по иконке: ЛКМ — активация, ПКМ — контекстное меню
                            MouseArea {
                                id: iconMouse
                                anchors.fill: parent
                                anchors.margins: -5                                // Зона чуть больше иконки
                                hoverEnabled: true                                 // Следим за наведением
                                cursorShape: Qt.PointingHandCursor                 // Курсор-рука
                                acceptedButtons: Qt.LeftButton | Qt.RightButton    // Реагируем на обе кнопки

                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) {
                                        // ПКМ: контекстное меню приложения выпадает под иконкой
                                        root.activeItem = trayDelegate.modelData; // Запоминаем приложение
                                        root.activeAnchor = trayDelegate;         // Якорь меню — эта иконка
                                    } else {
                                        // ЛКМ: активируем приложение и закрываем меню
                                        trayDelegate.modelData.activate();
                                        root.closeAll();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // [TrayAppContextMenu] Контекстное меню приложения («Открыть / Меню / Выключить»)
    property PopupWindow menuWindow: PopupWindow {
        id: appMenu
        visible: root.activeAnchor !== null              // Видно, когда выбрана иконка для ПКМ-меню
        color: "transparent"                             // Фон окна прозрачный
        implicitWidth: 140                               // Ширина меню
        implicitHeight: colLayout.implicitHeight + 2     // Высота: список пунктов + рамка

        property bool opening: false                     // Анимация выпадения: true после показа
        onVisibleChanged: {                              // При каждом показе перезапускаем анимацию
            if (visible) {
                opening = false                          // Меню мгновенно прячется за верхней границей
                Qt.callLater(() => appMenu.opening = true) // И на следующем кадре выкатывается вниз
            }
        }

        anchor {
            item: root.activeAnchor ? root.activeAnchor : trayRow // Якорь на иконку или ряд
            edges: Edges.Bottom                          // Прижимаемся к нижней грани иконки
            gravity: Edges.Bottom                        // Меню растет вниз от иконки
            rect.x: root.activeAnchor ? root.activeAnchor.width / 2 : 0 // Точка: центр иконки
            rect.y: root.activeAnchor ? root.activeAnchor.height + 4 : 0 // Точка: 4px ниже иконки
        }

        Item {
            anchors.fill: parent // Контейнер на всё окно
            clip: true           // Обрезает содержимое для анимации выезда

            // [TrayAppMenuBackground] Фон контекстного меню (сам выезжающий прямоугольник)
            Rectangle {
                id: menuContent
                width: parent.width     // Ширина контейнера
                height: parent.height   // Высота контейнера
                color: Theme.background        // Тёмный фон меню
                border.color: Theme.borderColor // Обводка как у главной панели
                border.width: 2         // Толщина обводки — 2px
                radius: 6               // Скругление углов

                // Меню выкатывается сверху вниз при открытии
                y: appMenu.opening ? 0 : -height // При открытии 0, до анимации спрятано выше окна
                opacity: appMenu.opening ? 1 : 0 // Появление с прозрачности

                Behavior on y {                              // Плавный выезд по вертикали
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {                        // Плавное проявление
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                // [TrayAppMenuClickTrap] Ловушка кликов: клики внутри меню никуда не проваливаются
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton // Ловим обе кнопки мыши
                    onClicked: (mouse) => mouse.accepted = true     // Гасим клик
                    onPressed: (mouse) => mouse.accepted = true     // Гасим и нажатие
                }

                // [TrayAppMenuEntries] Вертикальный список пунктов контекстного меню
                ColumnLayout {
                    id: colLayout
                    anchors.left: parent.left   // Растягиваем список по ширине меню
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 1          // Отступ внутрь от рамки
                    spacing: 0                  // Пункты идут вплотную

                    // [TrayAppMenuOpenEntry] ПУНКТ "Открыть"
                    Item {
                        Layout.fillWidth: true          // Пункт на всю ширину меню
                        Layout.preferredHeight: 32      // Высота пункта

                        Rectangle {
                            anchors.fill: parent        // Подложка пункта
                            color: openMouse.containsMouse ? Theme.hoverBg : "transparent" // Подсветка при наведении
                            radius: 4                   // Скругление подсветки
                        }

                        Text {
                            anchors.fill: parent            // Текст на весь пункт
                            text: "Открыть"                 // Название пункта
                            color: Theme.textPrimary                // Цвет текста
                            font.pixelSize: 12              // Размер шрифта
                            verticalAlignment: Text.AlignVCenter // Текст по центру вертикали
                            leftPadding: 12                 // Отступ текста слева
                        }

                        // [TrayOpenEntryClickArea] Зона клика пункта "Открыть"
                        MouseArea {
                            id: openMouse
                            anchors.fill: parent
                            hoverEnabled: true                     // Подсветка при наведении
                            cursorShape: Qt.PointingHandCursor     // Курсор-рука
                            onClicked: {
                                if (root.activeItem) root.activeItem.activate(); // Запускаем приложение
                                root.closeAll(); // закрываем все меню
                            }
                        }
                    }

                    // [TrayAppMenuSecondaryEntry] ПУНКТ "Меню"
                    Item {
                        Layout.fillWidth: true          // Пункт на всю ширину меню
                        Layout.preferredHeight: 32      // Высота пункта

                        Rectangle {
                            anchors.fill: parent        // Подложка пункта
                            color: menuMouse.containsMouse ? Theme.hoverBg : "transparent" // Подсветка при наведении
                            radius: 4                   // Скругление подсветки
                        }

                        Text {
                            anchors.fill: parent            // Текст на весь пункт
                            text: "Меню"                    // Название пункта
                            color: Theme.textPrimary                // Цвет текста
                            font.pixelSize: 12              // Размер шрифта
                            verticalAlignment: Text.AlignVCenter // Текст по центру вертикали
                            leftPadding: 12                 // Отступ текста слева
                        }

                        // [TraySecondaryEntryClickArea] Зона клика пункта "Меню"
                        MouseArea {
                            id: menuMouse
                            anchors.fill: parent
                            hoverEnabled: true                 // Подсветка при наведении
                            cursorShape: Qt.PointingHandCursor // Курсор-рука
                            onClicked: {
                                if (root.activeItem) root.activeItem.secondaryActivate(); // Вторичная активация
                                root.closeAll(); // закрываем все меню
                            }
                        }
                    }

                    // [TrayAppMenuSeparator] Разделительная линия между пунктами меню
                    Rectangle {
                        Layout.fillWidth: true    // Линия на всю ширину
                        Layout.preferredHeight: 1 // Толщина линии
                        Layout.leftMargin: 8      // Отступ линии слева
                        Layout.rightMargin: 8     // Отступ линии справа
                        color: Theme.hoverBg          // Цвет линии
                    }

                    // [TrayAppMenuQuitEntry] ПУНКТ "Выключить"
                    Item {
                        Layout.fillWidth: true          // Пункт на всю ширину меню
                        Layout.preferredHeight: 32      // Высота пункта

                        Rectangle {
                            anchors.fill: parent        // Подложка пункта
                            color: quitMouse.containsMouse ? Theme.hoverBg : "transparent" // Подсветка при наведении
                            radius: 4                   // Скругление подсветки
                        }

                        Text {
                            anchors.fill: parent            // Текст на весь пункт
                            text: "Выключить"               // Название пункта
                            color: Theme.textPrimary                // Цвет текста
                            font.pixelSize: 12              // Размер шрифта
                            verticalAlignment: Text.AlignVCenter // Текст по центру вертикали
                            leftPadding: 12                 // Отступ текста слева
                        }

                        // [TrayQuitEntryClickArea] Зона клика пункта "Выключить"
                        MouseArea {
                            id: quitMouse
                            anchors.fill: parent
                            hoverEnabled: true                 // Подсветка при наведении
                            cursorShape: Qt.PointingHandCursor // Курсор-рука
                            onClicked: {
                                if (root.activeItem) {
                                    var quitEntry = root.findQuitEntry();
                                    if (quitEntry) {
                                        quitEntry.triggered(); // Вызываем штатный пункт средствами приложения
                                    } else {
                                        var targetName = "";
                                        if (root.activeItem.tooltipTitle && root.activeItem.tooltipTitle.length > 0) {
                                            targetName = root.activeItem.tooltipTitle.toLowerCase();
                                        } else if (root.activeItem.id) {
                                            targetName = root.activeItem.id.split('_')[0].toLowerCase();
                                        }

                                        if (targetName) {
                                            processKiller.command = ["killall", targetName]; // Завершаем по имени процесса
                                            processKiller.running = true;                    // Запускаем процесс киллера
                                        }
                                    }
                                }
                                root.closeAll(); // закрываем все меню
                            }
                        }
                    }
                }
            }
        }
    }
}

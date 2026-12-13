// Component: Volume - Отображает уровень громкости Pipewire и открывает вертикальный слайдер регулировки громкости
import Quickshell
import Quickshell.Services.Pipewire
import QtQuick
import "theme"
import QtQuick.Layouts
import QtQuick.Controls

// [VolumeWidget] Виджет громкости в правой группе панели: иконка + процент, по клику открывает [VolumePopup]
Item {
    id: root

    implicitWidth: layout.implicitWidth   // Ширина виджета: по содержимому строки
    implicitHeight: layout.implicitHeight // Высота виджета: по содержимому строки

    readonly property var sink: Pipewire.defaultAudioSink                  // Текущий аудиовыход (sink) по умолчанию
    readonly property bool ready: sink && sink.ready                       // Аудиовыход доступен и готов
    readonly property bool muted: ready && sink.audio.muted                // Звук выключен (mute)
    readonly property int vol: ready ? Math.round(sink.audio.volume * 100) : 0 // Громкость в процентах 0..100

    // [VolumeIconData] Выбор глифа иконки по состоянию звука
    readonly property string icon: {
        if(!ready) return String.fromCodePoint(0xF0581) // Нет аудиовыхода — перечеркнутый динамик
        if(muted) return "󰸈"                            // Mute — динамик с крестом
        if(vol === 0) return String.fromCodePoint(0xF0581) // Громкость 0 — перечеркнутый динамик
        if(vol < 34) return String.fromCodePoint(0xF057F)  // До 34% — динамик без волн
        if(vol < 67) return String.fromCodePoint(0xF0580)  // До 67% — динамик с одной волной

        return String.fromCodePoint(0xF057E)            // Выше 67% — динамик с двумя волнами
    }

    // [VolumeRow] Строка виджета: иконка + текст процента
    RowLayout {
        id: layout
        anchors.fill: parent // Строка занимает весь виджет
        spacing: 7           // Промежуток между иконкой и текстом

        // [VolumeIcon] Иконка динамика в панели
        Text {
            text: root.icon // Глиф из [VolumeIconData]
            color: Theme.accent // Цвет иконки

            font {
                family: "JetBrainsMono Nerd Font Mono" // Шрифт с глифами
                pixelSize: 17                          // Размер иконки
            }

            Layout.preferredWidth: 24              // Постоянная ширина блока иконки
            horizontalAlignment: Text.AlignHCenter // Глиф по центру блока
        }

        // [VolumePercent] Текст с процентом громкости (или "Muted")
        Text {
            text: {
                if(!root.ready) return "-"     // Аудио не готово — прочерк
                if(root.muted) return "Muted"  // Звук выключен

                return root.vol + "%"          // Обычное состояние: "74%"
            }

            color: root.muted ? Theme.accentAlt : Theme.textPrimary // Приглушенный цвет при mute

            font {
                family: "JetBrainsMono Nerd Font Propo" // Шрифт текста
                weight: 500                             // Средняя насыщенность
                pixelSize: 17                           // Размер текста
            }

            Layout.preferredWidth: 52             // Постоянная ширина блока текста
            horizontalAlignment: Text.AlignLeft   // Текст прижат влево
        }
    }

    // [VolumeClickArea] Зона клика по виджету: открывает/закрывает [VolumePopup]
    MouseArea {
        anchors.fill: parent               // Зона = весь виджет
        cursorShape: Qt.PointingHandCursor // Курсор-рука при наведении
        onClicked: {
            if (volumePopup.visible) {          // Микшер открыт — закрываем
                volumePopup.opening = false     // Прячем панель за верхнюю границу
                closeTimer.restart()            // Окно скрывается после завершения анимации
            } else {                            // Микшер закрыт — открываем
                volumePopup.visible = true
            }
        }
    }

    // [VolumeCloseTimer] Таймер задержки закрытия: дает анимации спрятать панель до уничтожения окна
    Timer {
        id: closeTimer
        interval: 150                        // Задержка = длительность анимации
        onTriggered: volumePopup.visible = false // Скрываем окно микшера
    }

    // [VolumePopup] Всплывающее окно микшера: привязано к [VolumeWidget], выпадает сверху вниз
    PopupWindow {
        id: volumePopup
        implicitWidth: 48        // Ширина окна микшера
        implicitHeight: 170      // Высота окна микшера
        visible: false           // Изначально скрыто
        color: "transparent"     // Фон окна прозрачный

        property bool opening: false // Анимация выпадения: true после показа

        onVisibleChanged: {                       // При каждом показе перезапускаем анимацию
            if (visible) {
                opening = false                   // Панель мгновенно прячется за верхней границей
                Qt.callLater(() => opening = true) // И на следующем кадре выкатывается вниз
            }
        }

        anchor {
            item: root                    // Якорь — виджет громкости в панели
            edges: Edges.Bottom           // Прижимаемся к нижней грани виджета
            gravity: Edges.Bottom         // Окно растет вниз от виджета
            rect.x: 25                    // Смещение точки привязки по горизонтали
            rect.y: root.height + 10      // Точка привязки: 10px ниже виджета
        }

        Item {
            anchors.fill: parent // Контейнер на всё окно
            clip: true           // Обрезает содержимое: панель выезжает из-под верхней грани

            // [VolumePopupBackground] Фон микшера (сам выезжающий прямоугольник)
            Rectangle {
                id: popupRect
                width: parent.width     // Ширина контейнера
                height: parent.height   // Высота контейнера
                color: Theme.popupBg      // Полупрозрачный стеклянный фон
                border.color: Theme.borderColor // Обводка как у главной панели
                border.width: 2         // Толщина обводки — 2px
                radius: 8               // Скругление углов

                // Панель выкатывается сверху вниз: из-за clip виден только её выезжающий край
                y: volumePopup.opening ? 0 : -height // При открытии 0, до анимации спрятана выше окна
                opacity: volumePopup.opening ? 1 : 0 // Появление с прозрачности

                Behavior on y {                              // Плавный выезд по вертикали
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {                        // Плавное проявление
                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                }

                // [VolumeContent] Содержимое микшера: слайдер + значок
                ColumnLayout {
                    anchors.fill: parent // Заполняет фон микшера
                    anchors.margins: 10  // Отступы от краев фона
                    spacing: 8           // Промежуток между слайдером и значком

                    // [VolumeSlider] Вертикальный слайдер громкости
                    Slider {
                        id: volumeSlider
                        Layout.alignment: Qt.AlignHCenter // Слайдер по центру
                        Layout.fillHeight: true           // Растягивается по высоте микшера
                        orientation: Qt.Vertical          // Вертикальная ориентация
                        from: 0                           // Минимум: 0
                        to: 1.5                           // Максимум: 1.5 (шкала Pipewire)
                        value: root.sink ? root.sink.audio.volume : 0 // Текущая громкость из [VolumeWidget]
                        
                        // onMoved — применение громкости при перетаскивании ползунка
                        onMoved: {
                            if (root.sink) {
                                root.sink.audio.volume = value // Устанавливаем новое значение громкости в Pipewire
                            }
                        }
                    }

                    // [VolumePopupIcon] Значок громкости внизу микшера (дублирует иконку в панели)
                    Text {
                        Layout.alignment: Qt.AlignHCenter // По центру
                        text: root.icon                   // Тот же глиф, что в панели
                        color: Theme.accent                  // Цвет значка
                        font.family: "JetBrainsMono Nerd Font Propo" // Шрифт с глифами
                        font.pixelSize: 16                // Размер значка
                    }
                }
            }
        }
    }

    // [PipewireTracker] Трекер Pipewire: подписывает [VolumeWidget] на события аудиовыхода
    PwObjectTracker {
        objects: [root.sink] // Следим за текущим аудиовыходом
    }
}

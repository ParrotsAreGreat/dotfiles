// Wallpaper selector: skewed parallelogram cards that slide sideways.
// Only the current theme's wallpapers are shown. Nothing changes on screen
// until you press Enter or click the middle card.
import QtQuick

FocusScope {
    id: carousel
    property var wallpapers: []
    property color accent: "#ffffff"
    property color textColor: "#ffffff"
    signal picked(string name)
    signal cancelled()

    // How far the cards lean. 0.25 = a quarter of the height sideways.
    readonly property real skew: 0.25
    readonly property int cardH: Math.round(height * 0.42)
    readonly property int cardW: Math.round(cardH * 16 / 9 * 0.62)

    Keys.onEscapePressed: cancelled()
    Keys.onReturnPressed: pickCurrent()
    Keys.onEnterPressed: pickCurrent()
    Keys.onLeftPressed: { userMoved = true; list.decrementCurrentIndex() }
    Keys.onRightPressed: { userMoved = true; list.incrementCurrentIndex() }

    function activeIndex() {
        for (let i = 0; i < wallpapers.length; i++)
            if (wallpapers[i].active) return i
        return 0
    }
    // Open on the wallpaper in use. The view only settles once the window has a
    // size and the cards exist, and it can snap back to the first card while doing
    // that, so keep nudging it for a moment until you move it yourself.
    property bool userMoved: false
    property int syncTries: 0
    function syncToActive() {
        if (userMoved) return
        syncTries = 0
        syncTimer.restart()
    }
    Timer {
        id: syncTimer
        interval: 40
        repeat: true
        onTriggered: {
            carousel.syncTries++
            if (carousel.userMoved || carousel.syncTries > 15) { stop(); return }
            if (list.count === 0 || list.width <= 0) return
            const want = carousel.activeIndex()
            if (list.currentIndex !== want) {
                const d = list.highlightMoveDuration
                list.highlightMoveDuration = 0
                list.currentIndex = want
                list.positionViewAtIndex(want, ListView.Center)
                list.highlightMoveDuration = d
            }
        }
    }

    function pickCurrent() {
        const w = wallpapers[list.currentIndex]
        if (w) picked(w.name)
    }

    Text {
        visible: carousel.wallpapers.length === 0
        anchors.centerIn: parent
        text: "No wallpapers for this theme yet.\nPut some in ~/dotfiles/rice/themes/<theme>/wallpapers/"
        horizontalAlignment: Text.AlignHCenter
        color: carousel.textColor
        font.pixelSize: 20
    }

    ListView {
        id: list
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: carousel.cardH + 60
        orientation: ListView.Horizontal
        model: carousel.wallpapers
        // Start on the one in use. The list is refreshed every time the picker opens,
        // usually with the same number of wallpapers, so count alone doesn't change:
        // also re-sync when the model itself is replaced. The view resets to 0 right
        // after a model change, so wait a tick.
        onCountChanged: carousel.syncToActive()
        onModelChanged: carousel.syncToActive()
        onWidthChanged: carousel.syncToActive()
        Component.onCompleted: carousel.syncToActive()
        spacing: -carousel.cardH * carousel.skew * 0.4
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - carousel.cardW) / 2
        preferredHighlightEnd: (width + carousel.cardW) / 2
        highlightMoveDuration: 250
        cacheBuffer: carousel.cardW * 4

        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool selected: ListView.isCurrentItem
            width: carousel.cardW
            height: list.height
            z: selected ? 10 : 0

            // The card itself. The outer item is sheared and clips, which makes
            // the parallelogram; the picture inside is sheared back so it stays straight.
            Item {
                id: card
                anchors.centerIn: parent
                width: carousel.cardW
                height: carousel.cardH
                scale: cell.selected ? 1.0 : 0.82
                opacity: cell.selected ? 1.0 : 0.55
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
                clip: true
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -carousel.skew, 0, carousel.skew * card.height / 2,
                                         0, 1, 0, 0,
                                         0, 0, 1, 0,
                                         0, 0, 0, 1)
                }

                Image {
                    // Wide enough to cover the slanted edges once sheared back.
                    width: parent.width + parent.height * carousel.skew
                    height: parent.height
                    x: -parent.height * carousel.skew / 2
                    source: "file://" + cell.modelData.path
                    sourceSize.height: carousel.cardH   // don't decode full 4K images
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    transform: Matrix4x4 {
                        matrix: Qt.matrix4x4(1, carousel.skew, 0, -carousel.skew * card.height / 2,
                                             0, 1, 0, 0,
                                             0, 0, 1, 0,
                                             0, 0, 0, 1)
                    }
                }

                // Frame: accent on the middle card, faint on the rest.
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: cell.selected ? 3 : 1
                    border.color: cell.selected ? carousel.accent : Qt.alpha(carousel.textColor, 0.3)
                }
            }

            MouseArea {
                anchors.fill: card
                onClicked: {
                    if (cell.selected) carousel.pickCurrent()
                    else { carousel.userMoved = true; list.currentIndex = cell.index }
                }
            }
        }

        WheelHandler {
            onWheel: e => { carousel.userMoved = true; e.angleDelta.y < 0 ? list.incrementCurrentIndex() : list.decrementCurrentIndex() }
        }
    }

    // File name of the middle card, with a dot if it's the one in use.
    Text {
        anchors.top: list.bottom
        anchors.topMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property var w: carousel.wallpapers[list.currentIndex]
        text: w ? (w.active ? "● " : "") + w.name : ""
        color: carousel.textColor
        font.pixelSize: 18
    }
}

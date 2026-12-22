// Theme selector: a strip of big theme names that slides sideways.
// Each name is drawn in that theme's own title font and colours, so you can
// tell them apart. Behind the strip, the screen previews the wallpaper the
// middle theme would show (nothing is applied until Enter). Left/Right (or scroll) to move,
// Enter or click to switch, Esc to close.
import QtQuick

FocusScope {
    id: strip
    property var themes: []
    signal picked(string id)
    signal cancelled()

    function startIndex() {
        const i = themes.findIndex(t => t.current)
        return i < 0 ? 0 : i
    }

    Keys.onEscapePressed: cancelled()
    Keys.onReturnPressed: pickCurrent()
    Keys.onEnterPressed: pickCurrent()
    Keys.onLeftPressed: list.decrementCurrentIndex()
    Keys.onRightPressed: list.incrementCurrentIndex()

    function pickCurrent() {
        const t = themes[list.currentIndex]
        if (t && !t.error) picked(t.id)
    }

    // The band behind the names takes the colours of the theme in the middle.
    readonly property var centre: themes[list.currentIndex] ?? null
    readonly property var pal: centre && centre.palette ? centre.palette : ({})

    // Wallpaper preview, cross-faded between two images so it never flashes black.
    property bool useA: true
    onCentreChanged: {
        const src = centre && centre.wallpaper ? "file://" + centre.wallpaper : ""
        if ((useA ? previewA : previewB).source == src) return
        ;(useA ? previewB : previewA).source = src
        useA = !useA
    }
    Image {
        id: previewA
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: width
        asynchronous: true
        opacity: strip.useA && status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    Image {
        id: previewB
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: width
        asynchronous: true
        opacity: !strip.useA && status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    Rectangle {
        id: band
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 220
        color: Qt.alpha(strip.pal.bg ?? "#000000", 0.92)
        Behavior on color { ColorAnimation { duration: 200 } }

        Rectangle { width: parent.width; height: 2; anchors.top: parent.top; color: strip.pal.label ?? strip.pal.accent ?? "#ffffff" }
        Rectangle { width: parent.width; height: 2; anchors.bottom: parent.bottom; color: strip.pal.label ?? strip.pal.accent ?? "#ffffff" }

        // Swallow clicks so the dim layer behind doesn't close the popup.
        MouseArea { anchors.fill: parent }
    }

    ListView {
        id: list
        anchors.fill: band
        orientation: ListView.Horizontal
        model: strip.themes
        // Start on the one in use, once the items exist (the view resets it to 0 right after a model change, so wait a tick).
        onCountChanged: if (count > 0) Qt.callLater(() => { currentIndex = strip.startIndex(); positionViewAtIndex(currentIndex, ListView.Center) })
        spacing: 80
        clip: true
        // Keep the selected name in the middle of the screen.
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: width / 2 - 200
        preferredHighlightEnd: width / 2 + 200
        highlightMoveDuration: 250
        snapMode: ListView.SnapToItem

        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool selected: ListView.isCurrentItem
            readonly property var p: modelData.palette ?? ({})
            width: 400
            height: list.height
            opacity: modelData.error ? 0.3 : (selected ? 1.0 : 0.45)
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Column {
                anchors.centerIn: parent
                spacing: 6
                scale: cell.selected ? 1.0 : 0.7
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: (cell.modelData.name ?? cell.modelData.id).toUpperCase()
                    font.family: cell.modelData.fonts ? cell.modelData.fonts.title : "sans-serif"
                    font.pixelSize: 64
                    font.bold: true
                    color: cell.p.label ?? cell.p.accent ?? "#888888"
                    style: Text.Outline
                    styleColor: cell.selected ? (cell.p.highlight ?? "transparent") : "transparent"
                }
                // Small palette bar under the name.
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4
                    Repeater {
                        model: ["accent", "accent2", "highlight", "warn", "info", "ok"]
                        Rectangle {
                            required property string modelData
                            width: 28; height: 6
                            color: cell.p[modelData] ?? "transparent"
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: cell.modelData.error ? "broken: run rice check " + cell.modelData.id
                        : cell.modelData.current ? "active" : ""
                    font.family: cell.modelData.fonts ? cell.modelData.fonts.label : "monospace"
                    font.pixelSize: 16
                    color: cell.p.muted ?? "#888888"
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (cell.selected) strip.pickCurrent()
                    else list.currentIndex = cell.index
                }
            }
        }

        // Mouse wheel moves one theme at a time.
        WheelHandler {
            onWheel: e => e.angleDelta.y < 0 ? list.incrementCurrentIndex() : list.decrementCurrentIndex()
        }
    }
}

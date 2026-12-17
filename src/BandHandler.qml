import QtQuick

// Drag a box over empty space to select what it touches. Two of these sit on
// a view: one for a plain drag, one for a drag with Ctrl held, which adds to
// what is already selected.
DragHandler {
    id: band
    required property var view
    // The box that is drawn, in the view's content coordinates.
    required property Rectangle box
    // Which rows a box at x, y, width, height touches.
    required property var rowsIn
    property bool additive: false

    acceptedButtons: Qt.LeftButton
    target: null
    property point origin
    // A drag that begins on a row is not a box (rows may be dragged later).
    property bool startedOnRow: false

    onActiveChanged: {
        if (active) {
            origin = Qt.point(centroid.pressPosition.x + view.contentX, centroid.pressPosition.y + view.contentY)
            startedOnRow = view.indexAt(origin.x, origin.y) >= 0
            if (!startedOnRow)
                backend.model.beginRubberBand(additive)
        } else {
            box.visible = false
        }
    }
    onTranslationChanged: {
        if (!active || startedOnRow)
            return
        const x = Math.min(origin.x, origin.x + translation.x)
        const y = Math.min(origin.y, origin.y + translation.y)
        const w = Math.abs(translation.x)
        const h = Math.abs(translation.y)
        box.x = x
        box.y = y
        box.width = w
        box.height = h
        box.visible = true
        backend.model.setRubberBand(rowsIn(x, y, w, h))
    }
}

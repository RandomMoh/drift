import QtQuick

// Scrolling that glides: a wheel notch eases the view to where it should be
// instead of jumping there, and a touchpad's own fine movement passes straight
// through. Also used to bring a row into sight when the keyboard moves to it.
QtObject {
    id: root
    required property Flickable view
    property NumberAnimation anim: NumberAnimation {
        target: root.view
        property: "contentY"
        duration: 200
        easing.type: Easing.OutCubic
    }

    function limit(y) {
        const top = view.originY - view.topMargin
        const bottom = Math.max(top, view.originY + view.contentHeight + view.bottomMargin - view.height)
        return Math.max(top, Math.min(bottom, y))
    }
    function glideTo(y) {
        anim.stop()
        anim.from = view.contentY
        anim.to = limit(y)
        anim.start()
    }
    function wheel(event) {
        if (event.pixelDelta.y !== 0) {
            anim.stop()
            view.contentY = limit(view.contentY - event.pixelDelta.y)
            return
        }
        // Several notches in a row add up rather than restart.
        const from = anim.running ? anim.to : view.contentY
        glideTo(from - event.angleDelta.y * 0.95)
    }
    // Scrolls just far enough that [top, bottom] is in view.
    function reveal(top, bottom) {
        const at = anim.running ? anim.to : view.contentY
        if (top < at)
            glideTo(top)
        else if (bottom > at + view.height)
            glideTo(bottom - view.height)
    }
}

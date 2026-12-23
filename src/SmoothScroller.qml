import QtQuick
import QtQuick.Controls

// VSync-locked smooth scroller for trackpads and mice: tracks fine trackpad
// deltas with frame-rate-independent smoothing, coasts naturally with friction
// on finger lift, stacks mouse-wheel notches cleanly, and yields immediately
// when dragging the scrollbar.
QtObject {
    id: root
    required property Flickable view

    property real targetY: 0
    property real velocity: 0
    property real dampRate: 24
    property real lastEventMs: 0
    property real lastWrittenY: 0
    property bool hasWritten: false
    property bool coasting: false
    property bool touchActive: false

    property Timer liftTimer: Timer {
        interval: 44
        repeat: false
        onTriggered: {
            root.touchActive = false
            if (Math.abs(root.velocity) > 55) {
                root.coasting = true
                root.dampRate = 28
                frame.running = true
            } else {
                root.velocity = 0
            }
        }
    }

    property FrameAnimation frame: FrameAnimation {
        running: false
        onTriggered: {
            const sb = root.view.ScrollBar ? root.view.ScrollBar.vertical : null
            if (sb && sb.pressed) {
                root.stop()
                return
            }
            if (root.hasWritten && Math.abs(root.view.contentY - root.lastWrittenY) > 1.5) {
                // External scroll (e.g. clicking scrollbar track) takes precedence immediately.
                root.stop()
                return
            }
            const dt = Math.min(0.05, Math.max(0.001, frameTime))
            const top = root.minY()
            const bottom = root.maxY()

            if (root.coasting) {
                const nextTarget = root.limit(root.targetY + root.velocity * dt)
                const hitEdge = (nextTarget <= top + 0.5 && root.velocity < 0)
                                || (nextTarget >= bottom - 0.5 && root.velocity > 0)
                root.targetY = nextTarget
                root.velocity *= Math.exp(-dt * 5.6)
                if (hitEdge || Math.abs(root.velocity) < 16) {
                    root.velocity = 0
                    root.coasting = false
                }
            }

            const clampedTarget = root.limit(root.targetY)
            root.targetY = clampedTarget
            const alpha = 1 - Math.exp(-dt * root.dampRate)
            const nextY = root.view.contentY + (clampedTarget - root.view.contentY) * alpha
            if (!root.coasting && Math.abs(clampedTarget - nextY) < 0.35) {
                root.view.contentY = clampedTarget
                root.lastWrittenY = clampedTarget
                root.hasWritten = false
                running = false
            } else {
                root.view.contentY = nextY
                root.lastWrittenY = nextY
                root.hasWritten = true
            }
        }
    }

    function minY() {
        return view.originY - view.topMargin
    }
    function maxY() {
        return Math.max(minY(), view.originY + view.contentHeight + view.bottomMargin - view.height)
    }
    function limit(y) {
        return Math.max(minY(), Math.min(maxY(), y))
    }
    function stop() {
        frame.running = false
        coasting = false
        touchActive = false
        hasWritten = false
        velocity = 0
        liftTimer.stop()
        targetY = view.contentY
        lastWrittenY = view.contentY
    }

    function wheel(event) {
        const now = Date.now()
        const phase = event.phase
        const hasPixel = event.pixelDelta.y !== 0
        const fineAngle = !hasPixel && event.angleDelta.y !== 0 && Math.abs(event.angleDelta.y) < 120
        const isTrackpad = hasPixel || fineAngle || phase !== Qt.NoScrollPhase

        if (!frame.running)
            targetY = view.contentY

        if (phase === Qt.ScrollEnd) {
            touchActive = false
            liftTimer.stop()
            if (Math.abs(velocity) > 55) {
                coasting = true
                dampRate = 28
                frame.running = true
            } else {
                velocity = 0
            }
            return
        }

        const dy = hasPixel ? event.pixelDelta.y
                            : (fineAngle ? event.angleDelta.y * 0.65 : event.angleDelta.y * 0.9)
        if (dy === 0)
            return

        if (phase === Qt.ScrollMomentum) {
            // Compositor already drives momentum; smooth at monitor VSync without double coasting.
            coasting = false
            touchActive = false
            liftTimer.stop()
            velocity = 0
            dampRate = 30
            targetY = limit(targetY - dy)
            frame.running = true
            return
        }

        if (isTrackpad) {
            coasting = false
            dampRate = 28
            const dtMs = lastEventMs > 0 ? Math.min(80, Math.max(4, now - lastEventMs)) : 16
            const instV = (-dy) / (dtMs / 1000)
            velocity = touchActive ? (velocity * 0.45 + instV * 0.55) : instV
            velocity = Math.max(-4200, Math.min(4200, velocity))
            touchActive = true
            lastEventMs = now
            targetY = limit(targetY - dy)
            liftTimer.restart()
            frame.running = true
            return
        }

        // Stepped mouse wheel: crisp ease that stacks consecutive notches smoothly.
        coasting = false
        touchActive = false
        liftTimer.stop()
        velocity = 0
        dampRate = 16
        targetY = limit(targetY - dy)
        frame.running = true
    }

    // Goes this far from where it is heading, for a page at a time.
    function by(distance) {
        const at = frame.running ? targetY : view.contentY
        stop()
        dampRate = 18
        targetY = limit(at + distance)
        hasWritten = true
        frame.running = true
    }

    // Scrolls smoothly just far enough that [top, bottom] is in view.
    function reveal(top, bottom) {
        const at = frame.running ? targetY : view.contentY
        const padTop = view.originY - view.topMargin
        let next = at
        if (top + padTop < at)
            next = top + padTop
        else if (bottom > at + view.height)
            next = bottom - view.height
        else
            return
        coasting = false
        touchActive = false
        liftTimer.stop()
        velocity = 0
        dampRate = 18
        targetY = limit(next)
        lastWrittenY = view.contentY
        hasWritten = true
        frame.running = true
    }
}

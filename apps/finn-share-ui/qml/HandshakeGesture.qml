// SPDX-License-Identifier: GPL-3.0-or-later
// Qt 6. The owner supplies a pose, never a timer-based estimate of job progress.
import QtQuick

Item {
    id: root
    implicitWidth: 208
    implicitHeight: 160
    property string pose: "wave" // wave, discover, receive, shake, send, success
    property color ink: "#141414"
    property bool motionEnabled: true
    property bool loop: false
    property real pace: 1.0
    readonly property string shown: contact.running ? "shake" : pose
    readonly property bool running: clock.running
    readonly property int cycle: shown === "wave" ? 4800 : shown === "discover" ? 3200
                                 : (shown === "send" || shown === "receive") ? 3600 : 4000
    property real position: 1
    readonly property real elapsed: (visible && motionEnabled ? position : 1) * cycle
    property bool ready: false
    property string previous: ""

    function replay() {
        if (!ready) return
        clock.stop()
        if (visible && motionEnabled) {
            position = 0
            clock.start()
        } else {
            position = 1
        }
    }

    function sample(t, keys) {
        for (let i = 2; i < keys.length; i += 2) {
            if (t <= keys[i]) {
                let u = Math.max(0, (t - keys[i - 2]) / (keys[i] - keys[i - 2]))
                u = u * u * (3 - 2 * u)
                return keys[i - 1] + (keys[i + 1] - keys[i - 1]) * u
            }
        }
        return keys[keys.length - 1]
    }

    Component.onCompleted: {
        previous = pose
        ready = true
        replay()
    }
    onPoseChanged: {
        if (!ready) return
        contact.stop()
        if (visible && motionEnabled && previous === "receive" && pose === "send")
            contact.start()
        previous = pose
    }
    onShownChanged: if (ready) Qt.callLater(replay)
    onVisibleChanged: {
        if (!visible) contact.stop()
        replay()
    }
    onMotionEnabledChanged: {
        if (!motionEnabled) contact.stop()
        replay()
    }
    Timer {
        id: contact
        interval: Math.round(1320 * Math.max(0.25, root.pace))
    }
    NumberAnimation {
        id: clock
        target: root
        property: "position"
        from: 0
        to: 1
        duration: Math.round(root.cycle * Math.max(0.25, root.pace))
        loops: root.loop ? Animation.Infinite : 1
    }

    Item {
        id: stage
        width: 520
        height: 400
        anchors.centerIn: parent
        scale: Math.min(root.width / width, root.height / height)
        readonly property real t: root.elapsed
        readonly property string gesture: root.shown
        readonly property bool offering: gesture === "receive"

        Repeater {
            model: stage.gesture === "discover" ? 2 : 0
            delegate: Rectangle {
                required property int index
                x: 195 - width / 2
                y: 67 - height / 2
                width: index === 0 ? 76 : 120
                height: width
                radius: width / 2
                border.color: root.ink
                border.width: 3
                color: "transparent"
                scale: root.sample(stage.t - 110 * index, [0, 1, 480, .72, 1200, 1.85, 1500, 1])
                opacity: root.sample(stage.t, [0, .3, 480, .6, 1150, 0, 1500, 0, 1830, .3])
            }
        }

        Item {
            id: wave
            visible: stage.gesture === "wave"
            x: 118
            y: 10 + root.sample(stage.t, [0, 0, 250, 3, 545, -7, 1000, -5, 1680, 0, 3170, -3, 4800, 0])
            width: 279
            height: 369
            transform: Rotation {
                origin.x: 187; origin.y: 288
                angle: root.sample(stage.t, [0, 0, 192, -5, 528, 14, 854, -7, 1152, 9, 1468, -2, 1680, 1, 1872, 0, 3312, 1.4, 4800, 0])
            }
            Repeater {
                model: wave.visible ? 5 : 0
                delegate: Image {
                    id: digit
                    required property int index
                    readonly property real delay: [0, 0, 35, 65, 105][index]
                    readonly property real pivot: [0, 64, 109, 153, 195][index]
                    readonly property real bend: index === 0 ? 0 : root.sample(stage.t - delay, [0, 0, 288, -3, 624, 3, 912, -2.5, 1248, 2, 1536, -.8, 1680, 0])
                    anchors.fill: parent
                    source: Qt.resolvedUrl("gestures/wave-" + index + ".png")
                    mipmap: true
                    smooth: true
                    transform: Rotation { origin.x: digit.pivot; origin.y: 111; angle: digit.bend }
                }
            }
        }

        Image {
            id: hand
            visible: stage.gesture !== "wave"
            readonly property bool tap: stage.gesture === "discover"
            readonly property bool grip: stage.gesture === "shake"
            readonly property bool ok: stage.gesture === "success"
            readonly property string asset: ({discover: "discover", receive: "give", send: "give", shake: "shake", success: "success"})[stage.gesture] || ""
            source: asset ? Qt.resolvedUrl("gestures/" + asset + ".png") : ""
            width: tap ? 218 : grip ? 447 : ok ? 234 : 421
            height: tap ? 318 : grip ? 279 : ok ? 371 : 170
            x: tap ? 156 : grip ? 36 : ok ? 146 : stage.offering ? 57 : 42
            y: tap ? 64 + root.sample(stage.t, [0, 0, 256, 13, 480, -19, 768, 3, 1200, 0])
                : grip ? 84 + root.sample(stage.t, [0, 0, 240, 8, 480, -22, 760, 14, 1000, -9, 1200, 3, 1370, 0])
                : ok ? 12 : 188
            rotation: grip ? root.sample(stage.t, [0, 0, 240, -3, 480, 3, 760, -1.3, 1000, 1.2, 1320, 0])
                : ok ? root.sample(stage.t, [0, -8, 400, 5, 680, -2, 960, 0])
                : stage.offering ? root.sample(stage.t, [0, 0, 470, 4, 864, -3, 1188, 1, 1550, 0])
                : tap ? 0 : root.sample(stage.t, [0, 0, 396, 5, 864, -9, 1404, 2, 1872, 0])
            scale: ok ? root.sample(stage.t, [0, .95, 400, 1.04, 680, .99, 960, 1]) : 1
            mirror: stage.offering
            mipmap: true
            smooth: true
        }

        // Repaint only when the artwork changes. The scene graph moves the bitmap.
        Canvas {
            id: marks
            anchors.fill: parent
            visible: stage.gesture === "wave" || stage.gesture === "shake" || stage.gesture === "success"
            property color lineColor: root.ink
            property string pose: stage.gesture
            onPoseChanged: requestPaint()
            onLineColorChanged: requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            opacity: pose === "wave" ? 1 : root.sample(stage.t, [0, 0, 260, .05, 480, 1])
            rotation: pose === "wave" ? root.sample(stage.t, [0, 0, 240, -3, 580, 6, 920, -3, 1200, 5, 1640, 0]) : 0
            onPaint: {
                const c = getContext("2d")
                c.clearRect(0, 0, width, height)
                c.lineWidth = 5
                c.lineCap = "round"
                c.strokeStyle = lineColor
                c.beginPath()
                if (pose === "wave") {
                    c.moveTo(89, 144); c.quadraticCurveTo(81, 113, 103, 86)
                    c.moveTo(67, 129); c.quadraticCurveTo(65, 109, 74, 94)
                    c.moveTo(352, 38); c.quadraticCurveTo(390, 48, 401, 85)
                    c.moveTo(384, 20); c.quadraticCurveTo(406, 30, 416, 49)
                } else if (pose === "shake") {
                    c.moveTo(217, 86); c.lineTo(207, 63)
                    c.moveTo(260, 75); c.lineTo(260, 39)
                    c.moveTo(303, 86); c.lineTo(313, 63)
                } else {
                    c.moveTo(135, 124); c.lineTo(114, 97)
                    c.moveTo(115, 151); c.lineTo(77, 139)
                    c.moveTo(105, 186); c.lineTo(82, 192)
                }
                c.stroke()
            }
        }

        Canvas {
            id: documentArt
            property bool page: stage.offering
            property color lineColor: root.ink
            onPageChanged: requestPaint()
            onLineColorChanged: requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            visible: page || stage.gesture === "send"
            width: 120; height: 116
            x: page ? 176 + root.sample(stage.t, [0, 60, 780, 0])
                    : 244 + root.sample(stage.t, [0, 0, 430, -16, 1332, 150, 1368, -48, 2052, 0])
            y: page ? 60 + root.sample(stage.t, [0, -58, 830, 26, 1188, -3, 1550, 0])
                    : 72 + root.sample(stage.t, [0, 0, 430, 25, 1332, -100, 1368, 30, 2052, 0])
            opacity: page ? root.sample(stage.t, [0, 0, 365, 1])
                          : root.sample(stage.t, [0, 1, 825, 1, 1320, 0, 1400, 0, 2052, 1])
            rotation: page ? -8 : root.sample(stage.t, [0, -8, 432, 7, 1332, -18, 1368, 13, 2052, -8])
            onPaint: {
                const c = getContext("2d")
                c.clearRect(0, 0, width, height)
                c.strokeStyle = lineColor
                c.lineJoin = "round"; c.lineCap = "round"; c.lineWidth = 4
                c.beginPath()
                if (page) {
                    c.moveTo(24, 7); c.lineTo(73, 7); c.lineTo(99, 33); c.lineTo(99, 108); c.lineTo(24, 108); c.closePath()
                    c.moveTo(73, 7); c.lineTo(73, 33); c.lineTo(99, 33)
                    c.moveTo(42, 57); c.lineTo(80, 57); c.moveTo(42, 72); c.lineTo(65, 72)
                } else {
                    c.moveTo(5, 51); c.lineTo(112, 10); c.lineTo(84, 103); c.lineTo(53, 74)
                    c.lineTo(37, 89); c.lineTo(37, 64); c.closePath()
                    c.moveTo(37, 64); c.lineTo(112, 10); c.lineTo(47, 69); c.lineTo(53, 74)
                }
                c.stroke()
            }
        }
    }
}
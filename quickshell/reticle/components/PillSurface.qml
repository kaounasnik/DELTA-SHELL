import QtQuick
import "../core"

Rectangle {
    id: pill

    property real targetWidth: Theme.minimalSize
    property real targetHeight: Theme.minimalSize
    property real targetRadius: Theme.radiusFull
    property bool springMotion: true
    property color hairlineColor: Theme.borderHairline

    color: Theme.bgPill
    border.width: 1
    border.color: hairlineColor
    clip: true
    antialiasing: true

    implicitWidth: Math.max(1, targetWidth)
    implicitHeight: Math.max(1, targetHeight)
    width: implicitWidth
    height: implicitHeight
    radius: Math.min(targetRadius, Math.min(width, height) / 2)

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.animDuration
            easing.type: pill.springMotion ? Theme.easingSpring : Theme.easingSmooth
            easing.overshoot: Theme.easingOvershoot
        }
    }

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Theme.animDuration
            easing.type: pill.springMotion ? Theme.easingSpring : Theme.easingSmooth
            easing.overshoot: Theme.easingOvershoot
        }
    }

    Behavior on radius {
        NumberAnimation {
            duration: Theme.animDuration
            easing.type: Theme.easingSmooth
        }
    }
}

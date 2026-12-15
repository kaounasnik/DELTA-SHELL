import QtQuick
import QtQuick.Shapes

Item {
    id: iconRoot

    property int wmoCode: 0
    property bool isDay: true
    property real iconSize: 20

    readonly property string kind: {
        const c = Math.round(Number(wmoCode) || 0);
        if (c === 0) return isDay ? "clearDay" : "clearNight";
        if (c === 1 || c === 2) return isDay ? "partlyDay" : "partlyNight";
        if (c === 3) return "overcast";
        if (c === 45 || c === 48) return "fog";
        if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "rain";
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "snow";
        if (c === 95 || c === 96 || c === 99) return "storm";
        return isDay ? "clearDay" : "clearNight";
    }

    readonly property int rainDensity: {
        const c = Math.round(Number(wmoCode) || 0);
        if (c === 55 || c === 57 || c === 65 || c === 67 || c === 82) return 3;
        if (c === 53 || c === 63 || c === 66 || c === 81) return 2;
        return 1;
    }

    readonly property bool heavySnow: wmoCode === 75 || wmoCode === 86

    // Canonical iOS-sculpted cloud path on 32x32 artboard (x: 4..28, y: 9..25)
    readonly property string cloudSvg: "M 9.2 25.0 L 22.8 25.0 C 25.8 25.0 28.0 22.8 28.0 19.9 C 28.0 17.3 26.1 15.2 23.5 14.9 C 22.6 11.4 19.5 9.0 15.8 9.0 C 11.9 9.0 8.7 11.8 8.2 15.5 C 5.8 16.0 4.0 18.0 4.0 20.4 C 4.0 23.0 6.3 25.0 9.2 25.0 Z"
    readonly property string moonSvg: "M 18.4 5.2 C 12.1 5.4 7.2 10.5 7.2 16.6 C 7.2 22.8 12.2 27.6 18.4 27.6 C 21.7 27.6 24.6 26.2 26.7 23.9 C 25.4 24.4 24.0 24.6 22.5 24.5 C 16.8 24.2 12.5 19.4 12.8 13.7 C 13.0 10.2 15.2 7.1 18.4 5.2 Z"

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // Scaled 32x32 virtual artboard
    Item {
        anchors.centerIn: parent
        width: 32
        height: 32
        scale: iconRoot.iconSize / 32.0
        transformOrigin: Item.Center

        // =====================================================================
        // 1. CLEAR DAY (WMO 0, day) — Golden-orange sun disc + 8 crisp rays
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "clearDay"

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                // 8 radial rays
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 16.0; startY: 2.8
                    PathLine { x: 16.0; y: 6.2 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 16.0; startY: 25.8
                    PathLine { x: 16.0; y: 29.2 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 2.8; startY: 16.0
                    PathLine { x: 6.2; y: 16.0 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 25.8; startY: 16.0
                    PathLine { x: 29.2; y: 16.0 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 6.67; startY: 6.67
                    PathLine { x: 9.07; y: 9.07 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 22.93; startY: 22.93
                    PathLine { x: 25.33; y: 25.33 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 25.33; startY: 6.67
                    PathLine { x: 22.93; y: 9.07 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 2.3
                    capStyle: ShapePath.RoundCap
                    startX: 9.07; startY: 22.93
                    PathLine { x: 6.67; y: 25.33 }
                }

                // Golden-orange sun core disc
                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 9; y1: 9
                        x2: 23; y2: 23
                        GradientStop { position: 0.0; color: "#FFE55C" }
                        GradientStop { position: 0.55; color: "#FFD60A" }
                        GradientStop { position: 1.0; color: "#FF9F0A" }
                    }
                    PathSvg { path: "M 16 9.0 A 7.0 7.0 0 1 0 16 23.0 A 7.0 7.0 0 1 0 16 9.0 Z" }
                }
            }
        }

        // =====================================================================
        // 2. CLEAR NIGHT (WMO 0, night) — Silver-blue crescent moon + stars
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "clearNight"

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 9; y1: 5
                        x2: 25; y2: 27
                        GradientStop { position: 0.0; color: "#F2F4FF" }
                        GradientStop { position: 0.55; color: "#C8D0F5" }
                        GradientStop { position: 1.0; color: "#8E9CFF" }
                    }
                    PathSvg { path: iconRoot.moonSvg }
                }

                // Twinkling star dots
                ShapePath {
                    fillColor: "#E5ECFF"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 24.5 7.4 A 1.4 1.4 0 1 0 24.5 10.2 A 1.4 1.4 0 1 0 24.5 7.4 Z" }
                }
                ShapePath {
                    fillColor: "#A7B5FF"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 27.6 13.0 A 0.95 0.95 0 1 0 27.6 14.9 A 0.95 0.95 0 1 0 27.6 13.0 Z" }
                }
            }
        }

        // =====================================================================
        // 3. PARTLY CLOUDY DAY (WMO 1, 2, day) — Sun peeking behind glossy cloud
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "partlyDay"

            // Peeking golden sun (upper-right)
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 1.9
                    capStyle: ShapePath.RoundCap
                    startX: 21.0; startY: 2.6
                    PathLine { x: 21.0; y: 4.9 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 1.9
                    capStyle: ShapePath.RoundCap
                    startX: 27.6; startY: 5.4
                    PathLine { x: 26.0; y: 7.0 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 1.9
                    capStyle: ShapePath.RoundCap
                    startX: 30.2; startY: 11.8
                    PathLine { x: 28.0; y: 11.8 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#FFD60A"
                    strokeWidth: 1.9
                    capStyle: ShapePath.RoundCap
                    startX: 14.4; startY: 5.4
                    PathLine { x: 16.0; y: 7.0 }
                }

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 15; y1: 6
                        x2: 27; y2: 18
                        GradientStop { position: 0.0; color: "#FFE55C" }
                        GradientStop { position: 0.55; color: "#FFD60A" }
                        GradientStop { position: 1.0; color: "#FF9F0A" }
                    }
                    PathSvg { path: "M 21.0 6.5 A 5.3 5.3 0 1 0 21.0 17.1 A 5.3 5.3 0 1 0 21.0 6.5 Z" }
                }
            }

            // Frosted foreground cloud shifted slightly down-left
            Shape {
                x: -1.8
                y: 2.6
                width: 32
                height: 32
                scale: 0.90
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: "#FFFFFF" }
                        GradientStop { position: 0.65; color: "#EAEFF6" }
                        GradientStop { position: 1.0; color: "#CBD4E1" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }
        }

        // =====================================================================
        // 4. PARTLY CLOUDY NIGHT (WMO 1, 2, night) — Crescent moon behind cloud
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "partlyNight"

            // Peeking crescent moon (upper-right)
            Shape {
                x: 6.5
                y: -3.2
                width: 32
                height: 32
                scale: 0.62
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 9; y1: 5
                        x2: 25; y2: 27
                        GradientStop { position: 0.0; color: "#F2F4FF" }
                        GradientStop { position: 1.0; color: "#8E9CFF" }
                    }
                    PathSvg { path: iconRoot.moonSvg }
                }
            }

            // Tiny star dot
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    fillColor: "#DCE4FF"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 27.2 5.4 A 1.05 1.05 0 1 0 27.2 7.5 A 1.05 1.05 0 1 0 27.2 5.4 Z" }
                }
            }

            // Cool frosted foreground cloud
            Shape {
                x: -1.8
                y: 2.8
                width: 32
                height: 32
                scale: 0.90
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: "#F4F6FA" }
                        GradientStop { position: 1.0; color: "#BCC6D8" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }
        }

        // =====================================================================
        // 5. OVERCAST (WMO 3) — Sculpted light-white + cool-grey double cloud
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "overcast"

            // Back cool-grey cloud
            Shape {
                x: 3.4
                y: -4.0
                width: 32
                height: 32
                scale: 0.78
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: "#B2BAC7" }
                        GradientStop { position: 1.0; color: "#7B8391" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }

            // Front bright frosted cloud
            Shape {
                x: -1.4
                y: 2.2
                width: 32
                height: 32
                scale: 0.92
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: "#FFFFFF" }
                        GradientStop { position: 0.65; color: "#E4E9F0" }
                        GradientStop { position: 1.0; color: "#C3CBD8" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }
        }

        // =====================================================================
        // 6. FOG / MIST (WMO 45, 48) — Soft cloud over translucent mist bars
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "fog"

            Shape {
                x: 0
                y: -4.8
                width: 32
                height: 32
                scale: 0.88
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: "#ECEFF4" }
                        GradientStop { position: 1.0; color: "#B5BDC9" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.rgba(0.78, 0.78, 0.81, 0.88)
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 5.5; startY: 22.4
                    PathLine { x: 26.5; y: 22.4 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.rgba(0.68, 0.68, 0.70, 0.72)
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 7.5; startY: 25.8
                    PathLine { x: 24.5; y: 25.8 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.rgba(0.68, 0.68, 0.70, 0.50)
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 10.5; startY: 29.0
                    PathLine { x: 21.5; y: 29.0 }
                }
            }
        }

        // =====================================================================
        // 7. DRIZZLE / RAIN (WMO 51-67, 80-82) — Sculpted cloud + blue drops
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "rain"

            Shape {
                x: 0
                y: -5.2
                width: 32
                height: 32
                scale: 0.90
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: iconRoot.rainDensity === 3 ? "#D8E0EB" : "#F2F5FA" }
                        GradientStop { position: 1.0; color: iconRoot.rainDensity === 3 ? "#8D99AE" : "#ADB8C9" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }

            // Raindrop streaks (density 1 = 2 drops, 2 = 3 drops, 3 = 4 drops)
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                // Light (2 drops)
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 1 ? "#64D2FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 13.0; startY: 22.8
                    PathLine { x: 11.4; y: 27.0 }
                }
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 1 ? "#0A84FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 20.0; startY: 22.8
                    PathLine { x: 18.4; y: 27.0 }
                }

                // Moderate (3 drops)
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 2 ? "#64D2FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 10.6; startY: 22.6
                    PathLine { x: 8.8; y: 27.4 }
                }
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 2 ? "#0A84FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 16.4; startY: 23.6
                    PathLine { x: 14.6; y: 28.6 }
                }
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 2 ? "#64D2FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 22.2; startY: 22.6
                    PathLine { x: 20.4; y: 27.4 }
                }

                // Heavy (4 dense staggered drops)
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 3 ? "#64D2FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 9.2; startY: 22.4
                    PathLine { x: 7.4; y: 27.4 }
                }
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 3 ? "#0A84FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 14.2; startY: 23.8
                    PathLine { x: 12.2; y: 29.2 }
                }
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 3 ? "#64D2FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 19.2; startY: 22.4
                    PathLine { x: 17.4; y: 27.4 }
                }
                ShapePath {
                    strokeColor: iconRoot.rainDensity === 3 ? "#0A84FF" : "transparent"
                    fillColor: "transparent"
                    strokeWidth: 2.1
                    capStyle: ShapePath.RoundCap
                    startX: 24.2; startY: 23.6
                    PathLine { x: 22.2; y: 29.0 }
                }
            }
        }

        // =====================================================================
        // 8. SNOW / SLEET (WMO 71-77, 85-86) — Cool frosted cloud + snowflakes
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "snow"

            Shape {
                x: 0
                y: -5.2
                width: 32
                height: 32
                scale: 0.90
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: "#F4FAFF" }
                        GradientStop { position: 1.0; color: "#B8D2EB" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                // 3 crisp icy-white/cyan snowflake crystals
                ShapePath {
                    fillColor: "#E0F7FF"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 10.2 22.8 A 1.75 1.75 0 1 0 10.2 26.3 A 1.75 1.75 0 1 0 10.2 22.8 Z" }
                }
                ShapePath {
                    fillColor: "#64D2FF"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 16.0 25.4 A 1.85 1.85 0 1 0 16.0 29.1 A 1.85 1.85 0 1 0 16.0 25.4 Z" }
                }
                ShapePath {
                    fillColor: "#E0F7FF"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 21.8 22.8 A 1.75 1.75 0 1 0 21.8 26.3 A 1.75 1.75 0 1 0 21.8 22.8 Z" }
                }

                // Extra crystal for heavy snow
                ShapePath {
                    fillColor: iconRoot.heavySnow ? "#64D2FF" : "transparent"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 16.0 21.3 A 1.35 1.35 0 1 0 16.0 24.0 A 1.35 1.35 0 1 0 16.0 21.3 Z" }
                }
            }
        }

        // =====================================================================
        // 9. THUNDERSTORM (WMO 95, 96, 99) — Dark storm cloud + lightning + rain
        // =====================================================================
        Item {
            anchors.fill: parent
            visible: iconRoot.kind === "storm"

            Shape {
                x: 0
                y: -5.4
                width: 32
                height: 32
                scale: 0.90
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 9
                        x2: 16; y2: 25
                        GradientStop { position: 0.0; color: "#8B95A8" }
                        GradientStop { position: 1.0; color: "#4D5566" }
                    }
                    PathSvg { path: iconRoot.cloudSvg }
                }
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                // Flanking vivid blue rain streaks
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#64D2FF"
                    strokeWidth: 2.0
                    capStyle: ShapePath.RoundCap
                    startX: 9.8; startY: 22.6
                    PathLine { x: 8.2; y: 27.0 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#0A84FF"
                    strokeWidth: 2.0
                    capStyle: ShapePath.RoundCap
                    startX: 23.0; startY: 22.6
                    PathLine { x: 21.4; y: 27.0 }
                }

                // Bright golden lightning bolt
                ShapePath {
                    strokeColor: "transparent"
                    strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 16; y1: 17
                        x2: 15; y2: 30
                        GradientStop { position: 0.0; color: "#FFE866" }
                        GradientStop { position: 0.5; color: "#FFD60A" }
                        GradientStop { position: 1.0; color: "#FF9F0A" }
                    }
                    PathSvg { path: "M 16.9 17.0 L 12.2 24.0 L 15.8 24.0 L 14.3 30.2 L 20.1 22.2 L 16.4 22.2 Z" }
                }
            }
        }
    }
}

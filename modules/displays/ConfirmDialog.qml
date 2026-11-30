pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services

// Asks whether to keep a display change on every screen, as the page that made it may be off screen or on a display that just went away
Scope {
    LazyLoader {
        activeAsync: Displays.confirming

        Variants {
            model: Quickshell.screens

            StyledWindow {
                id: win

                required property ShellScreen modelData

                screen: modelData
                name: "display-confirm"
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

                anchors.top: true
                anchors.bottom: true
                anchors.left: true
                anchors.right: true

                // Dim everything behind the dialog
                StyledRect {
                    anchors.fill: parent
                    color: Qt.alpha(Colours.palette.m3scrim, 0.5)

                    MouseArea {
                        anchors.fill: parent
                    }
                }

                StyledRect {
                    id: card

                    anchors.centerIn: parent
                    implicitWidth: Math.min(440, parent.width * 0.9)
                    implicitHeight: content.implicitHeight + Tokens.padding.large * 3
                    radius: Tokens.rounding.large
                    color: Colours.palette.m3surfaceContainerHigh
                    focus: true

                    Keys.onEscapePressed: Displays.revert()
                    Keys.onReturnPressed: Displays.keep()
                    Keys.onEnterPressed: Displays.keep()

                    ColumnLayout {
                        id: content

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large * 1.5
                        spacing: Tokens.spacing.large

                        MaterialIcon {
                            Layout.alignment: Qt.AlignHCenter
                            text: "desktop_windows"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.large
                        }

                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: Tr.tr("Keep these display settings?")
                            font: Tokens.font.title.medium
                        }

                        StyledText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: Tr.tr("Reverting in %1 s if you don't confirm").arg(Displays.countdown)
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.body.medium
                            wrapMode: Text.WordWrap
                        }

                        StyledProgressBar {
                            Layout.fillWidth: true
                            from: 0
                            to: Displays.confirmSeconds
                            value: Displays.countdown
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: Tokens.spacing.medium

                            TextButton {
                                type: TextButton.Text
                                text: Tr.trCtx("Revert", "button")
                                onClicked: Displays.revert()
                            }

                            TextButton {
                                type: TextButton.Filled
                                text: Tr.trCtx("Keep", "button")
                                onClicked: Displays.keep()
                            }
                        }
                    }
                }
            }
        }
    }
}

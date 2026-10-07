import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Display")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Confirmation, shown until the change is kept or reverted
        ConnectedRect {
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.medium
            visible: Displays.confirming
            first: true
            last: true
            implicitHeight: confirmRow.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: confirmRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.large
                spacing: Tokens.spacing.medium

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Keep these display settings? Reverting in %1 s").arg(Displays.countdown)
                    font: Tokens.font.body.small
                    wrapMode: Text.WordWrap
                }

                TextButton {
                    type: TextButton.Text
                    text: Tr.trCtx("Revert", "button")
                    onClicked: Displays.revert()
                }

                TextButton {
                    type: TextButton.Tonal
                    text: Tr.trCtx("Keep", "button")
                    onClicked: Displays.keep()
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.medium
            visible: text
            text: Displays.persistNote
            color: Colours.palette.m3error
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: Displays.displays

            ColumnLayout {
                id: display

                required property var modelData
                required property int index
                readonly property var anchorOptions: Displays.anchorsFor(modelData)
                readonly property bool extended: modelData.enabled && !modelData.mirrorOf

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                SectionHeader {
                    first: display.index === 0
                    text: Displays.labelFor(display.modelData)
                }

                ToggleRow {
                    first: true
                    last: !display.modelData.enabled
                    text: Tr.tr("Enabled")
                    subtext: `${display.modelData.name}, ${Displays.modeText(display.modelData)}`
                    checked: display.modelData.enabled
                    disabled: !Displays.canDisable(display.modelData)
                    onToggled: Displays.setEnabled(display.modelData.name, checked)
                }

                SelectRow {
                    visible: display.modelData.enabled
                    last: !display.extended || display.anchorOptions.length === 0
                    label: Tr.tr("Arrangement")
                    subtext: Displays.isMirrorTarget(display.modelData.name) ? Tr.tr("Another display mirrors this one") : Tr.tr("Extend the desktop or show the same picture as another display")
                    enabled: !Displays.isMirrorTarget(display.modelData.name)
                    menuItems: [...arrangementItems.instances]
                    active: arrangementItems.instances.find(i => i.value === display.modelData.mirrorOf)
                    onSelected: item => Displays.setMirror(display.modelData.name, item.value)

                    Variants {
                        id: arrangementItems

                        model: [
                            {
                                text: Tr.tr("Extend"),
                                value: ""
                            },
                            ...Displays.mirrorTargetsFor(display.modelData).map(t => ({
                                        text: Tr.tr("Mirror %1").arg(Displays.labelFor(t)),
                                        value: t.name
                                    }))]

                        MenuItem {
                            required property var modelData

                            text: modelData.text
                            value: modelData.value
                        }
                    }
                }

                SelectRow {
                    visible: display.extended && display.anchorOptions.length > 0
                    last: true
                    label: Tr.tr("Position")
                    subtext: Tr.tr("Where this display sits on the desktop")
                    menuItems: [...positionItems.instances]
                    active: positionItems.instances.find(i => i.value === `${display.modelData.anchor}|${display.modelData.side}`)
                    onSelected: item => {
                        const [anchor, side] = item.value.split("|");
                        Displays.setPlacement(display.modelData.name, anchor, side);
                    }

                    Variants {
                        id: positionItems

                        model: display.anchorOptions.reduce((items, a) => {
                            const name = Displays.labelFor(a);
                            return items.concat([
                                {
                                    text: Tr.tr("Right of %1").arg(name),
                                    value: `${a.name}|right`
                                },
                                {
                                    text: Tr.tr("Left of %1").arg(name),
                                    value: `${a.name}|left`
                                },
                                {
                                    text: Tr.tr("Above %1").arg(name),
                                    value: `${a.name}|above`
                                },
                                {
                                    text: Tr.tr("Below %1").arg(name),
                                    value: `${a.name}|below`
                                }
                            ]);
                        }, [])

                        MenuItem {
                            required property var modelData

                            text: modelData.text
                            value: modelData.value
                        }
                    }
                }
            }
        }
    }
}

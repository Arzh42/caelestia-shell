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

        SelectRow {
            Layout.bottomMargin: Tokens.spacing.medium
            visible: Displays.extended.length > 1
            first: true
            last: true
            label: Tr.tr("Primary display")
            subtext: Tr.tr("Where the desktop starts, and where most games and X11 apps open")
            menuItems: [...primaryItems.instances]
            active: primaryItems.instances.find(i => i.value === Displays.primary)
            onSelected: item => Displays.setPrimary(item.value)

            Variants {
                id: primaryItems

                model: Displays.extended

                MenuItem {
                    required property var modelData

                    text: Displays.labelFor(modelData)
                    value: modelData.name
                }
            }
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

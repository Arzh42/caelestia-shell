import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property list<MenuItem> capsItems: [
        MenuItem {
            text: Tr.trCtx("Default", "caps lock key behaviour")
            value: ""
        },
        MenuItem {
            text: Tr.trCtx("Escape", "caps lock key behaviour")
            value: "caps:escape"
        },
        MenuItem {
            text: Tr.trCtx("Control", "caps lock key behaviour")
            value: "ctrl:nocaps"
        }
    ]

    readonly property list<MenuItem> groupItems: [
        MenuItem {
            text: Tr.trCtx("None", "layout switch shortcut")
            value: ""
        },
        MenuItem {
            text: Tr.tr("Alt + Shift")
            value: "grp:alt_shift_toggle"
        },
        MenuItem {
            text: Tr.tr("Ctrl + Shift")
            value: "grp:ctrl_shift_toggle"
        },
        MenuItem {
            text: Tr.tr("Super + Space")
            value: "grp:win_space_toggle"
        },
        MenuItem {
            text: Tr.tr("Alt + Space")
            value: "grp:alt_space_toggle"
        },
        MenuItem {
            text: Tr.tr("Caps Lock")
            value: "grp:caps_toggle"
        }
    ]

    title: Tr.tr("Keyboard")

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
            text: Keyboard.persistNote
            color: Colours.palette.m3error
            font: Tokens.font.body.small
            wrapMode: Text.WordWrap
        }

        // Layouts
        SectionHeader {
            first: true
            text: Tr.tr("Layouts")
        }

        ListEditor {
            function labelFor(item: var): string {
                return Keyboard.layoutLabel(item);
            }

            function toggledFor(item: var): bool {
                return true;
            }

            z: 1
            first: true
            showToggle: false
            values: Keyboard.layouts
            onItemMoved: (from, to) => Keyboard.moveLayout(from, to)
            onItemRemoved: index => Keyboard.removeLayout(index)
        }

        DialogSelectButton {
            rootParent: root.flickable
            icon: "add"
            label: Tr.tr("Add layout")
            header: Tr.tr("Add a layout")
            acceptLabel: Tr.trCtx("Add", "button")
            enabled: Keyboard.canAddLayout
            model: Keyboard.catalogueEntries

            onAccepted: {
                if (selectedItem)
                    Keyboard.addLayout(selectedItem);
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.topMargin: Tokens.spacing.extraSmall
            text: Tr.tr("The first layout is the default. Up to %1 layouts can be active at once.").arg(Keyboard.maxLayouts)
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        // Behaviour
        SectionHeader {
            text: Tr.tr("Behaviour")
        }

        SelectRow {
            first: true
            label: Tr.tr("Caps Lock key")
            subtext: Tr.tr("What the Caps Lock key does")
            menuItems: root.capsItems
            active: root.capsItems.find(i => i.value === Keyboard.capsValue)
            fallbackText: Keyboard.capsValue
            onSelected: item => Keyboard.setCaps(item.value)
        }

        SelectRow {
            label: Tr.tr("Switch layout")
            subtext: Tr.tr("Shortcut to cycle through layouts")
            menuItems: root.groupItems
            active: root.groupItems.find(i => i.value === Keyboard.groupValue)
            fallbackText: Keyboard.groupValue
            onSelected: item => Keyboard.setGroup(item.value)
        }

        ToggleRow {
            last: true
            text: Tr.tr("Num Lock on start")
            subtext: Tr.tr("Turn Num Lock on when Hyprland starts")
            checked: Keyboard.numLock
            onToggled: Keyboard.setNumLock(checked)
        }

        // Key repeat
        SectionHeader {
            text: Tr.tr("Key repeat")
        }

        StepperRow {
            first: true
            label: Tr.tr("Repeat rate")
            subtext: Tr.tr("Characters per second while a key is held")
            from: 1
            to: 100
            value: Keyboard.repeatRate
            onMoved: v => Keyboard.setRepeat(v, Keyboard.repeatDelay)
        }

        StepperRow {
            last: true
            label: Tr.tr("Repeat delay")
            subtext: Tr.tr("Milliseconds before a held key starts repeating")
            from: 100
            to: 2000
            stepSize: 50
            value: Keyboard.repeatDelay
            onMoved: v => Keyboard.setRepeat(Keyboard.repeatRate, v)
        }

        // Test
        SectionHeader {
            text: Tr.tr("Test")
        }

        TextFieldRow {
            first: true
            last: true
            label: Tr.tr("Test your keyboard")
            subtext: Tr.tr("Type here to try the layout and key repeat")
            placeholderText: Tr.tr("Type something")
        }
    }
}

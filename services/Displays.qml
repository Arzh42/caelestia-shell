pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Caelestia.I18n
import qs.services
import qs.utils

Singleton {
    id: root

    readonly property int confirmSeconds: 15
    readonly property string persistModule: "hypr-displays"

    // One entry per connected display, in Hyprland's order. The first enabled, non-mirrored display is the origin.
    // { name, description, make, model, enabled, mirrorOf, anchor, side, mode, width, height, refreshRate, scale, transform }
    property var displays: []
    // Layout before the current unconfirmed change, null when nothing is pending
    property var pending: null
    property int countdown

    // Whether the generated file is loaded by the user's Hyprland config
    property bool hooked

    readonly property bool confirming: pending !== null
    readonly property var extended: displays.filter(d => d.enabled && !d.mirrorOf)
    readonly property string persistNote: {
        if (!Hypr.usingLua)
            return Tr.tr("Saving across restarts is only supported with the Lua Hyprland config.");
        if (!hooked)
            return Tr.tr("Changes apply now but are lost when Hyprland restarts. Add pcall(require, \"%1\") to hypr-user.lua to keep them.").arg(persistModule);
        return "";
    }

    // Last known mode of each display, so re-enabling one restores what it ran at
    property var known: ({})

    function labelFor(d: var): string {
        return `${d.make} ${d.model}`.trim() || d.description || d.name;
    }

    function modeText(d: var): string {
        return Tr.tr("%1 × %2 at %3 Hz").arg(d.width).arg(d.height).arg(Math.round(d.refreshRate));
    }

    function displayByName(name: string): var {
        return displays.find(d => d.name === name) ?? null;
    }

    function isMirrorTarget(name: string): bool {
        return displays.some(d => d.mirrorOf === name);
    }

    function canDisable(d: var): bool {
        // Never leave the user with no visible display
        return !d.enabled || extended.length > 1 || (!!d.mirrorOf && extended.length > 0);
    }

    // Displays another display can be placed relative to: extended ones that come before it
    function anchorsFor(d: var): var {
        const index = extended.findIndex(e => e.name === d.name);
        return index > 0 ? extended.slice(0, index) : [];
    }

    // Displays another display can mirror: extended ones that aren't mirrored by someone else
    function mirrorTargetsFor(d: var): var {
        return extended.filter(e => e.name !== d.name);
    }

    function setEnabled(name: string, enabled: bool): void {
        const d = displayByName(name);
        if (!d || d.enabled === enabled || (!enabled && !canDisable(d)))
            return;

        change(list => list.map(e => {
                if (e.name === name)
                    return Object.assign({}, e, {
                        enabled,
                        mirrorOf: "",
                        anchor: extended[extended.length - 1]?.name ?? "",
                        side: "right"
                    });
                // Whatever mirrored a display that's switched off becomes extended
                return !enabled && e.mirrorOf === name ? Object.assign({}, e, {
                    mirrorOf: "",
                    anchor: "",
                    side: "right"
                }) : e;
            }));
    }

    function setMirror(name: string, target: string): void {
        change(list => list.map(e => e.name === name ? Object.assign({}, e, {
                    mirrorOf: target
                }) : e));
    }

    function setPlacement(name: string, anchor: string, side: string): void {
        change(list => list.map(e => e.name === name ? Object.assign({}, e, {
                    anchor,
                    side
                }) : e));
    }

    function keep(): void {
        pending = null;
        confirmTimer.stop();
        persist();
    }

    function revert(): void {
        if (!pending)
            return;
        const previous = pending;
        pending = null;
        confirmTimer.stop();
        displays = previous;
        apply(previous);
    }

    function refresh(): void {
        getMonitors.running = true;
    }

    function change(transform: var): void {
        const next = transform(displays);
        if (!pending)
            pending = displays;
        displays = next;
        countdown = confirmSeconds;
        confirmTimer.restart();
        apply(next);
    }

    // Logical size of a display, which is what positions are measured in
    function logicalSize(d: var): var {
        const rotated = d.transform % 2 === 1;
        return {
            w: Math.round((rotated ? d.height : d.width) / d.scale),
            h: Math.round((rotated ? d.width : d.height) / d.scale)
        };
    }

    // Absolute positions of the extended displays, anchored relative to each other and shifted so the layout starts at 0x0
    function positions(list: var): var {
        const placed = {};
        const ext = list.filter(d => d.enabled && !d.mirrorOf);

        let prev = null;
        for (const d of ext) {
            const size = logicalSize(d);
            // An anchor that's gone (disabled or mirrored) falls back to sitting right of the previous display
            const anchor = placed[d.anchor] ?? prev;
            const side = placed[d.anchor] ? d.side : "right";
            let x = 0;
            let y = 0;
            if (anchor) {
                switch (side) {
                case "left":
                    x = anchor.x - size.w;
                    y = anchor.y;
                    break;
                case "above":
                    x = anchor.x;
                    y = anchor.y - size.h;
                    break;
                case "below":
                    x = anchor.x;
                    y = anchor.y + anchor.h;
                    break;
                default:
                    x = anchor.x + anchor.w;
                    y = anchor.y;
                }
            }
            prev = placed[d.name] = {
                x,
                y,
                w: size.w,
                h: size.h
            };
        }

        const values = Object.values(placed);
        const minX = Math.min(0, ...values.map(p => p.x));
        const minY = Math.min(0, ...values.map(p => p.y));
        const result = {};
        for (const name of Object.keys(placed))
            result[name] = `${placed[name].x - minX}x${placed[name].y - minY}`;
        return result;
    }

    function selector(d: var): string {
        return `desc:${d.description}`;
    }

    // Monitor specs in the order they must be applied: extended first (so the origin exists), then mirrors, then disabled
    function specs(list: var): var {
        const pos = positions(list);
        const out = [];
        for (const d of list.filter(d => d.enabled && !d.mirrorOf)) {
            out.push({
                output: selector(d),
                mode: d.mode,
                position: pos[d.name],
                scale: d.scale,
                mirror: ""
            });
        }
        for (const d of list.filter(d => d.enabled && d.mirrorOf)) {
            const target = list.find(e => e.name === d.mirrorOf);
            out.push({
                output: selector(d),
                mode: "preferred",
                position: "auto",
                scale: d.scale,
                mirror: target ? selector(target) : ""
            });
        }
        for (const d of list.filter(d => !d.enabled)) {
            out.push({
                output: selector(d),
                disabled: true
            });
        }
        return out;
    }

    function luaSpec(s: var): string {
        if (s.disabled)
            return `hl.monitor({ output = ${JSON.stringify(s.output)}, disabled = true })`;
        return `hl.monitor({ output = ${JSON.stringify(s.output)}, disabled = false, mode = ${JSON.stringify(s.mode)}, position = ${JSON.stringify(s.position)}, scale = ${s.scale}, mirror = ${JSON.stringify(s.mirror)} })`;
    }

    function legacySpec(s: var): string {
        if (s.disabled)
            return `keyword monitor ${s.output},disable`;
        return `keyword monitor ${s.output},${s.mode},${s.position},${s.scale}${s.mirror ? `,mirror,${s.mirror}` : ""}`;
    }

    function apply(list: var): void {
        Hypr.extras.batchMessage(specs(list).map(s => Hypr.usingLua ? `eval ${luaSpec(s)}` : legacySpec(s)));
        // Monitors take a moment to settle
        refreshTimer.restart();
    }

    function persist(): void {
        if (!Hypr.usingLua)
            return;

        persistFile.setText(`-- Generated by Caelestia shell (Settings > Displays), changes will be overwritten
${specs(displays).map(luaSpec).join("\n")}
`);
    }

    function parseMonitors(text: string): void {
        let monitors;
        try {
            monitors = JSON.parse(text);
        } catch (e) {
            return;
        }

        monitors.sort((a, b) => a.id - b.id);
        const byId = {};
        for (const m of monitors)
            byId[m.id] = m;

        const list = monitors.map(m => {
            const enabled = !m.disabled;
            if (enabled) {
                known[m.name] = {
                    mode: `${m.width}x${m.height}@${m.refreshRate}`,
                    width: m.width,
                    height: m.height,
                    refreshRate: m.refreshRate,
                    scale: m.scale,
                    transform: m.transform
                };
            }

            // Fall back to the first available mode for displays that were never seen enabled
            const fallback = (m.availableModes?.[0] ?? "").match(/^(\d+)x(\d+)@([\d.]+)/);
            const mode = known[m.name] ?? {
                mode: "preferred",
                width: fallback ? Number(fallback[1]) : 0,
                height: fallback ? Number(fallback[2]) : 0,
                refreshRate: fallback ? Number(fallback[3]) : 0,
                scale: m.scale || 1,
                transform: m.transform
            };

            // mirrorOf is "none" or the id (older versions the name) of the mirrored display
            const target = m.mirrorOf && m.mirrorOf !== "none" ? (byId[m.mirrorOf]?.name ?? m.mirrorOf) : "";

            return {
                name: m.name,
                description: m.description,
                make: m.make,
                model: m.model,
                enabled,
                mirrorOf: enabled ? target : "",
                anchor: "",
                side: "right",
                mode: mode.mode,
                width: enabled ? m.width : mode.width,
                height: enabled ? m.height : mode.height,
                refreshRate: enabled ? m.refreshRate : mode.refreshRate,
                scale: enabled ? m.scale : mode.scale,
                transform: m.transform,
                x: m.x,
                y: m.y
            };
        });

        // Work out where each extended display sits relative to the origin so the page can show it
        const origin = list.find(d => d.enabled && !d.mirrorOf);
        if (origin) {
            const o = logicalSize(origin);
            for (const d of list) {
                if (d === origin || !d.enabled || d.mirrorOf)
                    continue;
                d.anchor = origin.name;
                if (d.x >= origin.x + o.w)
                    d.side = "right";
                else if (d.x + logicalSize(d).w <= origin.x)
                    d.side = "left";
                else if (d.y >= origin.y + o.h)
                    d.side = "below";
                else
                    d.side = "above";
            }
        }

        displays = list;
    }

    Component.onCompleted: refresh()

    Connections {
        function onConfigReloaded(): void {
            root.refresh();
        }

        target: Hypr
    }

    Connections {
        function onRawEvent(event: HyprlandEvent): void {
            if (event.name.startsWith("monitor"))
                refreshTimer.restart();
        }

        target: Hyprland
    }

    Timer {
        id: refreshTimer

        interval: 1500
        onTriggered: root.refresh()
    }

    Timer {
        id: confirmTimer

        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown--;
            if (root.countdown <= 0)
                root.revert();
        }
    }

    Process {
        id: getMonitors

        command: ["hyprctl", "-j", "monitors", "all"]
        stdout: StdioCollector {
            onStreamFinished: root.parseMonitors(text)
        }
    }

    FileView {
        id: persistFile

        printErrors: false
        path: `${Paths.config}/${root.persistModule}.lua`
    }

    FileView {
        printErrors: false
        path: `${Paths.config}/hypr-user.lua`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.hooked = text().includes(`"${root.persistModule}"`)
        onLoadFailed: root.hooked = false
    }
}

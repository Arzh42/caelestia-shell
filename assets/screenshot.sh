#!/usr/bin/env bash
# Omarchy-style screenshot: freeze the screen, drag a region or click a window/monitor,
# then annotate in satty (Enter = copy + save, Esc = quit).
#
# Usage: screenshot [smart|region|windows|fullscreen] [edit|clipboard]

# Use the user's satty config if they have one, otherwise the one shipped next to this script
SATTY_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/satty/config.toml"
[[ -f "$SATTY_CONFIG" ]] || SATTY_CONFIG="$(dirname "$(readlink -f "$0")")/satty.toml"

OUTPUT_DIR="${SCREENSHOT_DIR:-$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots}"
mkdir -p "$OUTPUT_DIR"

# Pressing the key again while selecting cancels
pkill slurp && exit 0

MODE="${1:-smart}"
PROCESSING="${2:-edit}"

# Visible monitors and the windows on their active (and special) workspaces, as slurp rectangles
get_rectangles() {
    local monitors
    monitors=$(hyprctl monitors -j)
    jq -r '.[] | "\(.x),\(.y) \((.width / .scale) | floor)x\((.height / .scale) | floor)"' <<<"$monitors"
    local workspaces
    workspaces=$(jq -c '[.[] | .activeWorkspace.id, .specialWorkspace.id] | map(select(. != 0))' <<<"$monitors")
    hyprctl clients -j | jq -r --argjson ws "$workspaces" \
        '.[] | select(.mapped and (.workspace.id as $w | $ws | index($w))) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"'
}

# Freeze the screen while selecting
select_frozen() {
    hyprpicker -r -z >/dev/null 2>&1 &
    local pid=$!
    sleep .1
    slurp "$@" 2>/dev/null
    kill $pid 2>/dev/null
}

case "$MODE" in
    region)
        SELECTION=$(select_frozen)
        ;;
    windows)
        SELECTION=$(get_rectangles | select_frozen -r)
        ;;
    fullscreen)
        SELECTION=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | "\(.x),\(.y) \((.width / .scale) | floor)x\((.height / .scale) | floor)"')
        ;;
    smart | *)
        RECTS=$(get_rectangles)
        SELECTION=$(select_frozen <<<"$RECTS")

        # A tiny selection is a click, not a drag: snap to the window (or monitor) under it
        if [[ "$SELECTION" =~ ^(-?[0-9]+),(-?[0-9]+)\ ([0-9]+)x([0-9]+)$ ]] &&
            ((BASH_REMATCH[3] * BASH_REMATCH[4] < 20)); then
            cx=${BASH_REMATCH[1]} cy=${BASH_REMATCH[2]}
            # Windows come after monitors in RECTS; prefer the last (most specific) match
            while IFS= read -r rect; do
                if [[ "$rect" =~ ^(-?[0-9]+),(-?[0-9]+)\ ([0-9]+)x([0-9]+)$ ]]; then
                    rx=${BASH_REMATCH[1]} ry=${BASH_REMATCH[2]} rw=${BASH_REMATCH[3]} rh=${BASH_REMATCH[4]}
                    if ((cx >= rx && cx < rx + rw && cy >= ry && cy < ry + rh)); then
                        SELECTION="$rect"
                    fi
                fi
            done <<<"$RECTS"
        fi
        ;;
esac

[[ -z "$SELECTION" ]] && exit 0

FILE="$OUTPUT_DIR/screenshot-$(date +'%Y-%m-%d_%H-%M-%S').png"

if [[ "$PROCESSING" == "clipboard" ]]; then
    grim -g "$SELECTION" "$FILE" && wl-copy <"$FILE"
    notify-send -a screenshot -i "$FILE" "Screenshot copied" "Saved to ${FILE/#$HOME/\~}"
elif command -v satty >/dev/null; then
    grim -g "$SELECTION" - |
        satty --config "$SATTY_CONFIG" \
            --filename - \
            --output-filename "$FILE" \
            --early-exit \
            --actions-on-enter save-to-clipboard \
            --save-after-copy \
            --copy-command wl-copy
else
    grim -g "$SELECTION" - | swappy -f - -o "$FILE"
fi

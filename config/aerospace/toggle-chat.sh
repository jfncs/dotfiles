#!/bin/sh
set -efu
aero=/opt/homebrew/bin/aerospace
app=com.openai.codex
space=$("$aero" list-workspaces --focused --format '%{workspace}')

visibility() {
    /usr/bin/osascript -l JavaScript -e "ObjC.import('AppKit');
        $.NSRunningApplication.runningApplicationsWithBundleIdentifier('$app').firstObject.$1" >/dev/null
}

chat_window() {
    "$aero" list-windows --monitor all --app-bundle-id "$app" \
        --format '%{window-id} %{workspace} %{window-parent-container-layout}' | head -n 1
}

# Focus the adjacent tile before hiding so macOS stays on this workspace.
if [ "$("$aero" list-windows --focused --format '%{app-bundle-id}')" = "$app" ]; then
    "$aero" focus --ignore-floating left 2>/dev/null || :
    visibility hide
    exit
fi

case $(chat_window) in
*hidden_app) visibility unhide ;;
'' | *minimized*) /usr/bin/open -b "$app" ;;
esac

# Wait for the window to rejoin the layout, then tile it at the right edge.
for attempt in $(seq 1 100); do
    set -- $(chat_window)
    case ${3:-} in floating | *_tiles | *_accordion) break ;; esac
    sleep 0.05
done
case ${3:-} in '' | macos_*) exit 1 ;; esac
[ "$2" = "$space" ] || "$aero" move-node-to-workspace --window-id "$1" "$space"
[ "$3" != floating ] || "$aero" layout --window-id "$1" tiling
for step in $(seq 1 16); do
    "$aero" move --window-id "$1" --boundaries workspace --boundaries-action fail right 2>/dev/null || break
done
case $(chat_window) in
*v_tiles | *v_accordion) "$aero" move --window-id "$1" --boundaries workspace --boundaries-action create-implicit-container right ;;
esac
"$aero" focus --window-id "$1"

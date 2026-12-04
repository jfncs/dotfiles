#!/bin/bash

# Next-event indicator + today's events popup.

BIN="$CONFIG_DIR/plugins/calendar_events"
POPUP_ID="$NAME.event"

# Tokyo Night palette
LABEL_COLOR=0xffc0caf5 # foreground
ICON_COLOR=0xffe0af68  # yellow
SUBTLE=0xff565f89      # muted, no events
GREEN=0xff9ece6a       # imminent (< 15 min)

NOW=$(date +%H%M)
NOW_MIN=$((10#${NOW:0:2} * 60 + 10#${NOW:2:2}))
NEXT_START_MIN=""
UPCOMING=0
TODAY_EVENTS=()

# Events stored as "TIME|TITLE|EVENT_ID" records
while IFS='|' read -r when title event_id; do
    # when = "YYYY-MM-DD HH:MM-HH:MM"
    when="${when% }" # drop trailing space before split
    DATE="${when%% *}"
    TIMES="${when##* }"
    START="${TIMES%%-*}"
    END="${TIMES##*-}"
    END_NUM="${END/:/}"
    TITLE="$(echo "$title" | xargs)"
    EVENT_ID="$(echo "$event_id" | xargs)"

    [ "$DATE" != "$(date +%F)" ] && continue

    # All-day events (00:00-23:59): no start time shown
    if [ "$TIMES" = "00:00-23:59" ]; then
        TODAY_EVENTS+=("|$TITLE|$EVENT_ID")
        continue
    fi

    TODAY_EVENTS+=("$START|$TITLE|$EVENT_ID")

    # Count events not yet ended; remember soonest start (minutes of day)
    if [ "$END_NUM" -ge "$NOW" ]; then
        UPCOMING=$((UPCOMING + 1))
        if [ -z "$NEXT_START" ]; then
            NEXT_START="$START"
            NEXT_START_MIN=$((10#${START:0:2} * 60 + 10#${START:3:2}))
        fi
    fi
done < <("$BIN" 1 2>/dev/null | grep ' | ')

# Bar label: event count + next start time, no titles
# Color by urgency: gray none, default >1h, yellow <=1h, green <=15min/in progress
if [ -n "$NEXT_START" ]; then
    # "10:00" -> "10am" (minutes dropped when :00)
    SHORT="${NEXT_START%:00}"
    AMPM=$(date -j -f "%H:%M" "$NEXT_START" "+%p" | tr "A-Z" "a-z")
    sketchybar --set "$NAME" label="($UPCOMING) $SHORT${AMPM}"

    MINS_LEFT=$((NEXT_START_MIN - NOW_MIN))
    # Already started -> treat as imminent
    [ "$MINS_LEFT" -lt 0 ] && MINS_LEFT=0

    if [ "$MINS_LEFT" -le 15 ]; then
        COLOR=$GREEN
    elif [ "$MINS_LEFT" -le 60 ]; then
        COLOR=$ICON_COLOR
    else
        COLOR=$LABEL_COLOR
    fi
    sketchybar --set "$NAME" label.color=$COLOR icon.color=$COLOR
else
    sketchybar --set "$NAME" label="0" label.color=$SUBTLE icon.color=$SUBTLE
fi

# Rebuild popup rows
sketchybar --remove "/^$POPUP_ID\.[0-9]+$/" 2>/dev/null

if [ "${#TODAY_EVENTS[@]}" -gt 0 ]; then
    index=0
    for record in "${TODAY_EVENTS[@]}"; do
        IFS='|' read -r start title event_id <<<"$record"

        LABEL="$title"
        [ -n "$start" ] && LABEL="$start $title"

        index=$((index + 1))
        sketchybar --add item "$POPUP_ID.$index" popup."$NAME" \
            --set "$POPUP_ID.$index" \
            icon.drawing=off \
            label="$LABEL" \
            label.color=$LABEL_COLOR \
            label.padding_left=16 \
            label.padding_right=16 \
            click_script="sketchybar --set $NAME popup.drawing=off; open -a Calendar"
    done
fi

#!/usr/bin/env bash
# Replay pre-captured privdoc output with progressive timing for VHS

FILE="demo/output_ansi.txt"
[ ! -f "$FILE" ] && echo "Missing $FILE" && exit 1

section=0
while IFS= read -r line; do
    # Clean carriage returns from script capture
    line="${line%$'\r'}"

    case "$line" in
        *"╭─"*|*$'\xe2\x95\xad'*)
            sleep 0.4
            printf '%s\n' "$line"
            section=$((section + 1))
            ;;
        *"╰─"*|*$'\xe2\x95\xb0'*)
            printf '%s\n' "$line"
            sleep 0.1
            ;;
        *"┌─"*|*$'\xe2\x94\x8c'*)
            sleep 0.15
            printf '%s\n' "$line"
            ;;
        *"└─"*|*$'\xe2\x94\x94'*)
            printf '%s\n' "$line"
            sleep 0.05
            ;;
        "")
            printf '\n'
            sleep 0.02
            ;;
        *)
            printf '%s\n' "$line"
            sleep 0.03
            ;;
    esac
done < "$FILE"

sleep 2

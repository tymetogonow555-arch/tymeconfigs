#!/usr/bin/env bash

if [[ "$1" == "next" ]]; then
    case "$(fcitx5-remote -n 2>/dev/null)" in
        keyboard-us)          fcitx5-remote -s keyboard-ru-phonetic ;;
        keyboard-ru-phonetic) fcitx5-remote -s keyboard-th ;;
        keyboard-th)          fcitx5-remote -s pinyin ;;
        *)                    fcitx5-remote -s keyboard-us ;;
    esac
    exit 0
fi

print_lang() {
    case "$(fcitx5-remote -n 2>/dev/null)" in
        keyboard-us)          echo "  EN" ;;
        keyboard-ru-phonetic) echo "  RU" ;;
        keyboard-th)          echo "  TH" ;;
        pinyin)               echo "  ZH" ;;
        *)                    echo "  EN" ;;
    esac
}

print_lang
dbus-monitor --session "type='signal',interface='org.kde.StatusNotifierItem',member='NewIcon'" 2>/dev/null | \
while IFS= read -r line; do
    case "$line" in
        *member=NewIcon*) print_lang ;;
    esac
done

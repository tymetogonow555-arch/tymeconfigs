function __tyme_load_theme
    set -l theme_env "$HOME/.local/share/tyme-theme.env"
    if test -f "$theme_env"
        while read -l line
            if string match -qr '^(export )?(TYME_RGB_[1-5]|FZF_DEFAULT_OPTS)=' -- "$line"
                set -l clean (string replace -r '^export ' '' -- "$line")
                set -l kv (string split -m 1 '=' -- "$clean")
                set -l val (string trim -c '"' -- "$kv[2]")
                set -gx "$kv[1]" "$val"
            end
        end < "$theme_env"
    end
end

function fish_prompt
    __tyme_load_theme

    set -l C_RESET \e\[0m
    set -l C_BOLD \e\[1m

    set -l FG_DARK \e\[38\;2\;10\;15\;24m
    set -l FG_WHITE \e\[38\;2\;240\;246\;252m
    set -l FG_BLUE1
    set -l FG_BLUE2
    set -l FG_STEP1
    set -l FG_STEP2
    set -l FG_DARKBG
    set -l BG_BLUE1
    set -l BG_BLUE2
    set -l BG_STEP1
    set -l BG_STEP2
    set -l BG_DARKBG

    if test -n "$KITTY_WINDOW_ID"; or test "$TERM" = "xterm-kitty"
        set FG_BLUE1 \e\[38\;5\;200m
        set FG_BLUE2 \e\[38\;5\;201m
        set FG_STEP1 \e\[38\;5\;202m
        set FG_STEP2 \e\[38\;5\;203m
        set FG_DARKBG \e\[38\;5\;204m

        set BG_BLUE1 \e\[48\;5\;200m
        set BG_BLUE2 \e\[48\;5\;201m
        set BG_STEP1 \e\[48\;5\;202m
        set BG_STEP2 \e\[48\;5\;203m
        set BG_DARKBG \e\[48\;5\;204m
    else
        set -l RGB1 (test -n "$TYME_RGB_1"; and echo "$TYME_RGB_1"; or echo "30;144;255")
        set -l RGB2 (test -n "$TYME_RGB_2"; and echo "$TYME_RGB_2"; or echo "22;89;156")
        set -l RGB3 (test -n "$TYME_RGB_3"; and echo "$TYME_RGB_3"; or echo "17;61;107")
        set -l RGB4 (test -n "$TYME_RGB_4"; and echo "$TYME_RGB_4"; or echo "13;40;71")
        set -l RGB5 (test -n "$TYME_RGB_5"; and echo "$TYME_RGB_5"; or echo "15;23;36")

        set FG_BLUE1 \e\[38\;2\;"$RGB1"m
        set FG_BLUE2 \e\[38\;2\;"$RGB2"m
        set FG_STEP1 \e\[38\;2\;"$RGB3"m
        set FG_STEP2 \e\[38\;2\;"$RGB4"m
        set FG_DARKBG \e\[38\;2\;"$RGB5"m

        set BG_BLUE1 \e\[48\;2\;"$RGB1"m
        set BG_BLUE2 \e\[48\;2\;"$RGB2"m
        set BG_STEP1 \e\[48\;2\;"$RGB3"m
        set BG_STEP2 \e\[48\;2\;"$RGB4"m
        set BG_DARKBG \e\[48\;2\;"$RGB5"m
    end

    set -l CAP_L \ue0b6
    set -l CAP_R \ue0b4
    set -l SEP \ue0b0
    set -l ICON_VIM \ue760
    set -l ICON_ARCH \uf303
    set -l ICON_CLK \uf017
    set -l ICON_END \uebfe

    set -l cwd (prompt_pwd --dir-length=0)
    set -l now (date +%H:%M)

    printf '\n'
    printf '%s%s' "$FG_BLUE1" "$CAP_L"
    printf '%s%s%s %s%s fish %s' "$BG_BLUE1" "$FG_DARK" "$C_BOLD" "$ICON_VIM" "$ICON_ARCH" "$C_RESET"
    printf '%s%s%s' "$BG_BLUE2" "$FG_BLUE1" "$SEP"
    printf '%s%s%s %s %s' "$BG_BLUE2" "$FG_WHITE" "$C_BOLD" "$cwd" "$C_RESET"
    printf '%s%s%s ' "$BG_STEP1" "$FG_BLUE2" "$SEP"
    printf '%s%s%s ' "$BG_STEP2" "$FG_STEP1" "$SEP"
    printf '%s%s%s' "$BG_DARKBG" "$FG_STEP2" "$SEP"
    printf '%s%s %s %s %s' "$BG_DARKBG" "$FG_WHITE" "$ICON_CLK" "$now" "$C_RESET"
    printf '%s%s ' "$FG_DARKBG" "$CAP_R"
    printf '%s%s%s%s ' "$FG_BLUE1" "$C_BOLD" "$ICON_END" "$C_RESET"
end

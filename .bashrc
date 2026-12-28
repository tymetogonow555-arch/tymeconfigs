#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

# Auto-start fish for interactive sessions unless skipped (e.g. Ctrl+P toggle) or launched from fish
if [[ -z "${SKIP_FISH_AUTO:-}" && -z "${BASH_EXECUTION_STRING:-}" ]] \
   && [[ "$(ps -o comm= -p "$PPID" 2>/dev/null)" != "fish" ]] \
   && command -v fish >/dev/null 2>&1; then
    shopt -q login_shell && __tyme_login='--login' || __tyme_login=''
    exec fish $__tyme_login
fi

alias ls='ls --color=auto'
alias grep='grep --color=auto'
PS1='[\u@\h \W]\$ '

eval "$(thefuck --alias)"


# Added by Antigravity CLI installer
export PATH="/home/tyme/.local/bin:$PATH"

# kilo
export PATH=/home/tyme/.kilo/bin:$PATH
export PATH="$HOME/.npm-global/bin:$PATH"

# opencode
export PATH=/home/tyme/.opencode/bin:$PATH
export PS1="\[\e[38;2;30;144;255m\]\w 󰣇 \[\e[0m\]"
cmatrix() {
    /home/tyme/.local/bin/tyme-live-run cmatrix "$@"
}
tty-clock() {
    /home/tyme/.local/bin/tyme-live-run tty-clock "$@"
}
btop() {
    /home/tyme/.local/bin/tyme-live-run btop "$@"
}

# ── TYME DYNAMIC THEME POWERLINE PROMPT ──
__tyme_prompt() {
    local theme_env="$HOME/.local/share/tyme-theme.env"
    [[ -f "$theme_env" ]] && source "$theme_env"

    local C_RESET='\[\e[0m\]'
    local C_BOLD='\[\e[1m\]'

    # Foreground and background colors: use kitty dynamic palette slots (200-204)
    # when inside kitty so existing prompts recolor live on SIGUSR1; fall back to
    # truecolor elsewhere.
    local FG_DARK='\[\e[38;2;10;15;24m\]'
    local FG_WHITE='\[\e[38;2;240;246;252m\]'
    local FG_BLUE1 FG_BLUE2 FG_STEP1 FG_STEP2 FG_DARKBG
    local BG_BLUE1 BG_BLUE2 BG_STEP1 BG_STEP2 BG_DARKBG

    if [[ -n "${KITTY_WINDOW_ID:-}" || "${TERM:-}" == "xterm-kitty" ]]; then
        FG_BLUE1='\[\e[38;5;200m\]'
        FG_BLUE2='\[\e[38;5;201m\]'
        FG_STEP1='\[\e[38;5;202m\]'
        FG_STEP2='\[\e[38;5;203m\]'
        FG_DARKBG='\[\e[38;5;204m\]'

        BG_BLUE1='\[\e[48;5;200m\]'
        BG_BLUE2='\[\e[48;5;201m\]'
        BG_STEP1='\[\e[48;5;202m\]'
        BG_STEP2='\[\e[48;5;203m\]'
        BG_DARKBG='\[\e[48;5;204m\]'
    else
        local RGB1="${TYME_RGB_1:-30;144;255}"
        local RGB2="${TYME_RGB_2:-22;89;156}"
        local RGB3="${TYME_RGB_3:-17;61;107}"
        local RGB4="${TYME_RGB_4:-13;40;71}"
        local RGB5="${TYME_RGB_5:-15;23;36}"

        FG_BLUE1="\[\e[38;2;${RGB1}m\]"
        FG_BLUE2="\[\e[38;2;${RGB2}m\]"
        FG_STEP1="\[\e[38;2;${RGB3}m\]"
        FG_STEP2="\[\e[38;2;${RGB4}m\]"
        FG_DARKBG="\[\e[38;2;${RGB5}m\]"

        BG_BLUE1="\[\e[48;2;${RGB1}m\]"
        BG_BLUE2="\[\e[48;2;${RGB2}m\]"
        BG_STEP1="\[\e[48;2;${RGB3}m\]"
        BG_STEP2="\[\e[48;2;${RGB4}m\]"
        BG_DARKBG="\[\e[48;2;${RGB5}m\]"
    fi

    # Powerline / Nerd Font glyphs (UTF-8 escapes so copy-paste never mangles them)
    local CAP_L=$'\ue0b6'   # 
    local CAP_R=$'\ue0b4'   # 
    local SEP=$'\ue0b0'     # 
    local ICON_VIM=$'\ue760'  # 
    local ICON_ARCH=$'\uf303' # 󰣇
    local ICON_CLK=$'\uf017'  # 
    local ICON_END=$'\uebfe'  # 

    PS1="\n"
    PS1+="${FG_BLUE1}${CAP_L}"
    PS1+="${BG_BLUE1}${FG_DARK}${C_BOLD} ${ICON_VIM}${ICON_ARCH} \s ${C_RESET}"
    PS1+="${BG_BLUE2}${FG_BLUE1}${SEP}"
    PS1+="${BG_BLUE2}${FG_WHITE}${C_BOLD} \w ${C_RESET}"
    PS1+="${BG_STEP1}${FG_BLUE2}${SEP} "
    PS1+="${BG_STEP2}${FG_STEP1}${SEP} "
    PS1+="${BG_DARKBG}${FG_STEP2}${SEP}"
    PS1+="${BG_DARKBG}${FG_WHITE} ${ICON_CLK} \A ${C_RESET}"
    PS1+="${FG_DARKBG}${CAP_R} "
    PS1+="${FG_BLUE1}${C_BOLD}${ICON_END}${C_RESET} "
}
PROMPT_COMMAND="__tyme_prompt"

# ── TYME RICE SHELL TOOLS ──
[[ -f "$HOME/.local/share/tyme-theme.env" ]] && source "$HOME/.local/share/tyme-theme.env"

if command -v eza >/dev/null 2>&1; then
    alias ls='eza --icons=auto --group-directories-first'
    alias ll='eza -la --icons=auto --group-directories-first'
    alias lt='eza --tree --level=2 --icons=auto'
fi

if command -v bat >/dev/null 2>&1; then
    alias cat='bat --paging=never'
    export MANPAGER="sh -c 'col -bx | bat -l man -p'"
fi

if command -v fzf >/dev/null 2>&1; then
    eval "$(fzf --bash 2>/dev/null || true)"
fi

if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init bash)"
    alias cd='z'
fi

y() {
    command -v yazi >/dev/null 2>&1 || { echo "Install yazi first: sudo pacman -S yazi"; return 1; }
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
    yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
    rm -f -- "$tmp"
}

# Ctrl+P switches back to fish
case "${HISTCONTROL:-}" in
    *ignorespace*|*ignoreboth*) ;;
    "") HISTCONTROL=ignoreboth ;;
    *) HISTCONTROL="${HISTCONTROL}:ignorespace" ;;
esac
bind '"\C-p": "\C-e\C-u exec env -u SKIP_FISH_AUTO fish\n"'

# Ollama speed optimizations (4GB VRAM)
export OLLAMA_FLASH_ATTENTION=1
export OLLAMA_KV_CACHE_TYPE=q4_0
export OLLAMA_KEEP_ALIVE=-1
export OLLAMA_NUM_PARALLEL=1

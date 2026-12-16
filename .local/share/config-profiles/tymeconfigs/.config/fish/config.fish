# Suppress greeting to match bash
set -g fish_greeting

# PATH
fish_add_path -g /home/tyme/.local/bin /home/tyme/.kilo/bin "$HOME/.npm-global/bin" /home/tyme/.opencode/bin

if status is-interactive
    # Load dynamic theme env
    if functions -q __tyme_load_theme
        __tyme_load_theme
    end

    # Live-run wrappers
    function cmatrix
        /home/tyme/.local/bin/tyme-live-run cmatrix $argv
    end
    function tty-clock
        /home/tyme/.local/bin/tyme-live-run tty-clock $argv
    end
    function btop
        /home/tyme/.local/bin/tyme-live-run btop $argv
    end

    # Aliases & CLI tools
    if type -q eza
        alias ls 'eza --icons=auto --group-directories-first'
        alias ll 'eza -la --icons=auto --group-directories-first'
        alias lt 'eza --tree --level=2 --icons=auto'
    else
        alias ls 'ls --color=auto'
    end

    alias grep 'grep --color=auto'

    if type -q bat
        alias cat 'bat --paging=never'
        set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
    end

    if type -q thefuck
        thefuck --alias | source
    end

    if type -q fzf
        fzf --fish | source
    end

    if type -q zoxide
        zoxide init fish | source
        alias cd 'z'
    end

    function y
        if not type -q yazi
            echo "Install yazi first: sudo pacman -S yazi"
            return 1
        end
        set -l tmp (mktemp -t "yazi-cwd.XXXXXX")
        yazi $argv --cwd-file="$tmp"
        set -l cwd (command cat -- "$tmp")
        if test -n "$cwd"; and test "$cwd" != "$PWD"
            builtin cd -- "$cwd"
        end
        rm -f -- "$tmp"
    end

    # Ctrl+P switches to bash
    function __tyme_switch_to_bash
        commandline -r ' SKIP_FISH_AUTO=1 exec bash'
        commandline -f execute
    end
    bind ctrl-p __tyme_switch_to_bash
    if bind -M insert >/dev/null 2>&1
        bind -M insert ctrl-p __tyme_switch_to_bash
    end
end

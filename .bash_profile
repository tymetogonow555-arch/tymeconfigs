#
# ~/.bash_profile
#

[[ -f ~/.bashrc ]] && . ~/.bashrc


# Added by Antigravity CLI installer
export PATH="/home/tyme/.local/bin:$PATH"

# Ensure active tymeconfig/caelestia profile symlinks match persisted state
command -v tyme-config-switch >/dev/null 2>&1 && tyme-config-switch restore >/dev/null 2>&1 || true

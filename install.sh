#!/usr/bin/env bash
# Installs wsl-tabs for the current user.
#   ./install.sh              copy wsl-tabs to ~/.local/bin
#   ./install.sh --link       symlink instead (for development: edits apply at once)
#   ./install.sh --lang pt    force the language (en|pt); default: Windows display language
# Environment: BIN_DIR (default ~/.local/bin)
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bin_dir=${BIN_DIR:-$HOME/.local/bin}
unit_dir=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user
config=${XDG_CONFIG_HOME:-$HOME/.config}/wsl-tabs/config
bashrc=$HOME/.bashrc
link=0 lang=

while [ $# -gt 0 ]; do
    case $1 in
        --link) link=1 ;;
        --lang) lang=${2:-}; shift ;;
        -h|--help) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "install.sh: unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

ok()   { if [ -t 1 ]; then printf "  \033[32m✓\033[0m %s\n" "$*"; else printf "  ✓ %s\n" "$*"; fi; }
warn() { if [ -t 1 ]; then printf "  \033[33m!\033[0m %s\n" "$*"; else printf "  ! %s\n" "$*"; fi; }
die()  { printf "  ✗ %s\n" "$*" >&2; exit 1; }

echo "Installing wsl-tabs"

# --- requirements
[ -n "${WSL_DISTRO_NAME:-}" ] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null \
    || die "this is not WSL"
command -v python3 >/dev/null || die "python3 not found (sudo apt install python3)"
python3 -c 'import sys; sys.exit(sys.version_info < (3, 8))' || die "python3 >= 3.8 required"
command -v wt.exe >/dev/null || warn "wt.exe not on PATH: Windows Terminal is needed to reopen tabs"
systemd_ok=1
if ! systemctl --user show-environment >/dev/null 2>&1; then
    systemd_ok=0
    warn "systemd is not running in this distro, so automatic snapshots are off."
    warn "  Enable it: add [boot] systemd=true to /etc/wsl.conf, then 'wsl.exe --shutdown'."
    warn "  Meanwhile you can run 'wsl-tabs --snapshot' by hand."
fi

# --- program
mkdir -p "$bin_dir"
if [ $link = 1 ]; then
    ln -sfn "$here/wsl-tabs" "$bin_dir/wsl-tabs"
    ok "linked $bin_dir/wsl-tabs -> $here/wsl-tabs"
else
    install -m 755 "$here/wsl-tabs" "$bin_dir/wsl-tabs"
    ok "installed $bin_dir/wsl-tabs"
fi

# --- language (WSL usually has LANG=C.UTF-8, so ask Windows)
mkdir -p "$(dirname "$config")"
touch "$config"
if [ -z "$lang" ] && ! grep -q '^lang=' "$config"; then
    psh=$(wslpath -u 'C:\' 2>/dev/null || echo /mnt/c/)Windows/System32/WindowsPowerShell/v1.0/powershell.exe
    ui=$("$psh" -NoProfile -NonInteractive -Command '(Get-UICulture).Name' 2>/dev/null | tr -d '\r' || true)
    case $ui in pt*) lang=pt ;; *) lang=en ;; esac
fi
if [ -n "$lang" ]; then
    case $lang in en|pt) ;; *) die "--lang must be en or pt" ;; esac
    sed -i '/^lang=/d' "$config"
    echo "lang=$lang" >> "$config"
fi
ok "language: $(sed -n 's/^lang=//p' "$config") ($config)"

# --- timer
if [ $systemd_ok = 1 ]; then
    mkdir -p "$unit_dir"
    sed "s|@BIN@|$bin_dir|" "$here/systemd/wsl-tabs-snapshot.service" > "$unit_dir/wsl-tabs-snapshot.service"
    cp "$here/systemd/wsl-tabs-snapshot.timer" "$unit_dir/"
    systemctl --user daemon-reload
    systemctl --user enable --now wsl-tabs-snapshot.timer >/dev/null 2>&1
    ok "snapshot every 30 min (systemctl --user status wsl-tabs-snapshot.timer)"
fi

# --- ~/.bashrc: offer to restore on the first terminal; put old commands in history
block=$(cat <<BLOCK
# >>> wsl-tabs >>>
# Offers to reopen your tabs when you open the first terminal after a reboot.
if [[ \$- == *i* ]] && [ -x "$bin_dir/wsl-tabs" ]; then
    if [[ -n "\${WT_SESSION:-}" && -z "\${TMUX:-}" && -z "\${WSL_TABS_CMD:-}" ]]; then
        "$bin_dir/wsl-tabs" --on-start
    fi
    if [[ -n "\${WSL_TABS_CMD:-}" ]]; then   # tab reopened by wsl-tabs
        history -r; history -s -- "\$WSL_TABS_CMD"; unset WSL_TABS_CMD
    fi
fi
# <<< wsl-tabs <<<
BLOCK
)
touch "$bashrc"
if grep -q '^# >>> wsl-tabs >>>' "$bashrc"; then
    python3 - "$bashrc" "$block" <<'PY'
import re, sys
p, block = sys.argv[1], sys.argv[2]
s = open(p).read()
s = re.sub(r"# >>> wsl-tabs >>>.*?# <<< wsl-tabs <<<", lambda m: block, s, flags=re.S)
open(p, "w").write(s)
PY
    ok "updated the wsl-tabs block in $bashrc"
else
    printf '\n%s\n' "$block" >> "$bashrc"
    ok "added the wsl-tabs block to $bashrc"
fi

# --- first snapshot
"$bin_dir/wsl-tabs" --snapshot && ok "first snapshot saved"
case ":$PATH:" in *":$bin_dir:"*) ;; *) warn "$bin_dir is not on your PATH" ;; esac
echo
echo "Done. Try: wsl-tabs"

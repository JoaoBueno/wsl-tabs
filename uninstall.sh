#!/usr/bin/env bash
# Removes wsl-tabs. Saved snapshots and config are kept unless --purge.
set -euo pipefail
bin_dir=${BIN_DIR:-$HOME/.local/bin}
unit_dir=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user
purge=0
[ "${1:-}" = --purge ] && purge=1

systemctl --user disable --now wsl-tabs-snapshot.timer >/dev/null 2>&1 || true
rm -f "$unit_dir/wsl-tabs-snapshot.timer" "$unit_dir/wsl-tabs-snapshot.service"
systemctl --user daemon-reload 2>/dev/null || true
rm -f "$bin_dir/wsl-tabs"
if [ -f "$HOME/.bashrc" ]; then
    python3 - "$HOME/.bashrc" <<'PY'
import re, sys
p = sys.argv[1]
s = open(p).read()
s = re.sub(r"\n?# >>> wsl-tabs >>>.*?# <<< wsl-tabs <<<\n?", "\n", s, flags=re.S)
open(p, "w").write(s)
PY
fi
if [ $purge = 1 ]; then
    rm -rf "${XDG_STATE_HOME:-$HOME/.local/state}/wsl-tabs" "${XDG_CONFIG_HOME:-$HOME/.config}/wsl-tabs"
    echo "wsl-tabs removed, including snapshots and config."
else
    echo "wsl-tabs removed. Snapshots kept in ${XDG_STATE_HOME:-$HOME/.local/state}/wsl-tabs (--purge to delete)."
fi

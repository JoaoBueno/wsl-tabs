#!/usr/bin/env bash
# Throwaway demo for recording the README GIF. It opens its own Windows
# Terminal window with its own snapshot folder: your real tabs and snapshots
# are not touched.
#
#   demo/setup.sh           prepare everything and open the demo window
#   demo/setup.sh --clean   remove everything it created
#
# In the demo window run:  wsl-tabs -r   (then Enter)
set -euo pipefail

DEMO=${DEMO:-$HOME/wsl-tabs-demo}
STATE=$DEMO/.state                     # XDG_STATE_HOME for the demo only
WIN=wsl-tabs-demo                      # Windows Terminal window name
SID_API=7d3f2a10-5c4e-4b8a-9e61-0a1b2c3d4e01
SID_WEB=7d3f2a10-5c4e-4b8a-9e61-0a1b2c3d4e02
PROJECTS=$HOME/.claude/projects
ENC=$(printf '%s' "$DEMO" | sed 's/[^a-zA-Z0-9]/-/g')   # Claude's folder name for $DEMO

if [ "${1:-}" = "--clean" ]; then
    rm -rf "$DEMO"
    rm -rf "$PROJECTS/$ENC"-*
    rm -f "$PROJECTS"/*/"$SID_API".jsonl "$PROJECTS"/*/"$SID_WEB".jsonl
    echo "demo removed"
    exit 0
fi

: "${WT_SESSION:?run this from a Windows Terminal tab}"
command -v claude >/dev/null || { echo "claude not found"; exit 1; }

# --- demo projects
mkdir -p "$DEMO"/{api,web,infra} "$STATE/wsl-tabs/snapshots"
cat > "$DEMO/api/server.js" <<'EOF'
const express = require("express");
const app = express();
app.post("/login", (req, res) => res.json({ ok: true }));
app.listen(3000);
EOF
cat > "$DEMO/web/package.json" <<'EOF'
{ "name": "web", "scripts": { "dev": "vite" } }
EOF
cat > "$DEMO/infra/main.tf" <<'EOF'
resource "aws_s3_bucket" "assets" { bucket = "demo-assets" }
EOF

# --- two short Claude conversations (a cent or so, with haiku)
session() {   # dir sid title prompt
    local f
    f=$(ls "$PROJECTS"/*/"$2".jsonl 2>/dev/null | head -1 || true)
    if [ -z "$f" ]; then
        echo "creating Claude session: $3"
        (cd "$1" && claude -p --model haiku --session-id "$2" "$4" </dev/null >/dev/null)
        f=$(ls "$PROJECTS"/*/"$2".jsonl | head -1)
    fi
    # the same entry /rename writes
    grep -q '"custom-title"' "$f" ||
        printf '{"type":"custom-title","customTitle":"%s","sessionId":"%s"}\n' "$3" "$2" >> "$f"
}
trust() {   # answer "trust this folder?" once, off screen, so it is not in the GIF
    python3 -c 'import json,sys,os
d = json.load(open(os.path.expanduser("~/.claude.json")))
sys.exit(0 if d.get("projects", {}).get(sys.argv[1], {}).get("hasTrustDialogAccepted") else 1)' "$1" && return
    command -v tmux >/dev/null || { echo "(no tmux: claude will ask to trust $1)"; return; }
    echo "trusting $1 in Claude"
    tmux new-session -d -s wsl-tabs-demo -x 120 -y 40 -c "$1" claude
    for _ in $(seq 30); do
        sleep 0.5
        if tmux capture-pane -p -t wsl-tabs-demo 2>/dev/null | grep -q "Yes, I trust"; then
            # the cursor starts on "No, exit"
            tmux send-keys -t wsl-tabs-demo Down; sleep 0.5
            tmux send-keys -t wsl-tabs-demo Enter; sleep 4
            break
        fi
    done
    tmux send-keys -t wsl-tabs-demo "/exit" Enter 2>/dev/null || true; sleep 2
    tmux kill-session -t wsl-tabs-demo 2>/dev/null || true
}
trust "$DEMO/api"
trust "$DEMO/web"
session "$DEMO/api" "$SID_API" "Fix the login bug" \
    "In 3 short bullet points: how would you debug a login endpoint whose session cookie expires right away? No code."
session "$DEMO/web" "$SID_WEB" "Dark mode for settings" \
    "In 3 short bullet points: plan adding a dark mode toggle to a settings page. No code."

# --- the snapshot the demo restores
DEMO=$DEMO STATE=$STATE SID_API=$SID_API SID_WEB=$SID_WEB python3 - <<'EOF'
import json, os, time
d, prof = os.environ["DEMO"], os.environ.get("WT_PROFILE_ID") or None
def tab(i, cwd, color, claude=None, cmd=None):
    return {"pid": 900000 + i, "start": i, "cwd": f"{d}/{cwd}", "cmd": cmd, "profile": prof,
            "claude": claude and {"sessionId": claude, "name": cwd, "startedAt": 0},
            "color": color, "wt_pos": [1, i]}
snap = {"version": 3, "taken": time.time(), "tabs": [
    tab(1, "api", "#1e90ff", claude=os.environ["SID_API"]),
    tab(2, "web", "#8a2be2", claude=os.environ["SID_WEB"]),
    tab(3, "web", "#3cb371", cmd="npm run dev"),
    tab(4, "infra", "#ff8c00"),
]}
p = os.path.join(os.environ["STATE"], "wsl-tabs", "snapshots", time.strftime("%Y%m%d-%H%M%S") + ".json")
json.dump(snap, open(p, "w"))
EOF

[ -n "${NO_OPEN:-}" ] && exit 0

# --- the demo window: English, demo snapshots, tabs reopen in this window
wt.exe -w "$WIN" new-tab ${WT_PROFILE_ID:+-p "$WT_PROFILE_ID"} --title demo \
    wsl.exe -d "$WSL_DISTRO_NAME" --cd "$DEMO" -- \
    env XDG_STATE_HOME="$STATE" WSL_TABS_LANG=en WSL_TABS_WINDOW="$WIN" bash -li   # login: ~/.profile puts ~/.local/bin on PATH

cat <<EOF

Demo window opened. Start recording it, then type:  wsl-tabs -r  and Enter.
Remove the demo afterwards with:  $0 --clean
EOF

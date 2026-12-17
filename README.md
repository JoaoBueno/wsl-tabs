# wsl-tabs

**Restores your Windows Terminal tabs after a reboot or crash.**

*[Leia em português](README.pt-BR.md)*

![wsl-tabs demo](docs/demo.gif)

If you live in a dozen WSL tabs (or several Claude Code sessions) and Windows
reboots for an update, the PC overheats, WSL updates itself or you close
Windows Terminal by accident, everything is gone. Windows Terminal's own
"restore previous session" only saves the layout on a clean close, so it does
not help after a crash.

`wsl-tabs` takes a small snapshot of your tabs every 30 minutes and, after the
reboot, reopens what is missing, in the same order, with the same profile and
tab color:

```
$ wsl-tabs -r

Tabs from the snapshot of 11/30 13:50 that are not open now:
  1. [claude] Fix the parser regression          ~/src/parser
  2. [claude] Release notes for 2.4              ~/src/app
  3. [shell ] app                                ~/src/app  (was running: npm run dev)
  4. [shell ] infra                              ~/work/infra

Reopen? [Y = all / n = none / numbers, e.g. 1 3]
```

## How each tab comes back

| Tab was running | It reopens |
|---|---|
| [Claude Code](https://claude.com/claude-code) | in the directory where `claude` started, with `claude --resume <same session>` |
| a shell | in the same directory |
| a command (`npm run dev`, `top`…) | in its directory, with the command in the history: press ↑ to run it again. It is **never** re-run on its own. |
| an idle shell in `~` | not reopened |

When you open the first terminal after a reboot, the list shows up by itself.

## What it ignores

Only real Windows Terminal tabs are saved. These are left out:

- the shell Docker Desktop opens in your distro
- VS Code terminals (they inherit the tab's Windows Terminal variables)
- tmux / screen panes
- terminals created by programs running inside a tab, e.g. AI agents running
  commands with their own pty, or a Claude started by another Claude

## Install

Requirements: WSL 2 with systemd enabled, Windows Terminal, Python 3.8+.

```bash
git clone https://github.com/JoaoBueno/wsl-tabs.git ~/wsl-tabs
cd ~/wsl-tabs
./install.sh
```

The installer copies `wsl-tabs` to `~/.local/bin`, enables a systemd `--user`
timer, adds a small marked block to `~/.bashrc` and picks the language from
your Windows display language. Options: `--link` (symlink instead of copy,
for development), `--lang en|pt`.

systemd off? Add this to `/etc/wsl.conf` and run `wsl.exe --shutdown`:

```ini
[boot]
systemd=true
```

Uninstall: `./uninstall.sh` (snapshots are kept; `--purge` deletes them).

## Usage

```
wsl-tabs                 help
wsl-tabs -l [N|all]      list saved snapshots (default 10)
wsl-tabs -p [N|all]      pick a snapshot and reopen what is missing
wsl-tabs -r [-y]         reopen what is missing from the newest snapshot
wsl-tabs -s              save a snapshot now
wsl-tabs -P              list saved projects
wsl-tabs -g NAME [-x]    save a project's tabs under a name (-x: and close them)
wsl-tabs -o [NAME]       reopen a saved project (no name: choose from a list)
wsl-tabs --forget NAME   delete a saved project
wsl-tabs --details       how it works
wsl-tabs --json          print the current snapshot (diagnostics)
```

Portuguese aliases work too: `-e/--escolher`, `-u/--ultimo`, `-f/--foto`,
`--listar`, `--detalhes`, `-t/--trabalhos`, `-a/--abrir`, `--guardar`, `--esquecer`.

## Saved projects

Snapshots protect you from crashes. Saved projects are for parking a piece of
work today and picking it up another day:

```
$ wsl-tabs -g parser -x

Open tabs (marked: same color as this tab):
  [x]  1. [claude] ● Fix the parser regression     ~/src/parser
  [x]  2. [shell ] ● parser                        ~/src/parser  (was running: cargo watch)
  [ ]  3. [claude] ● Release notes for 2.4         ~/src/app

Save the marked tabs as "parser" and close them? [Y = yes / numbers to mark or unmark, e.g. 3 4 / n = cancel]
```

A week later, `wsl-tabs -o parser` brings those tabs back (same order,
colors and Claude Code conversations). `wsl-tabs -o` lists what is saved.

- **Which tabs come marked:** the tabs that came from that project before;
  otherwise those with the same color as the tab you run it from (so give
  each project its own tab color); otherwise those in the same git
  repository. Type numbers to mark or unmark, Enter to save.
- Saving again under the same name replaces it. Saved projects are never
  deleted on their own (`wsl-tabs --forget NAME` does it).
- `-x` closes the tabs with each tab's close button (UI Automation).
- Claude Code itself deletes conversations idle for more than
  `cleanupPeriodDays` (default 30) days; raise it in `~/.claude/settings.json`
  if you park projects for longer.

## How it works

- **Finding tabs:** every Windows Terminal tab running WSL is the session
  leader of a `/dev/pts`, started by WSL's relay process and carrying
  `WT_SESSION` (unique per tab) in its environment. `wsl-tabs` reads `/proc`
  for these.
- **Claude Code:** live sessions come from `~/.claude/sessions/<pid>.json`
  (checked against the process start time, so stale files from an earlier
  boot are ignored). This is an internal Claude Code format: if it changes,
  tabs still come back, just as plain shells.
- **Tab order:** WSL cannot see tab positions, so `wsl-tabs` asks the Windows
  Terminal window through UI Automation (PowerShell, ~1 s) and matches each
  tab title to a tab.
- **Tab colors:** a color picked from the tab menu lives only in Windows
  Terminal's memory, so `wsl-tabs` renders the window (`PrintWindow`) and
  reads each tab's pixels (unselected tabs are drawn at 30% opacity, which
  is undone). If the window is minimized or the mouse is over a tab, the
  color from the previous snapshot is kept. Tabs reopen with `--tabColor`.
- **Snapshots:** `~/.local/state/wsl-tabs/snapshots/`, one JSON file per
  change; the newest 50 are kept. An empty state never replaces a useful
  snapshot.
- **Reopening:** `wt.exe -w 0 new-tab -p <profile> --tabColor <color> wsl.exe --cd <dir> …`. Each
  new tab reports back, and tabs that Windows Terminal dropped are retried
  once.

## Configuration

`~/.config/wsl-tabs/config`:

```ini
lang=en     # en | pt  (env WSL_TABS_LANG overrides)
keep=50     # snapshots kept
```

The interval is in the timer: `systemctl --user edit wsl-tabs-snapshot.timer`.

## License

MIT

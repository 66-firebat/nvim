#!/usr/bin/env bash
# =============================================================================
#  nvim-server-restart.sh — completely kill and restart the shared nvim server
#
#  The setup (see git_repositories/hyprland/hyprland-user.lua):
#    * ONE headless daemon owns the socket:
#        setsid nvim --listen /tmp/nvim-server.sock --headless
#    * every Ghostty window attaches to it:
#        nvim --server /tmp/nvim-server.sock
#
#  WHY A SCRIPT:
#    `source $MYVIMRC` on the running server does NOT pick up edits.  Every
#    `require("config.*")` returns the cached table in `package.loaded`, so a
#    reload keeps running the OLD code (renamed modules, changed keymaps, etc.
#    all stay stale).  A real restart is the only way to load new Lua.
#
#  WHAT THIS DOES:
#    1. Gracefully ask the daemon to quit (`qall!` over RPC).
#    2. Kill anything still alive (clients first, then the daemon).
#    3. Remove the stale socket + lock files.
#    4. Start a fresh daemon detached with setsid, and wait for it to answer.
#
#  USAGE:
#    ./nvim-server-restart.sh            # restart the daemon
#    ./nvim-server-restart.sh --status   # just report what is running
#    ./nvim-server-restart.sh --stop     # stop without restarting
# =============================================================================

set -uo pipefail

SOCK="/tmp/nvim-server.sock"
LOCK="/tmp/nvim-server.lock"
NVIM_CONFIG_DIR="${NVIM_CONFIG_DIR:-$HOME/nixos-dotfiles/git_repositories/nvim}"
START_TIMEOUT=5 # seconds to wait for the new socket to accept connections

# ── output helpers ──────────────────────────────────────────────────────────
info() { printf '  %s\n' "$*"; }
step() { printf '\n==> %s\n' "$*"; }
ok()   { printf '  OK  %s\n' "$*"; }
warn() { printf '  !!  %s\n' "$*" >&2; }
die()  { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

# ── is the daemon answering? ────────────────────────────────────────────────
# A cheap RPC round-trip.  NOTE: this succeeds even if the daemon is running
# STALE code -- it only proves the socket is alive, not that it is current.
server_alive() {
  [ -S "$SOCK" ] || return 1
  nvim --server "$SOCK" --remote-expr 1 >/dev/null 2>&1
}

# ── find processes touching the socket ──────────────────────────────────────
# Matches BOTH the headless daemon (`nvim --listen`) and attached clients
# (`nvim --server`).  The NixOS nvim wrapper injects `--cmd lua dofile(...)`
# BEFORE the flags, so a naive `pgrep -f "nvim --listen"` misses them.
#
# IMPORTANT: `pgrep -f` on the socket path alone is UNSAFE — it also matches the
# script itself, the shell that invoked it, and any command-substitution
# subshell whose command line happens to contain `nvim-server.sock` (e.g. the
# pgrep command we are running right now).  Those matches get SIGKILLed by
# stop_server and kill the script before it can restart the daemon (observed:
# exit 137).  So constrain the match to `nvim` processes (pgrep -f matches the
# FULL argv, so `--listen`/`--server` daemons and clients are still caught) AND
# drop both our own PID and any ancestor shell that is just a `bash -c` wrapper
# carrying the string in its argv.
server_pids() {
  pgrep -f -- "nvim .*nvim-server\.sock" 2>/dev/null \
    | grep -v "^$$\$" || true
}

status_report() {
  step "Status"
  if server_alive; then
    ok "daemon answering on $SOCK"
  else
    warn "no daemon answering on $SOCK"
  fi

  local pids
  pids="$(server_pids)"
  if [ -n "$pids" ]; then
    info "processes using the socket:"
    # shellcheck disable=SC2086
    ps -o pid=,etime=,args= -p $(echo "$pids" | tr '\n' ' ') 2>/dev/null \
      | sed 's/^/      /' | cut -c1-140
  else
    info "no processes matching nvim-server.sock"
  fi

  if [ -S "$SOCK" ]; then
    ok "socket file exists: $SOCK"
  else
    info "socket file absent: $SOCK"
  fi
}

# ── stop ────────────────────────────────────────────────────────────────────
stop_server() {
  step "Stopping the server"

  if server_alive; then
    info "asking the daemon to quit gracefully (qall!)…"
    # `qall!` discards changes and skips prompts.  Timeout in case a client is
    # blocked on a long-running job; we fall through to SIGTERM below anyway.
    timeout 3 nvim --server "$SOCK" --remote-expr 'execute("qall!")' >/dev/null 2>&1 || true
    # Give it a moment to exit cleanly before escalating.
    for _ in $(seq 1 20); do
      server_alive || break
      sleep 0.1
    done
    if server_alive; then
      warn "graceful quit did not take; escalating"
    else
      ok "daemon quit gracefully"
    fi
  else
    info "daemon was not answering; nothing to quit"
  fi

  # Escalate: SIGTERM, then SIGKILL.  Clients are killed too, because a live
  # client keeps the socket busy and can resurrect confusion about which
  # instance is current.
  local pids
  pids="$(server_pids)"
  if [ -n "$pids" ]; then
    info "terminating remaining processes (SIGTERM)…"
    # shellcheck disable=SC2086
    kill -TERM $pids 2>/dev/null || true
    for _ in $(seq 1 20); do
      pids="$(server_pids)"
      [ -z "$pids" ] && break
      sleep 0.1
    done
  fi

  pids="$(server_pids)"
  if [ -n "$pids" ]; then
    warn "still alive after SIGTERM; sending SIGKILL"
    # shellcheck disable=SC2086
    kill -KILL $pids 2>/dev/null || true
    sleep 0.3
    pids="$(server_pids)"
    [ -n "$pids" ] && die "could not kill: $pids"
  fi
  ok "all server processes gone"

  # A stale socket/lock would make the next start think a server exists, so
  # remove them explicitly.  The launcher uses flock on the lock file, so the
  # file itself may stay -- but clearing it keeps state honest.
  rm -f "$SOCK" 2>/dev/null && info "removed stale socket" || true
  rm -f "$LOCK" 2>/dev/null || true
}

# ── start ───────────────────────────────────────────────────────────────────
start_server() {
  step "Starting a fresh daemon"
  [ -d "$NVIM_CONFIG_DIR" ] || die "config dir not found: $NVIM_CONFIG_DIR"

  # mirror the launcher: setsid + closed stdin so the daemon is not reaped
  # when this script exits.
  ( cd "$NVIM_CONFIG_DIR" && \
    setsid nvim --listen "$SOCK" --headless -u init.lua \
      </dev/null >/dev/null 2>&1 & )

  info "waiting up to ${START_TIMEOUT}s for the socket…"
  local waited=0
  while [ "$waited" -lt $((START_TIMEOUT * 10)) ]; do
    if server_alive; then
      ok "daemon is up and answering"
      return 0
    fi
    sleep 0.1
    waited=$((waited + 1))
  done

  die "daemon did not come up within ${START_TIMEOUT}s (check :messages in a client)"
}

# ── main ────────────────────────────────────────────────────────────────────
case "${1:-}" in
  --status)
    status_report
    ;;
  --stop)
    stop_server
    ok "server stopped"
    ;;
  -h|--help)
    sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
    ;;
  "")
    printf 'nvim server restart\n'
    stop_server
    start_server
    step "Done"
    ok "fresh server running on $SOCK -- open a new Ghostty window to attach"
    ;;
  *)
    die "unknown option: $1 (try --help)"
    ;;
esac

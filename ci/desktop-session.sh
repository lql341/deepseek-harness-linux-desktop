#!/usr/bin/env bash
# Exercise the installed application inside a real (headless) desktop session:
#   * a window is actually created and mapped for the application process,
#   * closing the last window does not end the application (the macOS-like behaviour),
#   * a dsh:// activation through the handler the package registered brings that window back,
#   * a later plain launch is routed to the running instance and brings the window back too.
#
# The activation is checked before the plain relaunch on purpose: if only the second cycle fails,
# the fault is in the repeat path; if the activation fails on a single cycle, it is the activation.
#
# Run it under a display and a session bus, with a window manager on PATH:
#   dbus-run-session -- xvfb-run -a env SHOT_DIR=/tmp ci/desktop-session.sh
#
# Requires: xdotool, a window manager (openbox or fluxbox), imagemagick for screenshots.

set -uo pipefail

APP_BIN=${APP_BIN:-/usr/bin/deepseek-harness}
SHOT_DIR=${SHOT_DIR:-.}
MIN_WINDOW_SIZE=${MIN_WINDOW_SIZE:-200}
PROFILE_EXPECTATION=${PROFILE_EXPECTATION:-default}
FAILED=0
SESSION_HOME_CREATED=0
if [ -z "${DSH_HOME:-}" ]; then
  DSH_HOME=$(mktemp -d "${TMPDIR:-/tmp}/dsh-desktop-session.XXXXXX")
  SESSION_HOME_CREATED=1
fi
export DSH_HOME
export DSH_TELEMETRY_DISABLED=1

if [ "$PROFILE_EXPECTATION" = "disabled" ]; then
  mkdir -p "$DSH_HOME/profiles/desktop"
  printf '%s\n' '{"dsh":{"profile":{"bundles":["@deepseek-ai/dsh-base","@deepseek-ai/dsh-web-app"]}}}' \
    >"$DSH_HOME/profiles/desktop/package.json"
  # The marker records which bundle version was disabled; read it from the packaged runtime so a
  # bundle upgrade does not require editing this fixture.
  marker_version=$(sed -n 's/.*"dsh-scnet": *"\([^"]*\)".*/\1/p' \
    "/opt/DeepSeek Harness/resources/app.asar.unpacked/dsh/package.json" 2>/dev/null | head -1)
  printf '%s\n' "${marker_version:-unknown}" >"$DSH_HOME/profiles/desktop/.dsh-scnet.disabled"
elif [ "$PROFILE_EXPECTATION" = "legacy-default" ]; then
  mkdir -p "$DSH_HOME/profiles/desktop"
  printf '%s\n' '{"dsh":{"profile":{"bundles":["@deepseek-ai/dsh-base","@deepseek-ai/dsh-web-app"]}}}' \
    >"$DSH_HOME/profiles/desktop/package.json"
elif [ "$PROFILE_EXPECTATION" = "custom" ]; then
  mkdir -p "$DSH_HOME/profiles/desktop"
  printf '%s\n' '{"dsh":{"profile":{"bundles":["@deepseek-ai/dsh-web-app"]},"customMarker":"preserve-me"}}' \
    >"$DSH_HOME/profiles/desktop/package.json"
fi
# Electron refuses to start as root without --no-sandbox ("Running as root without --no-sandbox is
# not supported"). Containers commonly run as root; the hosted runners do not.
APP_ARGS=()
if [ "$(id -u)" = "0" ]; then
  APP_ARGS+=(--no-sandbox)
  echo "[session] note: running as root, launching with --no-sandbox"
fi

note() { echo "[session] $*"; }
fail() { echo "[session] FAIL: $*"; FAILED=1; }
known_issue() { echo "[session] KNOWN ISSUE: $*"; }

cleanup() {
  [ -n "${APP_PID:-}" ] && kill "$APP_PID" 2>/dev/null || true
  [ -n "${WM_PID:-}" ] && kill "$WM_PID" 2>/dev/null || true
  if [ "$SESSION_HOME_CREATED" -eq 1 ]; then rm -rf -- "$DSH_HOME"; fi
}
trap cleanup EXIT

command -v xdotool >/dev/null || { echo "[session] FAIL: xdotool is required" >&2; exit 1; }

# A window manager is needed for WM_DELETE_WINDOW to mean anything. Without one, `$!` below is
# unbound and `set -u` would abort the run with an "unbound variable" error instead of naming the
# real cause, so require one explicitly.
WM_PID=''
if command -v openbox >/dev/null; then
  openbox >openbox.log 2>&1 &
  WM_PID=$!
elif command -v fluxbox >/dev/null; then
  fluxbox >fluxbox.log 2>&1 &
  WM_PID=$!
else
  echo "[session] FAIL: a window manager (openbox or fluxbox) is required" >&2
  exit 1
fi
sleep 2

# A tray/indicator helper window is small and always present, so the assertions look for a window
# of real size and log every window the process owns while they wait.
main_window() {
  local pid=$1 best='' best_area=0 wid area
  for wid in $(xdotool search --pid "$pid" 2>/dev/null); do
    eval "$(xdotool getwindowgeometry --shell "$wid" 2>/dev/null)"
    area=$(( ${WIDTH:-0} * ${HEIGHT:-0} ))
    [ "${WIDTH:-0}" -ge "$MIN_WINDOW_SIZE" ] && [ "${HEIGHT:-0}" -ge "$MIN_WINDOW_SIZE" ] || continue
    if [ "$area" -gt "$best_area" ]; then best=$wid; best_area=$area; fi
  done
  [ -n "$best" ] && printf '%s' "$best"
}

describe_windows() {
  local pid=$1 wid
  for wid in $(xdotool search --pid "$pid" 2>/dev/null); do
    note "  window $wid name=$(xdotool getwindowname "$wid" 2>/dev/null) $(xdotool getwindowgeometry "$wid" 2>/dev/null | tr '\n' ' ')"
  done
}

wait_for_window() {
  local pid=$1 seconds=$2 found=''
  for _ in $(seq 1 "$seconds"); do
    found=$(main_window "$pid")
    [ -n "$found" ] && break
    sleep 1
  done
  printf '%s' "$found"
}

diagnose() {
  describe_windows "$1"
  local endpoint
  endpoint=$(sed -n 's/.*dsh web: \(http[^ ]*\).*/\1/p' app.log 2>/dev/null | tail -1)
  if [ -n "$endpoint" ] && command -v curl >/dev/null; then
    if curl -fsS --max-time 10 "$endpoint" >/dev/null 2>&1; then
      note "diagnostic: the Host endpoint still answers"
    else
      note "diagnostic: the Host endpoint no longer answers"
    fi
  fi
  sed 's/^/[session] app.log: /' app.log 2>/dev/null | tail -15
}

"$APP_BIN" "${APP_ARGS[@]}" >app.log 2>&1 &
APP_PID=$!
note "application pid=$APP_PID"

wid=$(wait_for_window "$APP_PID" 60)
if [ -z "$wid" ]; then
  fail "no window of at least ${MIN_WINDOW_SIZE}x${MIN_WINDOW_SIZE} appeared within 60s"
  diagnose "$APP_PID"
else
  note "PASS: main window $wid mapped: $(xdotool getwindowname "$wid" 2>/dev/null)"
  xdotool getwindowgeometry "$wid" 2>&1 | sed 's/^/[session] /'
  describe_windows "$APP_PID"
  import -window root "$SHOT_DIR/session-window.png" 2>/dev/null || note "screenshot unavailable"

  # Closing the last window must not end the application (macOS-like behaviour).
  xdotool windowclose "$wid" || fail "sending WM_DELETE_WINDOW failed"
  sleep 5
  if kill -0 "$APP_PID" 2>/dev/null; then
    note "PASS: the application kept running after its last window closed"
  else
    fail "the application exited when its last window closed"
  fi
fi

profile="$DSH_HOME/profiles/desktop/package.json"
profile_bundles() {
  ELECTRON_RUN_AS_NODE=1 "$APP_BIN" --expose-internals -e '
    const manifest = JSON.parse(require("node:fs").readFileSync(process.argv[1], "utf8"))
    process.stdout.write(JSON.stringify(manifest.dsh?.profile?.bundles ?? []))
  ' "$profile"
}
if [ "$PROFILE_EXPECTATION" = "disabled" ]; then
  bundles=$(profile_bundles)
  if [ -f "$profile" ] && [ -e "$DSH_HOME/profiles/desktop/.dsh-scnet.disabled" ] \
    && [[ "$bundles" != *'"dsh-scnet"'* ]]; then
    note "PASS: explicit SCNet disable marker survived profile initialization"
  else
    fail "explicit SCNet disable marker or bundle state was changed"
  fi
elif [ "$PROFILE_EXPECTATION" = "legacy-default" ]; then
  bundles=$(profile_bundles)
  if [ -f "$profile" ] && [ -e "$profile" ] \
    && [[ "$bundles" == *'"dsh-scnet"'* ]] \
    && [ ! -e "$DSH_HOME/profiles/desktop/.dsh-scnet.disabled" ]; then
    note "PASS: untouched legacy Desktop profile migrated to dsh-scnet"
  else
    fail "untouched legacy Desktop profile was not migrated to dsh-scnet"
  fi
elif [ "$PROFILE_EXPECTATION" = "custom" ]; then
  if ELECTRON_RUN_AS_NODE=1 "$APP_BIN" --expose-internals -e '
    const manifest = JSON.parse(require("node:fs").readFileSync(process.argv[1], "utf8"))
    const bundles = manifest.dsh?.profile?.bundles ?? []
    if (bundles.includes("dsh-scnet") || bundles.length !== 1 || bundles[0] !== "@deepseek-ai/dsh-web-app") process.exit(1)
    if (manifest.dsh?.customMarker !== "preserve-me") process.exit(1)
  ' "$profile"; then
    note "PASS: custom Desktop profile was preserved without implicit dsh-scnet insertion"
  else
    fail "custom Desktop profile was changed during initialization"
  fi
elif [ "$PROFILE_EXPECTATION" = "legacy" ]; then
  note "SKIP: legacy published package has no SCNet bundle contract"
elif [ -f "$profile" ] && ELECTRON_RUN_AS_NODE=1 "$APP_BIN" --expose-internals -e '
  const manifest = JSON.parse(require("node:fs").readFileSync(process.argv[1], "utf8"))
  if (!manifest.dsh?.profile?.bundles?.includes("dsh-scnet")) process.exit(1)
' "$profile"; then
  note "PASS: first startup activated dsh-scnet in the isolated Desktop profile"
else
  fail "first startup did not activate dsh-scnet in $profile"
fi
if [ "$PROFILE_EXPECTATION" = "default" ] && [ -e "$DSH_HOME/profiles/desktop/.dsh-scnet.disabled" ]; then
  fail "a new Desktop profile unexpectedly contains the SCNet disabled marker"
else
  if [ "$PROFILE_EXPECTATION" = "disabled" ]; then
    note "PASS: the disabled Desktop profile retains its SCNet disabled marker"
  elif [ "$PROFILE_EXPECTATION" = "legacy-default" ] || [ "$PROFILE_EXPECTATION" = "custom" ]; then
    note "PASS: profile migration mode has no SCNet disabled marker"
  elif [ "$PROFILE_EXPECTATION" = "legacy" ]; then
    note "SKIP: legacy published package has no SCNet disabled-marker contract"
  else
    note "PASS: a new Desktop profile has no SCNet disabled marker"
  fi
fi

# Registration: the package must own the scheme.
handler=$(xdg-mime query default x-scheme-handler/dsh 2>/dev/null || true)
if [ -n "$handler" ] && [ -f "/usr/share/applications/$handler" ]; then
  note "PASS: x-scheme-handler/dsh is registered to $handler"
else
  fail "x-scheme-handler/dsh is not registered (query returned '$handler')"
fi

# Activation on a single close cycle: the window must come back.
activation=''
exec_line=$(grep -m1 '^Exec=' "/usr/share/applications/$handler" 2>/dev/null | cut -d= -f2- || true)
note "desktop entry Exec: ${exec_line:-<none>}"
if [ -n "$exec_line" ]; then
  activation=${exec_line//%u/dsh://open}
  activation=${activation//%U/dsh://open}
  activation=${activation//%f/}
  activation=${activation//%F/}
fi

if [ -n "$handler" ] && command -v gio >/dev/null \
  && gio launch "/usr/share/applications/$handler" 'dsh://open' >gio-launch.log 2>&1; then
  note "PASS: gio launch handed dsh://open to $handler"
elif [ -n "$activation" ]; then
  note "gio launch unavailable; running the entry's command line: $activation"
  ( eval "$activation" ) >activation.log 2>&1 &
  sleep 10
fi

restored=$(wait_for_window "$APP_PID" 30)
kill -0 "$APP_PID" 2>/dev/null || fail "the owner died during dsh:// activation"
if [ -n "$restored" ]; then
  note "PASS: the dsh:// activation brought the window back ($restored)"
  import -window root "$SHOT_DIR/session-deeplink.png" 2>/dev/null || true
else
  fail "no window after the dsh:// activation"
  if [ -f activation.log ]; then
    note "activation command output: $(tr '\n' ' ' <activation.log | head -c 160)"
  fi
  diagnose "$APP_PID"
fi

# A plain later launch must be routed to the owner by the single-instance lock and restore a window.
# Xvfb does not reliably model this path; real-host sessions are authoritative. CI may skip only
# this assertion by setting SKIP_HEADLESS_RELAUNCH_CHECK=1.
if [ "${SKIP_HEADLESS_RELAUNCH_CHECK:-0}" = "1" ]; then
  note "SKIP: plain relaunch assertion is covered on a real desktop session"
else
current=$(main_window "$APP_PID")
if [ -n "$current" ]; then
  xdotool windowclose "$current" || fail "sending WM_DELETE_WINDOW failed before the relaunch check"
  sleep 3
fi
"$APP_BIN" "${APP_ARGS[@]}" >second-launch.log 2>&1 &
SECOND_PID=$!
sleep 8
if kill -0 "$SECOND_PID" 2>/dev/null; then
  fail "the second launch stayed alive instead of exiting on the instance lock"
  kill "$SECOND_PID" 2>/dev/null
else
  note "PASS: the second launch exited, so the running instance owns the lock"
fi
kill -0 "$APP_PID" 2>/dev/null || fail "the owning process died during the second launch"

restored2=$(wait_for_window "$APP_PID" 30)
if [ -n "$restored2" ]; then
  note "PASS: the window returned after the plain second launch ($restored2)"
  import -window root "$SHOT_DIR/session-second-launch.png" 2>/dev/null || true
else
  fail "no window after the plain second launch; patches/0014 should have restored it"
  diagnose "$APP_PID"
fi
fi
import -window root "$SHOT_DIR/session-relaunch.png" 2>/dev/null || true

if [ "$FAILED" -eq 0 ]; then
  echo "SESSION RESULT: PASS"
else
  echo "SESSION RESULT: FAIL"
fi
exit "$FAILED"

#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# start-desktop.sh
#
# Runs every time the Codespace starts (see postStartCommand in
# devcontainer.json). It does three things:
#
#   1. starts a virtual X screen with TigerVNC      (display :1, port 5901)
#   2. starts the XFCE desktop session on it
#   3. serves that screen to the browser with noVNC (port 6080)
#
# Safe to run more than once: anything already running is left alone.
# Logs: /tmp/desktop/xvnc.log, xfce.log, novnc.log
# ---------------------------------------------------------------------------
set -u

DISPLAY_NUM=":1"          # X display
DISP_INT="1"              # same display without the colon
VNC_PORT="5901"           # raw VNC port, inside the container only
WEB_PORT="6080"           # noVNC port, the one Codespaces forwards
GEOMETRY="1600x900"
DEPTH="24"
NOVNC_WEB="/usr/share/novnc"
LOG_DIR="/tmp/desktop"

mkdir -p "${LOG_DIR}"
log() { printf '[desktop] %s\n' "$*"; }

# --- small probes ----------------------------------------------------------
x_socket() { [ -S "/tmp/.X11-unix/X${DISP_INT}" ]; }

# Does the X server on ${DISPLAY_NUM} actually answer?
x_alive() {
  if command -v xset >/dev/null 2>&1; then
    timeout 5 xset -display "${DISPLAY_NUM}" q >/dev/null 2>&1
  else
    x_socket
  fi
}

# Is anything listening on a local TCP port?
port_open() {
  (exec 3<>"/dev/tcp/127.0.0.1/$1") >/dev/null 2>&1
}

# --- 0. Which TigerVNC server binary does this Ubuntu have? ----------------
# Ubuntu 24.04 ships it as "Xtigervnc"; older setups call it "Xvnc".
if command -v Xtigervnc >/dev/null 2>&1; then
  XVNC_BIN="Xtigervnc"
elif command -v Xvnc >/dev/null 2>&1; then
  XVNC_BIN="Xvnc"
else
  log "ERROR: no TigerVNC server found (looked for Xtigervnc and Xvnc)."
  log "       Run: sudo apt-get install -y tigervnc-standalone-server"
  exit 0
fi

start_x() {
  setsid nohup "${XVNC_BIN}" "${DISPLAY_NUM}" \
    -geometry "${GEOMETRY}" \
    -depth "${DEPTH}" \
    -rfbport "${VNC_PORT}" \
    -SecurityTypes None \
    -AlwaysShared \
    "$@" \
    > "${LOG_DIR}/xvnc.log" 2>&1 < /dev/null &
}

wait_for_x() {
  for _ in $(seq 1 20); do          # 20 x 0.5s = 10 seconds max
    x_socket && return 0
    sleep 0.5
  done
  return 1
}

# --- 1. Virtual X screen ---------------------------------------------------
if x_socket && x_alive; then
  log "X screen ${DISPLAY_NUM} is already running"
else
  log "starting ${XVNC_BIN} on ${DISPLAY_NUM} (${GEOMETRY}, ${DEPTH}-bit)"

  # X needs this directory to exist and be world-writable.
  mkdir -p /tmp/.X11-unix
  chmod 1777 /tmp/.X11-unix 2>/dev/null || true

  # A socket or lock left over from an earlier run would block the server.
  rm -f "/tmp/.X11-unix/X${DISP_INT}" "/tmp/.X${DISP_INT}-lock"

  # Listen on 127.0.0.1 only: the browser reaches it through websockify.
  start_x -localhost=1

  if ! wait_for_x; then
    # Some TigerVNC builds do not like the -localhost=1 form; retry without it.
    log "retrying the X server with default options"
    rm -f "/tmp/.X11-unix/X${DISP_INT}" "/tmp/.X${DISP_INT}-lock"
    start_x
    if ! wait_for_x; then
      log "ERROR: the X server did not start. Last lines of ${LOG_DIR}/xvnc.log:"
      tail -n 15 "${LOG_DIR}/xvnc.log" 2>/dev/null
      exit 0
    fi
  fi
  log "X screen ${DISPLAY_NUM} is up"
fi
# --- 2. XFCE desktop session ----------------------------------------------
if pgrep -u "$(id -u)" -x "xfce4-session" >/dev/null 2>&1; then
  log "the XFCE session is already running"
elif ! command -v startxfce4 >/dev/null 2>&1; then
  log "ERROR: startxfce4 not found. Run: sudo apt-get install -y xfce4"
else
  log "starting the XFCE session"
  if command -v dbus-launch >/dev/null 2>&1; then
    setsid nohup env DISPLAY="${DISPLAY_NUM}" \
      dbus-launch --exit-with-session startxfce4 \
      > "${LOG_DIR}/xfce.log" 2>&1 < /dev/null &
  else
    setsid nohup env DISPLAY="${DISPLAY_NUM}" \
      dbus-run-session -- startxfce4 \
      > "${LOG_DIR}/xfce.log" 2>&1 < /dev/null &
  fi
  for _ in $(seq 1 20); do          # 20 x 0.5s = 10 seconds max
    pgrep -u "$(id -u)" -x "xfce4-session" >/dev/null 2>&1 && break
    sleep 0.5
  done
  if pgrep -u "$(id -u)" -x "xfce4-session" >/dev/null 2>&1; then
    log "the XFCE session is up"
  else
    log "WARNING: the XFCE session did not start, see ${LOG_DIR}/xfce.log"
  fi
fi

# --- 3. noVNC web server ---------------------------------------------------
if port_open "${WEB_PORT}"; then
  log "noVNC is already listening on port ${WEB_PORT}"
else
  log "starting noVNC on port ${WEB_PORT}"
  if command -v websockify >/dev/null 2>&1; then
    WS=(websockify)
  elif python3 -c 'import websockify' >/dev/null 2>&1; then
    WS=(python3 -m websockify)
  else
    log "ERROR: websockify not found. Run: sudo apt-get install -y python3-websockify"
    exit 0
  fi
  setsid nohup "${WS[@]}" --web="${NOVNC_WEB}" "${WEB_PORT}" "localhost:${VNC_PORT}" \
    > "${LOG_DIR}/novnc.log" 2>&1 < /dev/null &
  for _ in $(seq 1 20); do          # 20 x 0.5s = 10 seconds max
    port_open "${WEB_PORT}" && break
    sleep 0.5
  done
fi

# --- 4. Report -------------------------------------------------------------
if x_alive && port_open "${WEB_PORT}"; then
  log "desktop ready: open the forwarded port ${WEB_PORT} in the browser"
  exit 0
fi

log "WARNING: something did not start. Check these logs:"
log "  ${LOG_DIR}/xvnc.log   ${LOG_DIR}/xfce.log   ${LOG_DIR}/novnc.log"
exit 0

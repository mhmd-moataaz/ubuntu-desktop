# ---------------------------------------------------------------------------
# Ubuntu 24.04 LTS desktop in the browser, for GitHub Codespaces.
#   XFCE desktop  +  TigerVNC (virtual X screen)  +  noVNC on port 6080
# ---------------------------------------------------------------------------
FROM mcr.microsoft.com/devcontainers/base:ubuntu-24.04

# The base image ships a non-root "vscode" user; build as root.
# devcontainer.json sets remoteUser = vscode, so the terminal and the
# startup script still run as "vscode".
USER root

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ENV DEBIAN_FRONTEND=noninteractive

# --- 1. Make sure the "universe" component is enabled ----------------------
# XFCE, TigerVNC and noVNC all live in "universe" on Ubuntu 24.04.
RUN if [ -f /etc/apt/sources.list.d/ubuntu.sources ]; then \
      sed -i 's/^Components: .*/Components: main restricted universe multiverse/' \
        /etc/apt/sources.list.d/ubuntu.sources; \
    fi

# --- 2. Virtual X server + XFCE desktop + noVNC ----------------------------
# Notes for Ubuntu 24.04 (noble):
#   * the TigerVNC server binary is called "Xtigervnc" (Xtigervnc package)
#   * the websockify program comes from "python3-websockify"
#   * the noVNC web app is installed in /usr/share/novnc
RUN apt-get update && apt-get install -y \
      tigervnc-standalone-server \
      tigervnc-common \
      novnc \
      python3-websockify \
      xfce4 \
      xfce4-terminal \
      xfce4-taskmanager \
      xfce4-whiskermenu-plugin \
      mousepad \
      dbus-x11 \
      x11-xserver-utils \
      xdg-utils \
      desktop-file-utils \
      fonts-dejavu-core \
      fonts-noto-color-emoji \
      libgl1-mesa-dri \
      mesa-utils \
      procps \
      net-tools \
      wget \
      ca-certificates \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# --- 3. Firefox as a real .deb --------------------------------------------
# Ubuntu's own "firefox" package is only a stub that installs a snap, and
# snaps cannot run inside a container. Mozilla publishes a normal .deb, so
# we add Mozilla's official APT repository and block the Ubuntu stub.
RUN if install -d -m 0755 /etc/apt/keyrings \
       && wget -q https://packages.mozilla.org/apt/repo-signing-key.gpg \
            -O /etc/apt/keyrings/packages.mozilla.org.asc \
       && echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
            > /etc/apt/sources.list.d/mozilla.list \
       && printf '%s\n' \
            'Package: *' \
            'Pin: origin packages.mozilla.org' \
            'Pin-Priority: 1000' \
            '' \
            'Package: firefox' \
            'Pin: release o=Ubuntu' \
            'Pin-Priority: -1' \
            > /etc/apt/preferences.d/mozilla \
       && apt-get update \
       && apt-get install -y firefox; then \
      echo "Firefox installed from Mozilla's repository"; \
    else \
      echo "Mozilla repository unavailable - falling back to Epiphany"; \
      apt-get update && apt-get install -y epiphany-browser; \
    fi \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# --- 4. One small fix: give noVNC an index page ----------------------------
# The package ships vnc.html but no index.html, so opening the forwarded
# address "/" would give a directory listing. This page opens the desktop
# directly and auto-connects.
RUN printf '%s\n' \
      '<!doctype html>' \
      '<meta charset="utf-8">' \
      '<title>Ubuntu Desktop</title>' \
      '<meta http-equiv="refresh" content="0; url=vnc.html?autoconnect=true&resize=scale&reconnect=true&reconnect_delay=2000">' \
      > /usr/share/novnc/index.html

# Everything at runtime runs as "vscode" (see remoteUser in devcontainer.json).

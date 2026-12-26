#!/usr/bin/env bash
# Rebuild + relaunch do-it-bro in one step.
#
# Usage:
#   ./run.sh            → installs to /Applications and launches (default)
#   DOITBRO_INSTALL=none ./run.sh   → runs straight from build/ (no /Applications copy)
set -euo pipefail
cd "$(dirname "$0")"

APP="build/do-it-bro.app"
INSTALL_DIR="${DOITBRO_INSTALL:-/Applications}"

# 1. Quit any running instance (menu-bar icon disappears)
pkill -x do-it-bro 2>/dev/null || true

# 2. Rebuild
./build-app.sh

# 3. Replace + relaunch
if [ "${INSTALL_DIR}" = "none" ]; then
  open "$APP"
else
  rm -rf "${INSTALL_DIR}/do-it-bro.app"
  cp -R "$APP" "${INSTALL_DIR}/do-it-bro.app"
  open "${INSTALL_DIR}/do-it-bro.app"
fi

echo "🐂 do-it-bro relaunched — check your menu bar"

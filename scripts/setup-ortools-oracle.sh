#!/bin/sh
# Provision a dedicated Python virtual environment containing Google OR-Tools
# for `bin/rune-external ortoolsconf` Tier 1 differential verification
# (docs/plans/math/or-tools.md, D11 & P0.M6).
set -eu

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
VENV_DIR="${ORTOOLS_VENV_DIR:-$DATA_HOME/rune-oracles/ortools-venv}"
PYTHON_BIN="${PYTHON_BIN:-python3}"

if [ -x "$VENV_DIR/bin/python" ] && "$VENV_DIR/bin/python" -c "import ortools" >/dev/null 2>&1; then
  VER=$("$VENV_DIR/bin/python" -c "import ortools; print(ortools.__version__)")
  echo "ortools oracle venv already ready at $VENV_DIR (ortools $VER)"
  exit 0
fi

mkdir -p "$(dirname "$VENV_DIR")"
echo "Creating Python virtual environment at $VENV_DIR ..."
"$PYTHON_BIN" -m venv "$VENV_DIR"
"$VENV_DIR/bin/python" -m pip install --upgrade pip >/dev/null
echo "Installing Google OR-Tools into $VENV_DIR ..."
"$VENV_DIR/bin/python" -m pip install --upgrade ortools
VER=$("$VENV_DIR/bin/python" -c "import ortools; print(ortools.__version__)")
echo "Installed ortools $VER in $VENV_DIR"
echo "Usage: ORTOOLS_PYTHON=\"$VENV_DIR/bin/python\" bin/rune-external ortoolsconf --oracle-check"

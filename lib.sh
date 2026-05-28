#!/usr/bin/env bash
# =============================================================================
# lib.sh — shared utilities for sync scripts
# Source this file; do not execute directly.
# =============================================================================

# Ensure MAMP MySQL is running, starting it if necessary.
# Requires: MYSQL_BIN, LOCAL_DB_HOST, LOCAL_DB_PORT, LOCAL_DB_USER, LOCAL_DB_PASS
ensure_mamp_mysql() {
  local timeout=90
  local elapsed=0

  # Resolve the actual mysql binary: honour MYSQL_BIN from .env if it exists,
  # otherwise search common MAMP locations (mysql80 → mysql57 → system mysql).
  if [[ ! -x "$MYSQL_BIN" ]]; then
    MYSQL_BIN=$(ls \
      /Applications/MAMP/Library/bin/mysql80/bin/mysql \
      /Applications/MAMP/Library/bin/mysql57/bin/mysql \
      /Applications/MAMP/Library/bin/mysql \
      2>/dev/null | head -1 || true)
    if [[ -z "$MYSQL_BIN" ]]; then
      MYSQL_BIN=$(command -v mysql 2>/dev/null || true)
    fi
    if [[ -z "$MYSQL_BIN" ]]; then
      echo "✗ No mysql binary found. Set MYSQL_BIN in .env or install MAMP."
      exit 1
    fi
    echo "  Auto-detected mysql: $MYSQL_BIN"
  fi

  _mysql_ready() {
    "$MYSQL_BIN" \
      -h "$LOCAL_DB_HOST" \
      -P "$LOCAL_DB_PORT" \
      -u "$LOCAL_DB_USER" \
      -p"$LOCAL_DB_PASS" \
      -e "SELECT 1;" &>/dev/null
  }

  if _mysql_ready; then
    echo "  ✓ MAMP MySQL already running."
    return 0
  fi

  echo "  MAMP MySQL not responding — attempting to start..."

  # Prefer the headless MySQL-only start script (faster, no GUI required)
  if [[ -x "/Applications/MAMP/bin/startMysql.sh" ]]; then
    echo "  Running /Applications/MAMP/bin/startMysql.sh ..."
    /Applications/MAMP/bin/startMysql.sh &>/dev/null &
  else
    # Fall back to opening the MAMP GUI — it will start MySQL on launch
    echo "  Opening MAMP app (GUI) ..."
    open -a "MAMP" 2>/dev/null || {
      echo "  ✗ Cannot open MAMP. Is it installed at /Applications/MAMP?"
      exit 1
    }
  fi

  echo -n "  Waiting for MySQL on ${LOCAL_DB_HOST}:${LOCAL_DB_PORT} "
  while [[ $elapsed -lt $timeout ]]; do
    sleep 3
    elapsed=$((elapsed + 3))
    echo -n "."
    if _mysql_ready; then
      echo ""
      echo "  ✓ MAMP MySQL is ready (${elapsed}s)."
      return 0
    fi
  done

  echo ""
  echo "✗ MySQL did not become available after ${timeout}s."
  echo "  Start MAMP manually, verify port ${LOCAL_DB_PORT} is correct, then re-run."
  exit 1
}

#!/usr/bin/env bash
# =============================================================================
# sync_all.sh
# Full local refresh: files from OVH + DB from Dropbox backup + localise
# Run with: ./sync_all.sh [--skip-files] [--skip-db]
# =============================================================================

set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SKIP_FILES=false
SKIP_DB=false

for arg in "$@"; do
  case $arg in
    --skip-files) SKIP_FILES=true ;;
    --skip-db)    SKIP_DB=true ;;
  esac
done

echo "============================================"
echo " borborigmi.org — local sync"
echo "============================================"
echo ""

if [ "$SKIP_FILES" = false ]; then
  bash "$SCRIPT_DIR/01_sync_files.sh"
  echo ""
else
  echo "⏭  Skipping file sync (--skip-files)"
  echo ""
fi

if [ "$SKIP_DB" = false ]; then
  bash "$SCRIPT_DIR/02_import_db.sh"
  echo ""
else
  echo "⏭  Skipping DB import (--skip-db)"
  echo ""
fi

bash "$SCRIPT_DIR/03_localise.sh"

echo ""
echo "============================================"
echo " ✓ All done. Open MAMP and visit:"
source "$SCRIPT_DIR/.env"
echo "   $LOCAL_URL"
echo "============================================"

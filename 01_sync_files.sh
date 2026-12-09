#!/usr/bin/env bash
# =============================================================================
# 01_sync_files.sh
# Mirror wp-content from OVH to local via lftp
# =============================================================================

set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/.env"

echo "▶ Syncing wp-content from OVH..."
echo "  Remote : $FTP_HOST:$FTP_REMOTE_PATH"
echo "  Local  : $LOCAL_WP_CONTENT"
echo ""

# Check lftp is available
if ! command -v lftp &>/dev/null; then
  echo "✗ lftp not found. Install with: brew install lftp"
  exit 1
fi

mkdir -p "$LOCAL_WP_CONTENT"

# Log in from inside the command stream (stdin), not as lftp arguments:
# arguments are visible to every process on the machine via `ps`.
lftp <<EOF
set ssl:verify-certificate no
set ftp:passive-mode yes
set ftp:use-mdtm yes
set ftp:use-size yes
set ftp:use-stat yes
open -u "$FTP_USER","$FTP_PASS" "$FTP_HOST"
mirror \
  --use-cache \
  --delete \
  --verbose=1 \
  --exclude-glob cache/ \
  --exclude-glob boost-cache/ \
  --exclude-glob ql-cache/ \
  --exclude-glob upgrade/ \
  --exclude-glob upgrade-temp-backup/ \
  --exclude-glob uploads/backwpup/ \
  --exclude-glob "uploads/backwpup-*/" \
  "$FTP_REMOTE_PATH" "$LOCAL_WP_CONTENT"
bye
EOF

echo ""
echo "✓ wp-content synced."

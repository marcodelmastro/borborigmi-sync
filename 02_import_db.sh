#!/usr/bin/env bash
# =============================================================================
# 02_import_db.sh
# Find the latest BackWPup tar.gz in Dropbox, extract the SQL dump,
# drop and recreate the local DB, and import it.
# =============================================================================

set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/.env"
source "$SCRIPT_DIR/lib.sh"

# ---------------------------------------------------------------------------
# 0. Ensure MAMP MySQL is running
# ---------------------------------------------------------------------------
echo "▶ Checking MAMP MySQL..."
ensure_mamp_mysql
echo ""

# ---------------------------------------------------------------------------
# 1. Find the latest backup
# ---------------------------------------------------------------------------
echo "▶ Looking for latest backup in $DROPBOX_BACKUP_DIR ..."

LATEST_BACKUP=$(ls -t "$DROPBOX_BACKUP_DIR"/*.tar.gz 2>/dev/null | head -1)
if [[ -z "$LATEST_BACKUP" ]]; then
  echo "✗ No .tar.gz backup found in $DROPBOX_BACKUP_DIR"
  echo "  Run BackWPup on production and sync Dropbox, then retry."
  exit 1
fi
echo "  Using: $(basename "$LATEST_BACKUP")"

# ---------------------------------------------------------------------------
# 2. Extract the SQL file (BSD tar-safe: two-pass approach)
# ---------------------------------------------------------------------------
WORK_DIR=$(mktemp -d)
trap "rm -rf '$WORK_DIR'" EXIT

echo "▶ Locating SQL file inside archive..."
# List archive contents, find the .sql entry (BSD tar doesn't support --wildcards)
SQL_ENTRY=$(tar -tzf "$LATEST_BACKUP" | grep '\.sql$' | head -1 || true)

if [[ -z "$SQL_ENTRY" ]]; then
  echo "✗ No .sql file found inside $(basename "$LATEST_BACKUP")"
  exit 1
fi
echo "  Found: $SQL_ENTRY"

echo "▶ Extracting SQL..."
tar -xzf "$LATEST_BACKUP" -C "$WORK_DIR" "$SQL_ENTRY"

SQL_FILE="$WORK_DIR/$SQL_ENTRY"
if [[ ! -f "$SQL_FILE" ]]; then
  # Some archives store paths differently — fall back to find
  SQL_FILE=$(find "$WORK_DIR" -name "*.sql" | head -1)
fi

if [[ -z "$SQL_FILE" || ! -f "$SQL_FILE" ]]; then
  echo "✗ Could not locate extracted SQL file under $WORK_DIR"
  exit 1
fi
echo "  Extracted: $(basename "$SQL_FILE")  ($(du -h "$SQL_FILE" | cut -f1))"

# ---------------------------------------------------------------------------
# 3. Drop and recreate local database
# ---------------------------------------------------------------------------
echo ""
echo "▶ Recreating local database '$LOCAL_DB_NAME'..."
"$MYSQL_BIN" \
  -h "$LOCAL_DB_HOST" \
  -P "$LOCAL_DB_PORT" \
  -u "$LOCAL_DB_USER" \
  -p"$LOCAL_DB_PASS" \
  -e "DROP DATABASE IF EXISTS \`$LOCAL_DB_NAME\`;
      CREATE DATABASE \`$LOCAL_DB_NAME\`
        CHARACTER SET utf8mb4
        COLLATE utf8mb4_unicode_ci;"
echo "  ✓ Database recreated."

# ---------------------------------------------------------------------------
# 4. Import the dump
# ---------------------------------------------------------------------------
echo "▶ Importing SQL dump (this may take a minute)..."
"$MYSQL_BIN" \
  -h "$LOCAL_DB_HOST" \
  -P "$LOCAL_DB_PORT" \
  -u "$LOCAL_DB_USER" \
  -p"$LOCAL_DB_PASS" \
  "$LOCAL_DB_NAME" < "$SQL_FILE"

echo "✓ Database imported."

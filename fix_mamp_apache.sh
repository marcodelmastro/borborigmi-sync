#!/usr/bin/env bash
# =============================================================================
# fix_mamp_apache.sh
# Ensures MAMP Apache is configured correctly for WordPress pretty permalinks:
#   - Finds MAMP's httpd.conf (free or Pro)
#   - Enables mod_rewrite
#   - Sets AllowOverride All for the Sites document root
#   - Restarts Apache
#
# Run once after installing MAMP, or whenever permalinks 404.
# Safe to run multiple times (idempotent).
# =============================================================================

set -euo pipefail

SITES_DIR="$HOME/Sites"

# ---------------------------------------------------------------------------
# 1. Locate httpd.conf
# ---------------------------------------------------------------------------
HTTPD_CONF=""

# MAMP free — standard location
if [[ -f "/Applications/MAMP/conf/apache/httpd.conf" ]]; then
  HTTPD_CONF="/Applications/MAMP/conf/apache/httpd.conf"
fi

# MAMP Pro — generated config
if [[ -z "$HTTPD_CONF" ]]; then
  MAMP_PRO_CONF="/Library/Application Support/appsolute/MAMP PRO/conf/httpd.conf"
  if [[ -f "$MAMP_PRO_CONF" ]]; then
    HTTPD_CONF="$MAMP_PRO_CONF"
  fi
fi

# Broader search fallback
if [[ -z "$HTTPD_CONF" ]]; then
  HTTPD_CONF=$(find /Applications/MAMP -name "httpd.conf" 2>/dev/null | head -1 || true)
fi

if [[ -z "$HTTPD_CONF" ]]; then
  echo "✗ Could not find MAMP's httpd.conf."
  echo "  Manually locate it and set AllowOverride All for: $SITES_DIR"
  exit 1
fi

echo "▶ Found httpd.conf: $HTTPD_CONF"

# Back it up before touching it
BACKUP="${HTTPD_CONF}.bak-$(date +%Y%m%d%H%M%S)"
cp "$HTTPD_CONF" "$BACKUP"
echo "  Backed up → $BACKUP"

# ---------------------------------------------------------------------------
# 2. Enable mod_rewrite (uncomment LoadModule line if commented out)
# ---------------------------------------------------------------------------
if grep -q "#.*LoadModule rewrite_module" "$HTTPD_CONF"; then
  sed -i '' 's/#\(.*LoadModule rewrite_module.*\)/\1/' "$HTTPD_CONF"
  echo "✓ mod_rewrite enabled."
else
  echo "  mod_rewrite already enabled (or not present — OK)."
fi

# ---------------------------------------------------------------------------
# 3. Ensure AllowOverride All for the Sites directory
#
#    Strategy:
#    a) If a <Directory "$SITES_DIR"> block exists, set AllowOverride All in it.
#    b) If no such block exists, append one at the end of the file.
# ---------------------------------------------------------------------------

# Check if a Directory block for Sites already exists
if grep -q "Directory.*${SITES_DIR}" "$HTTPD_CONF" 2>/dev/null; then

  # Does it already have AllowOverride All?
  # Use Python for reliable multi-line context-aware replacement
  python3 - "$HTTPD_CONF" "$SITES_DIR" <<'PYEOF'
import sys, re

conf_path = sys.argv[1]
sites_dir = sys.argv[2]

with open(conf_path, 'r') as f:
    content = f.read()

# Find the Directory block for Sites and replace AllowOverride inside it
pattern = re.compile(
    r'(<Directory\s+"?' + re.escape(sites_dir) + r'"?\s*>.*?</Directory>)',
    re.DOTALL | re.IGNORECASE
)

def fix_block(m):
    block = m.group(1)
    if re.search(r'AllowOverride\s+All', block, re.IGNORECASE):
        return block  # already correct
    # Replace any AllowOverride line with AllowOverride All
    block = re.sub(r'AllowOverride\s+\S+', 'AllowOverride All', block)
    if 'AllowOverride' not in block:
        # No AllowOverride at all — inject before </Directory>
        block = block.replace('</Directory>', '    AllowOverride All\n</Directory>')
    return block

new_content = pattern.sub(fix_block, content)

with open(conf_path, 'w') as f:
    f.write(new_content)

print("  AllowOverride All set in existing Directory block.")
PYEOF

else
  # No Directory block for Sites — append one
  cat >> "$HTTPD_CONF" <<APACHE

# Added by fix_mamp_apache.sh — needed for WordPress pretty permalinks
<Directory "${SITES_DIR}">
    Options Indexes FollowSymLinks MultiViews
    AllowOverride All
    Order allow,deny
    Allow from all
</Directory>
APACHE
  echo "✓ Added Directory block for ${SITES_DIR} with AllowOverride All."
fi

echo "✓ httpd.conf updated."
echo ""

# ---------------------------------------------------------------------------
# 4. Restart MAMP Apache
# ---------------------------------------------------------------------------
echo "▶ Restarting MAMP Apache..."

RESTART_DONE=false

# Headless restart script (MAMP free)
if [[ -x "/Applications/MAMP/bin/stopApache.sh" && -x "/Applications/MAMP/bin/startApache.sh" ]]; then
  /Applications/MAMP/bin/stopApache.sh 2>/dev/null || true
  sleep 1
  /Applications/MAMP/bin/startApache.sh 2>/dev/null || true
  RESTART_DONE=true
fi

# AppleScript-based restart via MAMP GUI (fallback)
if [[ "$RESTART_DONE" == false ]]; then
  osascript <<'APPLESCRIPT' 2>/dev/null && RESTART_DONE=true || true
tell application "MAMP"
  quit
end tell
delay 2
tell application "MAMP"
  activate
end tell
delay 3
APPLESCRIPT
fi

if [[ "$RESTART_DONE" == true ]]; then
  echo "✓ Apache restarted."
else
  echo "⚠ Could not restart Apache automatically."
  echo "  Please restart it manually from the MAMP GUI (Stop → Start)."
fi

echo ""
echo "✓ Done. Now:"
echo "  1. Go to http://localhost:8888/borborigmi.org/wordpress/wp-admin/options-permalink.php"
echo "  2. Click Save Changes (no need to change anything)"
echo "  3. Pretty permalinks should work."

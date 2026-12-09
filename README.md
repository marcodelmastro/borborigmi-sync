# borborigmi.org — local sync scripts

Refresh your local MAMP copy of a WordPress site from production in one command.
Works with any OVH (or cPanel/shared) host + BackWPup + Dropbox backup workflow.

## First-time setup

1. **Clone the repo** into your local site root:
   ```bash
   git clone https://github.com/YOUR_USERNAME/YOUR_REPO.git ~/Sites/your-site/sync-local
   ```

2. **Create your `.env`** from the example:
   ```bash
   cp sync-local/.env.example sync-local/.env
   ```
   Then edit `.env` and fill in your real credentials. It is gitignored and will never be committed.

3. **Install lftp** if you don't have it:
   ```bash
   brew install lftp
   ```

4. **Make scripts executable** (only needed once):
   ```bash
   chmod +x sync-local/*.sh
   ```

MAMP can be stopped — the scripts will start MySQL automatically if it isn't running.

## Usage

Run from the site root (`~/Sites/your-site/`):

### Full sync — files + DB + localise
```bash
./sync-local/sync_all.sh
```

### DB + localise only (skip the file sync — much faster for content-only refreshes)
```bash
./sync-local/sync_all.sh --skip-files
```

### Files only
```bash
./sync-local/sync_all.sh --skip-db
```

### Run steps individually
```bash
./sync-local/01_sync_files.sh   # Mirror wp-content from OVH via lftp
./sync-local/02_import_db.sh    # Import latest BackWPup dump from Dropbox
./sync-local/03_localise.sh     # Swap URLs + deploy local wp-config + deactivate plugins
```

The first file sync transfers everything to build a local baseline; subsequent runs are incremental (changed files only).

## What each script does

| Script | What it does |
|---|---|
| `01_sync_files.sh` | Mirrors `wp-content` from production via lftp, skipping cache directories and BackWPup archives |
| `02_import_db.sh` | Finds the newest `.tar.gz` in Dropbox, extracts the SQL dump (BSD-tar safe), drops and recreates the local DB, imports |
| `03_localise.sh` | Generates `wp-config.php` on the fly (DB creds from `.env`, secret keys extracted at runtime from the production backup — never stored in git), swaps all URLs to localhost, deactivates server-only plugins via a serialisation-safe PHP helper, clears transients |
| `sync_all.sh` | Orchestrates all three with optional `--skip-files` / `--skip-db` flags |
| `lib.sh` | Shared helper — `ensure_mamp_mysql()` starts MAMP MySQL if not already running |
| `deactivate_plugins.php` | PHP helper called by `03_localise.sh` — safely unserialises `active_plugins`, removes target plugins, reserialises |

## Pretty permalinks (one-time setup per machine)

After the very first sync on a new machine, post/category URLs will return 404 until two manual steps are done. These are one-time and only needed once per machine.

**Step 1 — Allow `.htaccess` overrides in MAMP (once per machine)**

`03_localise.sh` attempts this automatically. If it succeeds you'll see:

```
✓ AllowOverride All set in existing Directory block.
✓ Apache restarted.
```

If the script can't find or patch `httpd.conf`, run the standalone helper instead:

```bash
./sync-local/fix_mamp_apache.sh
```

If that also fails, manually open `/Applications/MAMP/conf/apache/httpd.conf`, find the `<Directory "/Users/YOUR_USER/Sites">` block, and change `AllowOverride None` to `AllowOverride All`. Then restart Apache from the MAMP GUI.

**Step 2 — Regenerate permalink rules in WP admin (once after each fresh DB import)**

Go to:
```
http://localhost:8888/borborigmi.org/wordpress/wp-admin/options-permalink.php
```
Log in and click **Save Changes** without changing anything. This rewrites the mod_rewrite rules for the local URL structure. Post and category links will work immediately after.

## Plugins deactivated locally

Controlled by `PLUGINS_TO_DEACTIVATE` in `.env`. `03_localise.sh` deactivates these on every sync so they never interfere with the local environment:

| Plugin folder | Reason |
|---|---|
| `wp-super-cache` | Cache files are environment-specific; cleared locally anyway |
| `really-simple-ssl` | Forces HTTPS redirects, breaks localhost |
| `jetpack` | Makes external API calls; not useful locally |
| `jetpack-boost` | Depends on Jetpack; its static CSS endpoint returns 503 locally |
| `wordfence` | Security scanning not needed locally |
| `wordfence-login-security` | Enforces 2FA on login — redundant and disruptive locally (note: this is a *separate* plugin from `wordfence` with its own folder name) |

To re-enable any plugin, just activate it in the local WP admin. It will be deactivated again on the next sync run.

## Credentials and security

- All secrets live in `.env` — copy from `.env.example`, fill in, never commit
- `.gitignore` already excludes `.env`
- `wp-config.php` on the local copy is overwritten by `03_localise.sh`; the first run backs it up as `wp-config.php.prod-backup`

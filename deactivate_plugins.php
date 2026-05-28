<?php
/**
 * deactivate_plugins.php
 *
 * Safely deactivates plugins in the WordPress DB by properly handling
 * PHP-serialized option values.  Called by 03_localise.sh.
 *
 * Usage:
 *   php deactivate_plugins.php <host> <port> <user> <pass> <db> <prefix> <wp-content-path> <plugin1> [plugin2 ...]
 */

if ( $argc < 9 ) {
    fwrite( STDERR, "Usage: php deactivate_plugins.php <host> <port> <user> <pass> <db> <prefix> <wp-content-path> <plugin-slug>...\n" );
    exit( 1 );
}

$db_host    = $argv[1];
$db_port    = (int) $argv[2];
$db_user    = $argv[3];
$db_pass    = $argv[4];
$db_name    = $argv[5];
$prefix     = $argv[6];
$wpcontent  = rtrim( $argv[7], '/' );
$slugs      = array_slice( $argv, 8 );

// Resolve each slug to its actual main plugin file.
$files_to_remove = [];
foreach ( $slugs as $slug ) {
    $plugin_dir = "$wpcontent/plugins/$slug";
    $found      = false;

    if ( is_dir( $plugin_dir ) ) {
        foreach ( glob( "$plugin_dir/*.php" ) ?: [] as $file ) {
            $head = file_get_contents( $file, false, null, 0, 2048 );
            if ( $head !== false && stripos( $head, 'Plugin Name:' ) !== false ) {
                $files_to_remove[] = $slug . '/' . basename( $file );
                echo "  Mapped: $slug  →  $slug/" . basename( $file ) . "\n";
                $found = true;
                break;
            }
        }
    }

    if ( ! $found ) {
        // Fallback: assume <slug>/<slug>.php
        $files_to_remove[] = "$slug/$slug.php";
        echo "  Mapped (fallback): $slug  →  $slug/$slug.php\n";
    }
}

// Connect.
try {
    $dsn = "mysql:host=$db_host;port=$db_port;dbname=$db_name;charset=utf8mb4";
    $pdo = new PDO( $dsn, $db_user, $db_pass, [
        PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
    ] );
} catch ( PDOException $e ) {
    fwrite( STDERR, "DB connection failed: " . $e->getMessage() . "\n" );
    exit( 1 );
}

// Read current active_plugins.
$stmt = $pdo->query( "SELECT option_value FROM `{$prefix}options` WHERE option_name = 'active_plugins' LIMIT 1" );
$row  = $stmt->fetch();

if ( ! $row ) {
    echo "  active_plugins option not found — nothing to do.\n";
    exit( 0 );
}

$active = @unserialize( $row['option_value'] );
if ( ! is_array( $active ) ) {
    fwrite( STDERR, "Could not unserialize active_plugins value.\n" );
    exit( 1 );
}

$before  = count( $active );
$active  = array_values( array_filter( $active, function ( $p ) use ( $files_to_remove ) {
    return ! in_array( $p, $files_to_remove, true );
} ) );
$after   = count( $active );
$removed = $before - $after;

$serialized = serialize( $active );

$stmt = $pdo->prepare( "UPDATE `{$prefix}options` SET option_value = ? WHERE option_name = 'active_plugins'" );
$stmt->execute( [ $serialized ] );

echo "  Deactivated $removed plugin(s)  ($before active → $after active)\n";
exit( 0 );

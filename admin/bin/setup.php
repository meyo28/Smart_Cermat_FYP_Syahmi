<?php
declare(strict_types=1);

/**
 * One-time (and safe to repeat) installer for the SmartCermat admin.
 *
 *   php admin/bin/setup.php
 *
 * Options (all optional):
 *   --db-root-user=root   --db-root-pass=      MySQL account that may create databases
 *   --db-host=127.0.0.1   --db-port=3306       --db-name=smartcermat_admin
 *   --admin-user=admin    --admin-pass=...     first admin (a strong password is made up if omitted)
 *   --reset-password                           set --admin-pass on an existing admin
 *   --gemini-key=...                           Google AI Studio key for the AI proxy
 *   --no-seed                                  skip the starter articles
 *   --force-config                             overwrite config/config.local.php
 */

if (PHP_SAPI !== 'cli') {
    exit("Run this from the command line.\n");
}

$root = dirname(__DIR__);
require_once $root . '/inc/defaults.php';
require_once $root . '/inc/validate.php';

// ---- arguments ---------------------------------------------------------------
$opt = [];
foreach (array_slice($argv, 1) as $arg) {
    if (preg_match('/^--([a-z-]+)(?:=(.*))?$/', $arg, $m)) {
        $opt[$m[1]] = $m[2] ?? '1';
    }
}
$get = fn(string $k, string $d = '') => $opt[$k] ?? $d;

$dbHost = $get('db-host', '127.0.0.1');
$dbPort = (int)$get('db-port', '3306');
$dbName = $get('db-name', 'smartcermat_admin');
if (!preg_match('/^[A-Za-z0-9_]{1,64}$/', $dbName)) {
    exit("Database name may only contain letters, numbers and underscores.\n");
}

function say(string $line = ''): void { echo $line . "\n"; }
function random_password(int $len = 16): string
{
    $chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';
    $out = '';
    for ($i = 0; $i < $len; $i++) {
        $out .= $chars[random_int(0, strlen($chars) - 1)];
    }
    return $out;
}

// ---- 1. connect as an account that can create things -----------------------
try {
    $pdo = new PDO("mysql:host=$dbHost;port=$dbPort;charset=utf8mb4", $get('db-root-user', 'root'), $get('db-root-pass', ''), [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
    ]);
} catch (PDOException $e) {
    exit("Could not connect to MySQL: " . $e->getMessage() . "\nIs MySQL running? (XAMPP Control Panel -> MySQL -> Start)\n");
}

// ---- 2. database -------------------------------------------------------------
$pdo->exec("CREATE DATABASE IF NOT EXISTS `$dbName` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci");
$pdo->exec("USE `$dbName`");
say("Database '$dbName' ready.");

// ---- 3. config + a limited database user ---------------------------------------
$configFile = $root . '/config/config.local.php';
$existing = is_file($configFile) ? (require $configFile) : null;
$keepConfig = $existing !== null && !isset($opt['force-config']);

if ($keepConfig) {
    $cfg = $existing;
    if (isset($opt['gemini-key'])) {
        $cfg['gemini_api_key'] = $opt['gemini-key'];
    }
    say('Keeping the existing config/config.local.php.');
} else {
    $appUser = 'smartcermat';
    $appPass = random_password(24);
    foreach (['localhost', '127.0.0.1'] as $host) {
        $u = $pdo->quote($appUser);
        $h = $pdo->quote($host);
        $p = $pdo->quote($appPass);
        $pdo->exec("CREATE USER IF NOT EXISTS $u@$h IDENTIFIED BY $p");
        $pdo->exec("ALTER USER $u@$h IDENTIFIED BY $p");
        // The website only needs to read and write rows, not change the structure.
        $pdo->exec("GRANT SELECT, INSERT, UPDATE, DELETE ON `$dbName`.* TO $u@$h");
    }
    $pdo->exec('FLUSH PRIVILEGES');
    $cfg = [
        'db' => ['host' => $dbHost, 'port' => $dbPort, 'name' => $dbName, 'user' => $appUser, 'pass' => $appPass],
        'install_salt'    => bin2hex(random_bytes(16)),
        'gemini_api_key'  => $get('gemini-key', ''),
        'gemini_base_url' => '',
        'timezone'        => 'Asia/Kuala_Lumpur',
    ];
    say("Created database user '$appUser' (read/write on '$dbName' only).");
}

// ---- 4. tables -------------------------------------------------------------------
$sql = file_get_contents($root . '/sql/schema.sql');
$sql = preg_replace('/^\s*--.*$/m', '', $sql);
foreach (array_filter(array_map('trim', preg_split('/;\s*[\r\n]+/', $sql))) as $statement) {
    $pdo->exec($statement);
}
say('Tables ready.');

// ---- 5. settings -------------------------------------------------------------------
$now = gmdate('Y-m-d H:i:s');
$have = array_column($pdo->query('SELECT name FROM settings')->fetchAll(), 'name');
$ins = $pdo->prepare('INSERT INTO settings (name, value, updated_at) VALUES (?, ?, ?)');
foreach (default_settings() as $name => $value) {
    if (in_array($name, $have, true)) {
        continue;
    }
    if ($name === 'app_token') {
        $value = bin2hex(random_bytes(16));
    }
    $ins->execute([$name, $value, $now]);
}
$appToken = $pdo->query("SELECT value FROM settings WHERE name = 'app_token'")->fetchColumn();
say('Settings ready.');

// ---- 6. first admin -----------------------------------------------------------------
$adminUser = $get('admin-user', 'admin');
if (!valid_username($adminUser)) {
    exit("Admin username: 3-50 letters, numbers, dots, dashes or underscores.\n");
}
$st = $pdo->prepare('SELECT id FROM admins WHERE username = ?');
$st->execute([$adminUser]);
$adminId = $st->fetchColumn();
$printedPassword = null;

if ($adminId === false) {
    $pw = $get('admin-pass', '');
    if ($pw === '') {
        $pw = random_password(16);
        $printedPassword = $pw;
    }
    if ($problems = password_problems($pw)) {
        exit('Admin password is too weak: ' . implode(' ', $problems) . "\n");
    }
    $pdo->prepare('INSERT INTO admins (username, display_name, password_hash, active, created_at) VALUES (?, ?, ?, 1, ?)')
        ->execute([$adminUser, 'Administrator', password_hash($pw, PASSWORD_DEFAULT), $now]);
    say("Created admin '$adminUser'.");
} elseif (isset($opt['reset-password'])) {
    $pw = $get('admin-pass', '');
    if ($pw === '') {
        $pw = random_password(16);
        $printedPassword = $pw;
    }
    if ($problems = password_problems($pw)) {
        exit('Admin password is too weak: ' . implode(' ', $problems) . "\n");
    }
    $pdo->prepare('UPDATE admins SET password_hash = ?, active = 1 WHERE id = ?')
        ->execute([password_hash($pw, PASSWORD_DEFAULT), $adminId]);
    say("Reset the password for '$adminUser'.");
} else {
    say("Admin '$adminUser' already exists (use --reset-password to set a new password).");
}

// ---- 7. starter articles --------------------------------------------------------------
if (!isset($opt['no-seed']) && (int)$pdo->query('SELECT COUNT(*) FROM articles')->fetchColumn() === 0) {
    $articles = require $root . '/sql/seed_articles.php';
    $ia = $pdo->prepare(
        'INSERT INTO articles (title, summary, body, category, language, status, sort_order, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'
    );
    foreach ($articles as $a) {
        $ia->execute([$a['title'], $a['summary'], $a['body'], $a['category'], $a['language'], 'published', $a['sort_order'], $now, $now]);
    }
    say('Added ' . count($articles) . ' starter articles.');
}

// ---- 8. write the config file last, so a failed run does not leave a half set-up one --
if (!$keepConfig || isset($opt['gemini-key'])) {
    file_put_contents($configFile, "<?php\n// Created by bin/setup.php. Do not commit: it holds secrets.\nreturn " . var_export($cfg, true) . ";\n");
    say('Wrote config/config.local.php.');
}

say();
say('================ SmartCermat admin is ready ================');
say('Open:        http://localhost/FYP1/admin/');
say("Username:    $adminUser");
if ($printedPassword !== null) {
    say("Password:    $printedPassword      <- shown once; change it after signing in");
}
say("App token:   $appToken");
say('Gemini key:  ' . (($cfg['gemini_api_key'] ?? '') !== '' ? 'set' : 'NOT SET (add it to config/config.local.php to turn on the AI proxy)'));
say('=============================================================');

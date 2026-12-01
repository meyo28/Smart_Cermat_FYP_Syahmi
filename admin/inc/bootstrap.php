<?php
declare(strict_types=1);

/**
 * Loaded first by every page and API endpoint: configuration, database,
 * settings, and small helpers.
 */

define('ADMIN_ROOT', dirname(__DIR__));
require_once __DIR__ . '/defaults.php';

// Never show PHP errors to visitors (they leak paths and queries); log them.
ini_set('display_errors', '0');
ini_set('log_errors', '1');
error_reporting(E_ALL);

set_exception_handler(function (Throwable $e): void {
    error_log('SmartCermat admin: ' . $e::class . ': ' . $e->getMessage() . ' at ' . $e->getFile() . ':' . $e->getLine());
    if (!headers_sent()) {
        http_response_code(500);
        header(defined('IS_API') ? 'Content-Type: application/json; charset=utf-8' : 'Content-Type: text/plain; charset=utf-8');
    }
    echo defined('IS_API') ? json_encode(['error' => 'server_error']) : "Something went wrong. Please try again.\n";
});

/** A value from config/config.local.php (or the whole array if $key is null). */
function config(?string $key = null, $default = null)
{
    static $cfg = null;
    if ($cfg === null) {
        $file = ADMIN_ROOT . '/config/config.local.php';
        if (!is_file($file)) {
            http_response_code(500);
            header('Content-Type: text/plain; charset=utf-8');
            echo "Not set up yet. Run: php admin/bin/setup.php\n";
            exit;
        }
        $cfg = require $file;
        // Development-only override used by the automated tests; ignored for
        // any request that does not come from this same machine.
        $test = ADMIN_ROOT . '/config/config.test.php';
        if (is_file($test)) {
            $override = require $test;
            // Only from this computer, unless the file itself says otherwise (used
            // to try the app from the Android emulator).
            if (!empty($override['_any_ip']) || in_array($_SERVER['REMOTE_ADDR'] ?? '', ['127.0.0.1', '::1'], true)) {
                unset($override['_any_ip']);
                $cfg = array_replace_recursive($cfg, $override);
            }
        }
        date_default_timezone_set($cfg['timezone'] ?? 'Asia/Kuala_Lumpur');
    }
    return $key === null ? $cfg : ($cfg[$key] ?? $default);
}

function db(): PDO
{
    static $pdo = null;
    if ($pdo instanceof PDO) {
        return $pdo;
    }
    $c = config('db');
    $dsn = sprintf('mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4', $c['host'], $c['port'], $c['name']);
    $pdo = new PDO($dsn, $c['user'], $c['pass'], [
        PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES   => false,
    ]);
    $pdo->exec("SET time_zone = '+00:00'");
    return $pdo;
}

// ---- small helpers ---------------------------------------------------------

/** Escape text for HTML. Use on everything that came from a user or the database. */
function e($value): string
{
    return htmlspecialchars((string)$value, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

function now_utc(): string
{
    return gmdate('Y-m-d H:i:s');
}

/** Turn a UTC database time into local time for display. */
function local_dt(?string $utc, string $format = 'd M Y, H:i'): string
{
    if ($utc === null || $utc === '') {
        return '';
    }
    try {
        $d = new DateTimeImmutable($utc, new DateTimeZone('UTC'));
        return $d->setTimezone(new DateTimeZone(date_default_timezone_get()))->format($format);
    } catch (Throwable) {
        return $utc;
    }
}

/** Turn a local "YYYY-MM-DDTHH:MM" (from a form) into a UTC database time. */
function local_input_to_utc(string $input): ?string
{
    $input = trim($input);
    if ($input === '') {
        return null;
    }
    try {
        $d = new DateTimeImmutable($input, new DateTimeZone(date_default_timezone_get()));
        return $d->setTimezone(new DateTimeZone('UTC'))->format('Y-m-d H:i:s');
    } catch (Throwable) {
        return null;
    }
}

/** A UTC database time as a value for <input type="datetime-local">. */
function utc_to_local_input(?string $utc): string
{
    return $utc ? local_dt($utc, 'Y-m-d\TH:i') : '';
}

/** The address the request came from. Proxy headers are deliberately not trusted. */
function client_ip(): string
{
    return (string)($_SERVER['REMOTE_ADDR'] ?? '');
}

function json_out(array $data, int $status = 200): never
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

// ---- settings --------------------------------------------------------------

function get_setting(string $name): string
{
    static $cache = null;
    if ($cache === null) {
        $cache = default_settings();
        foreach (db()->query('SELECT name, value FROM settings') as $row) {
            $cache[$row['name']] = $row['value'];
        }
    }
    return (string)($cache[$name] ?? '');
}

/** A setting stored as JSON, decoded; $fallback if it is missing or damaged. */
function get_setting_json(string $name, $fallback = null)
{
    $decoded = json_decode(get_setting($name), true);
    return $decoded === null ? $fallback : $decoded;
}

function set_setting(string $name, string $value): void
{
    $st = db()->prepare(
        'INSERT INTO settings (name, value, updated_at) VALUES (?, ?, ?)
         ON DUPLICATE KEY UPDATE value = VALUES(value), updated_at = VALUES(updated_at)'
    );
    $st->execute([$name, $value, now_utc()]);
}

/** Is the AI proxy usable right now? [bool, reason] */
function ai_status(): array
{
    if (get_setting('ai_enabled') !== '1') {
        return [false, 'switched_off'];
    }
    if ((string)config('gemini_api_key', '') === '') {
        return [false, 'no_key'];
    }
    return [true, 'ok'];
}

// ---- audit log -------------------------------------------------------------

function audit(string $action, string $detail = '', ?array $admin = null): void
{
    $admin ??= $GLOBALS['ADMIN'] ?? null;
    $st = db()->prepare(
        'INSERT INTO audit_log (admin_id, admin_name, action, detail, ip, created_at) VALUES (?, ?, ?, ?, ?, ?)'
    );
    $st->execute([
        $admin['id'] ?? null,
        $admin['username'] ?? '',
        $action,
        mb_substr($detail, 0, 255),
        client_ip(),
        now_utc(),
    ]);
}

/** Hash of an app install id, so it can be stored and compared without keeping the id. */
function install_hash(string $installId): string
{
    return hash('sha256', (string)config('install_salt', '') . '|' . $installId);
}

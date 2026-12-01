<?php
declare(strict_types=1);

/**
 * Admin sign-in: sessions, CSRF protection, login throttling and flash messages.
 * Only the admin pages load this; the app's API does not use sessions.
 */
require_once __DIR__ . '/bootstrap.php';

const SESSION_IDLE_SECONDS = 1800; // signed out after 30 quiet minutes
const MIN_PASSWORD_LENGTH  = 10;

function start_admin_session(): void
{
    if (session_status() === PHP_SESSION_ACTIVE) {
        return;
    }
    $secure = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
    // Scope the cookie to this folder so other apps on localhost never get it.
    $path = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/')), '/') . '/';
    session_name('SCADMIN');
    session_set_cookie_params([
        'lifetime' => 0,
        'path'     => $path,
        'secure'   => $secure,
        'httponly' => true,
        'samesite' => 'Lax',
    ]);
    session_start();
}

// ---- CSRF ------------------------------------------------------------------

function csrf_token(): string
{
    start_admin_session();
    if (empty($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf'];
}

function csrf_field(): string
{
    return '<input type="hidden" name="_csrf" value="' . e(csrf_token()) . '">';
}

/** Stops the request unless a POST carries this session's CSRF token. */
function csrf_verify(): void
{
    start_admin_session();
    $sent = (string)($_POST['_csrf'] ?? '');
    $have = (string)($_SESSION['csrf'] ?? '');
    if ($have === '' || !hash_equals($have, $sent)) {
        http_response_code(400);
        header('Content-Type: text/plain; charset=utf-8');
        echo "Your session expired or the form was not valid. Go back, reload the page and try again.\n";
        exit;
    }
}

function require_post(): void
{
    if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
        http_response_code(405);
        header('Allow: POST');
        exit('Method not allowed');
    }
    csrf_verify();
}

// ---- flash messages (shown once after a redirect) -------------------------

function flash(string $type, string $message): void
{
    start_admin_session();
    $_SESSION['flash'][] = ['type' => $type, 'message' => $message];
}

function take_flashes(): array
{
    start_admin_session();
    $f = $_SESSION['flash'] ?? [];
    unset($_SESSION['flash']);
    return $f;
}

function redirect(string $to): never
{
    header('Location: ' . $to);
    exit;
}

// ---- who is signed in ------------------------------------------------------

/** The signed-in admin (a row from `admins`), or null. */
function current_admin(): ?array
{
    start_admin_session();
    $id = $_SESSION['admin_id'] ?? null;
    if (!$id) {
        return null;
    }
    if (time() - (int)($_SESSION['last_seen'] ?? 0) > SESSION_IDLE_SECONDS) {
        sign_out();
        return null;
    }
    $st = db()->prepare('SELECT id, username, display_name, active FROM admins WHERE id = ?');
    $st->execute([$id]);
    $row = $st->fetch();
    if (!$row || !(int)$row['active']) {
        sign_out();
        return null;
    }
    $_SESSION['last_seen'] = time();
    return $row;
}

/** Call at the top of every admin page. Sets $GLOBALS['ADMIN']. */
function require_admin(): array
{
    $admin = current_admin();
    if ($admin === null) {
        redirect('login.php');
    }
    $GLOBALS['ADMIN'] = $admin;
    return $admin;
}

function sign_out(): void
{
    start_admin_session();
    $_SESSION = [];
    if (ini_get('session.use_cookies')) {
        $p = session_get_cookie_params();
        setcookie(session_name(), '', ['expires' => time() - 3600, 'path' => $p['path'], 'secure' => $p['secure'], 'httponly' => true, 'samesite' => 'Lax']);
    }
    session_destroy();
}

// ---- login with throttling -------------------------------------------------

/** Too many recent failures from this address or for this username? */
function login_blocked(string $username, string $ip): bool
{
    $st = db()->prepare(
        'SELECT
           SUM(ip = ?)       AS by_ip,
           SUM(username = ?) AS by_user
         FROM login_attempts
         WHERE success = 0 AND created_at > (UTC_TIMESTAMP() - INTERVAL 15 MINUTE)'
    );
    $st->execute([$ip, $username]);
    $r = $st->fetch();
    return (int)($r['by_ip'] ?? 0) >= 5 || (int)($r['by_user'] ?? 0) >= 10;
}

function record_login_attempt(string $username, string $ip, bool $ok): void
{
    $st = db()->prepare('INSERT INTO login_attempts (username, ip, success, created_at) VALUES (?, ?, ?, ?)');
    $st->execute([mb_substr($username, 0, 50), $ip, $ok ? 1 : 0, now_utc()]);
    // Keep the table small.
    db()->exec('DELETE FROM login_attempts WHERE created_at < (UTC_TIMESTAMP() - INTERVAL 7 DAY)');
}

/**
 * Tries to sign in. Returns null on success or a message safe to show.
 * The message is the same for "no such user" and "wrong password".
 */
function attempt_login(string $username, string $password): ?string
{
    $username = trim($username);
    $ip = client_ip();

    if (login_blocked($username, $ip)) {
        return 'Too many failed attempts. Please wait 15 minutes and try again.';
    }

    $st = db()->prepare('SELECT id, username, display_name, password_hash, active FROM admins WHERE username = ?');
    $st->execute([$username]);
    $row = $st->fetch();

    // Always do a hash check, so a missing user takes as long as a wrong password.
    static $dummy = '$2y$10$usesomesillystringfore7hnbRJHxXVLeakoG8K30oukPsA.ztMG';
    $ok = password_verify($password, $row['password_hash'] ?? $dummy) && $row && (int)$row['active'] === 1;

    record_login_attempt($username, $ip, $ok);
    if (!$ok) {
        return 'Wrong username or password.';
    }

    session_regenerate_id(true);
    $_SESSION['admin_id'] = (int)$row['id'];
    $_SESSION['last_seen'] = time();
    unset($_SESSION['csrf']);

    if (password_needs_rehash($row['password_hash'], PASSWORD_DEFAULT)) {
        $up = db()->prepare('UPDATE admins SET password_hash = ? WHERE id = ?');
        $up->execute([password_hash($password, PASSWORD_DEFAULT), $row['id']]);
    }
    db()->prepare('UPDATE admins SET last_login = ? WHERE id = ?')->execute([now_utc(), $row['id']]);
    audit('login', 'Signed in', $row);
    return null;
}

<?php
declare(strict_types=1);

/**
 * Shared by everything under api/. The app talks to these endpoints; there are
 * no cookies or sessions here, only a shared app token.
 */
define('IS_API', true);
require_once __DIR__ . '/bootstrap.php';

function api_fail(int $status, string $error, string $message = ''): never
{
    json_out(['ok' => false, 'error' => $error, 'message' => $message], $status);
}

function api_require_method(string $method): void
{
    if (($_SERVER['REQUEST_METHOD'] ?? '') !== $method) {
        header('Allow: ' . $method);
        api_fail(405, 'method_not_allowed');
    }
}

/** Only apps that know the shared token may call the API. */
function api_require_token(): void
{
    $sent = (string)($_SERVER['HTTP_X_APP_TOKEN'] ?? '');
    $want = get_setting('app_token');
    if ($want === '' || !hash_equals($want, $sent)) {
        api_fail(401, 'unauthorized', 'Missing or wrong app token.');
    }
}

/** The random id the app made for itself (not an account, not a person). */
function api_install_id(): string
{
    $id = (string)($_SERVER['HTTP_X_INSTALL_ID'] ?? '');
    if (!preg_match('/^[A-Za-z0-9-]{16,64}$/', $id)) {
        api_fail(400, 'bad_install_id', 'Missing or invalid X-Install-Id.');
    }
    return $id;
}

/** The JSON body of the request as an array, or a 400 error. */
function api_json_body(int $maxBytes = 65536): array
{
    $len = (int)($_SERVER['CONTENT_LENGTH'] ?? 0);
    if ($len > $maxBytes) {
        api_fail(413, 'too_large');
    }
    $raw = file_get_contents('php://input', false, null, 0, $maxBytes + 1);
    if ($raw === false || strlen($raw) > $maxBytes) {
        api_fail(413, 'too_large');
    }
    $data = json_decode($raw, true);
    if (!is_array($data)) {
        api_fail(400, 'bad_json', 'The request body must be a JSON object.');
    }
    return $data;
}

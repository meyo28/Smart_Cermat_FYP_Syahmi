<?php
declare(strict_types=1);

/**
 * POST /api/gemini.php?model=<model name>
 *
 * Forwards a Gemini generateContent request, adding the API key that only this
 * server knows. The request and the answer pass straight through: this file
 * does NOT save what users typed or what the AI replied. It records only
 * numbers (when, which task, which model, status, time, token counts) so the
 * admin can see usage and set limits.
 *
 * Headers: X-App-Token, X-Install-Id, X-Task (chat | quick_entry | scan_receipt)
 */
require_once __DIR__ . '/../inc/api.php';

const MAX_BODY_BYTES = 12 * 1024 * 1024; // a receipt photo, base64-encoded

api_require_method('POST');
api_require_token();
$hash = install_hash(api_install_id());

// Is the AI on, and is there a key?
[$ready, $reason] = ai_status();
if (!$ready) {
    api_fail(503, $reason === 'switched_off' ? 'ai_disabled' : 'ai_not_configured',
        $reason === 'switched_off' ? 'The AI feature is switched off right now.' : 'The AI feature is not set up on the server.');
}

// Only models the admin allowed.
$model = (string)($_GET['model'] ?? '');
$allowed = get_setting_json('ai_models', []);
if (!is_array($allowed) || !in_array($model, $allowed, true)) {
    api_fail(400, 'model_not_allowed', 'That model is not available.');
}

$task = (string)($_SERVER['HTTP_X_TASK'] ?? '');
if (!preg_match('/^[a-z_]{1,20}$/', $task)) {
    $task = 'other';
}

// Read the request (size-limited), and check it looks like a Gemini request.
$len = (int)($_SERVER['CONTENT_LENGTH'] ?? 0);
if ($len <= 0) {
    api_fail(400, 'empty_body');
}
if ($len > MAX_BODY_BYTES) {
    api_fail(413, 'too_large');
}
$body = file_get_contents('php://input', false, null, 0, MAX_BODY_BYTES + 1);
if ($body === false || strlen($body) > MAX_BODY_BYTES) {
    api_fail(413, 'too_large');
}
$parsed = json_decode($body, true);
if (!is_array($parsed) || !isset($parsed['contents']) || !is_array($parsed['contents'])) {
    api_fail(400, 'bad_request', 'Not a Gemini request.');
}
unset($parsed); // the content is never looked at again

/** Writes one usage row. Numbers only. */
function log_usage(string $hash, string $task, string $model, int $status, int $ms, ?int $in, ?int $out): void
{
    db()->prepare(
        'INSERT INTO ai_usage (created_at, install_hash, task, model, status, latency_ms, prompt_tokens, output_tokens)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    )->execute([now_utc(), $hash, $task, $model, $status, $ms, $in, $out]);
}

// Limits. Requests refused by a limit are logged but do not count toward it.
$hourly = max(1, (int)get_setting('ai_hourly_limit'));
$daily  = max(1, (int)get_setting('ai_daily_limit'));
$st = db()->prepare(
    "SELECT
        SUM(install_hash = ? AND created_at > (UTC_TIMESTAMP() - INTERVAL 1 HOUR)) AS mine,
        COUNT(*) AS everyone
       FROM ai_usage
      WHERE status <> 429 AND created_at > (UTC_TIMESTAMP() - INTERVAL 1 DAY)"
);
$st->execute([$hash]);
$n = $st->fetch();
if ((int)($n['mine'] ?? 0) >= $hourly) {
    log_usage($hash, $task, $model, 429, 0, null, null);
    header('Retry-After: 600');
    api_fail(429, 'rate_limited', 'You have used a lot of AI requests this hour. Please try again a little later.');
}
if ((int)($n['everyone'] ?? 0) >= $daily) {
    log_usage($hash, $task, $model, 429, 0, null, null);
    header('Retry-After: 3600');
    api_fail(429, 'daily_limit', 'The AI feature has reached its daily limit. Please try again tomorrow.');
}

// Forward to Gemini.
$base = rtrim((string)(config('gemini_base_url') ?: 'https://generativelanguage.googleapis.com/v1beta/models'), '/');
$url  = $base . '/' . rawurlencode($model) . ':generateContent';

$ch = curl_init($url);
curl_setopt_array($ch, [
    CURLOPT_POST           => true,
    CURLOPT_POSTFIELDS     => $body,
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_CONNECTTIMEOUT => 10,
    CURLOPT_TIMEOUT        => 55,
    CURLOPT_HTTPHEADER     => [
        'Content-Type: application/json',
        'x-goog-api-key: ' . config('gemini_api_key'),
    ],
]);
$started = microtime(true);
$response = curl_exec($ch);
$status = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
$failed = $response === false;
if ($failed) {
    error_log('Gemini proxy: curl error: ' . curl_error($ch));
}
curl_close($ch);
$ms = (int)round((microtime(true) - $started) * 1000);

if ($failed) {
    log_usage($hash, $task, $model, 502, $ms, null, null);
    api_fail(502, 'upstream_unreachable', 'Could not reach the AI service.');
}

// Token counts (numbers only) from a successful answer.
$tokensIn = $tokensOut = null;
if ($status === 200) {
    $meta = json_decode($response, true)['usageMetadata'] ?? null;
    if (is_array($meta)) {
        $tokensIn  = isset($meta['promptTokenCount']) ? (int)$meta['promptTokenCount'] : null;
        $tokensOut = isset($meta['candidatesTokenCount']) ? (int)$meta['candidatesTokenCount'] : null;
    }
}
log_usage($hash, $task, $model, $status, $ms, $tokensIn, $tokensOut);

// Pass the answer straight back, exactly as Gemini sent it.
http_response_code($status);
header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
echo $response;

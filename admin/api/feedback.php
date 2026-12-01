<?php
declare(strict_types=1);

/**
 * POST /api/feedback.php   {"message": "...", "category": "bug|idea|other",
 *                           "rating": 1-5 (optional), "app_version": "1.0.0"}
 * Needs X-App-Token and X-Install-Id.
 */
require_once __DIR__ . '/../inc/api.php';

api_require_method('POST');
api_require_token();
$hash = install_hash(api_install_id());
$in = api_json_body(8192);

$message = trim((string)($in['message'] ?? ''));
$len = mb_strlen($message);
if ($len < 5 || $len > 2000) {
    api_fail(422, 'bad_message', 'Write between 5 and 2000 characters.');
}
$category = (string)($in['category'] ?? 'other');
if (!in_array($category, FEEDBACK_CATEGORIES, true)) {
    $category = 'other';
}
$rating = $in['rating'] ?? null;
if ($rating !== null) {
    if (!is_int($rating) || $rating < 1 || $rating > 5) {
        api_fail(422, 'bad_rating', 'Rating must be a whole number from 1 to 5.');
    }
}
$version = mb_substr(trim((string)($in['app_version'] ?? '')), 0, 20);

// Keep spam and mistakes in check: 5 per install and 300 in total per day.
$st = db()->prepare('SELECT SUM(install_hash = ?) AS mine, COUNT(*) AS everyone FROM feedback WHERE created_at > (UTC_TIMESTAMP() - INTERVAL 1 DAY)');
$st->execute([$hash]);
$n = $st->fetch();
if ((int)($n['mine'] ?? 0) >= 5 || (int)($n['everyone'] ?? 0) >= 300) {
    api_fail(429, 'rate_limited', 'Too many messages today. Please try again tomorrow.');
}

db()->prepare(
    'INSERT INTO feedback (install_hash, category, message, rating, app_version, created_at) VALUES (?, ?, ?, ?, ?, ?)'
)->execute([$hash, $category, $message, $rating, $version, now_utc()]);

json_out(['ok' => true], 201);

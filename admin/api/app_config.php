<?php
declare(strict_types=1);

/**
 * GET /api/app_config.php
 * What the app should currently use: AI on/off, loan warning rules, loan plan
 * types, and any announcement to show on the Home screen.
 */
require_once __DIR__ . '/../inc/api.php';

api_require_method('GET');
api_require_token();

$thresholds = get_setting_json('loan_thresholds', ['watch' => 0.20, 'high' => 0.35, 'bnpl_count' => 3]);
$providers  = get_setting_json('loan_providers', []);
[$aiReady, $aiReason] = ai_status();

$st = db()->prepare(
    "SELECT id, title, message, level
       FROM announcements
      WHERE active = 1
        AND (starts_at IS NULL OR starts_at <= UTC_TIMESTAMP())
        AND (ends_at   IS NULL OR ends_at   >= UTC_TIMESTAMP())
      ORDER BY id DESC
      LIMIT 3"
);
$st->execute();
$announcements = array_map(
    fn($r) => ['id' => (int)$r['id'], 'title' => $r['title'], 'message' => $r['message'], 'level' => $r['level']],
    $st->fetchAll()
);

json_out([
    'ok'              => true,
    'server_time'     => gmdate('Y-m-d\TH:i:s\Z'),
    'ai_enabled'      => $aiReady,
    'ai_reason'       => $aiReason,
    'ai_models'       => array_values((array)get_setting_json('ai_models', [])),
    'loan_thresholds' => $thresholds,
    'loan_providers'  => $providers,
    'announcements'   => $announcements,
]);

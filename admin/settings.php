<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
require_once __DIR__ . '/inc/validate.php';
$admin = require_admin();

$problems = ['ai' => [], 'loans' => []];

// ---- saving ---------------------------------------------------------------------
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    require_post();
    $action = (string)($_POST['action'] ?? '');

    if ($action === 'ai') {
        $hourly = $_POST['ai_hourly_limit'] ?? '';
        $daily  = $_POST['ai_daily_limit'] ?? '';
        $models = array_values(array_filter(array_map('trim', preg_split('/[\r\n,]+/', (string)($_POST['ai_models'] ?? '')))));

        if (!ctype_digit((string)$hourly) || (int)$hourly < 1 || (int)$hourly > 1000) {
            $problems['ai'][] = 'The hourly limit must be a whole number from 1 to 1000.';
        }
        if (!ctype_digit((string)$daily) || (int)$daily < 1 || (int)$daily > 100000) {
            $problems['ai'][] = 'The daily limit must be a whole number from 1 to 100000.';
        }
        if (count($models) < 1 || count($models) > 6) {
            $problems['ai'][] = 'List between 1 and 6 model names.';
        }
        foreach ($models as $m) {
            if (!preg_match('/^[A-Za-z0-9][A-Za-z0-9._-]{2,59}$/', $m)) {
                $problems['ai'][] = "\"$m\" does not look like a model name.";
            }
        }
        if (!$problems['ai']) {
            set_setting('ai_enabled', !empty($_POST['ai_enabled']) ? '1' : '0');
            set_setting('ai_hourly_limit', (string)(int)$hourly);
            set_setting('ai_daily_limit', (string)(int)$daily);
            set_setting('ai_models', json_encode($models));
            audit('settings_ai', 'AI ' . (!empty($_POST['ai_enabled']) ? 'on' : 'off') . ", $hourly/hour, $daily/day");
            flash('ok', 'AI settings saved.');
            redirect('settings.php');
        }
    }

    if ($action === 'loans') {
        // Shares are typed as percentages (20 = 20%).
        $watch = is_numeric($_POST['watch'] ?? null) ? (float)$_POST['watch'] / 100 : null;
        $high  = is_numeric($_POST['high'] ?? null) ? (float)$_POST['high'] / 100 : null;
        [$thresholds, $p1] = clean_loan_thresholds($watch, $high, $_POST['bnpl_count'] ?? '');

        $rows = [];
        foreach ((array)($_POST['providers'] ?? []) as $r) {
            if (is_array($r)) {
                $rows[] = ['name' => $r['name'] ?? '', 'bnpl' => !empty($r['bnpl']), 'installments' => $r['installments'] ?? ''];
            }
        }
        [$providers, $p2] = clean_loan_providers($rows);
        $problems['loans'] = array_merge($p1, $p2);

        if (!$problems['loans']) {
            set_setting('loan_thresholds', json_encode($thresholds));
            set_setting('loan_providers', json_encode($providers));
            audit('settings_loans', 'Warnings ' . round($thresholds['watch'] * 100) . '/' . round($thresholds['high'] * 100) . '%, ' . count($providers) . ' plan types');
            flash('ok', 'Loan settings saved. Apps pick them up the next time they refresh.');
            redirect('settings.php');
        }
    }

    if ($action === 'rotate_token') {
        set_setting('app_token', bin2hex(random_bytes(16)));
        audit('app_token_rotate', 'New app token');
        flash('info', 'New app token created. Rebuild the app with it (APP_TOKEN); apps using the old one stop working.');
        redirect('settings.php');
    }
}

// ---- current values (or what was just typed, if it had problems) ------------------
$aiEnabled = isset($_POST['action']) && $_POST['action'] === 'ai' && $problems['ai']
    ? !empty($_POST['ai_enabled']) : get_setting('ai_enabled') === '1';
$hourly = $_POST['ai_hourly_limit'] ?? get_setting('ai_hourly_limit');
$daily  = $_POST['ai_daily_limit'] ?? get_setting('ai_daily_limit');
$modelsText = $_POST['ai_models'] ?? implode("\n", (array)get_setting_json('ai_models', []));

$th = get_setting_json('loan_thresholds', ['watch' => 0.2, 'high' => 0.35, 'bnpl_count' => 3]);
$watchPct = $_POST['watch'] ?? (string)round($th['watch'] * 100, 1);
$highPct  = $_POST['high'] ?? (string)round($th['high'] * 100, 1);
$bnplCount = $_POST['bnpl_count'] ?? (string)$th['bnpl_count'];
$providers = isset($rows) && $problems['loans'] ? $rows : (array)get_setting_json('loan_providers', []);

$token = get_setting('app_token');
$maskedToken = substr($token, 0, 4) . str_repeat('•', max(0, strlen($token) - 8)) . substr($token, -4);
[$aiReady, $aiReason] = ai_status();
$hasKey = (string)config('gemini_api_key', '') !== '';

/** One row of the plan-type list. $i is only a unique form index. */
function provider_row($i, string $name, bool $bnpl, $installments): string
{
    return '<div class="provider-row">'
        . '<input type="text" name="providers[' . e((string)$i) . '][name]" value="' . e($name) . '" maxlength="30" placeholder="Name" aria-label="Plan name">'
        . '<input type="number" name="providers[' . e((string)$i) . '][installments]" value="' . e((string)$installments) . '" min="1" max="360" aria-label="Usual number of payments">'
        . '<label class="check"><input type="checkbox" name="providers[' . e((string)$i) . '][bnpl]" value="1"' . ($bnpl ? ' checked' : '') . '> BNPL</label>'
        . '<button class="btn ghost small" type="button" data-remove-row>Remove</button></div>';
}

page_header('App settings', 'settings');
?>
<form method="post" class="card">
  <?= csrf_field() ?><input type="hidden" name="action" value="ai">
  <h2>AI assistant</h2>
  <p class="sub">The app's AI features (Speak or Type, Scan Receipt, AI Coach) go through this server, so you can switch them off or limit them here.</p>
  <?php if ($problems['ai']): ?><ul class="problems" role="alert"><?php foreach ($problems['ai'] as $p): ?><li><?= e($p) ?></li><?php endforeach; ?></ul><?php endif; ?>
  <p>Status: <?= $aiReady ? badge('Working', 'ok') : badge($aiReason === 'switched_off' ? 'Switched off' : 'No Gemini key set', 'warn') ?>
     <?= $hasKey ? '' : ' <span class="faint">Add <code>gemini_api_key</code> to <code>config/config.local.php</code>.</span>' ?></p>
  <div class="field"><label class="check"><input type="checkbox" name="ai_enabled" value="1" <?= $aiEnabled ? 'checked' : '' ?>> AI features switched on</label>
    <div class="hint">Turn this off to stop all AI use immediately. The app shows a friendly message.</div></div>
  <div class="row">
    <div class="field"><label for="ai_hourly_limit">Requests per person, per hour</label><input type="number" id="ai_hourly_limit" name="ai_hourly_limit" min="1" max="1000" value="<?= e($hourly) ?>"></div>
    <div class="field"><label for="ai_daily_limit">Requests for everyone, per day</label><input type="number" id="ai_daily_limit" name="ai_daily_limit" min="1" max="100000" value="<?= e($daily) ?>"></div>
  </div>
  <div class="field"><label for="ai_models">Allowed models <small>(one per line, tried in this order by the app)</small></label>
    <textarea id="ai_models" name="ai_models" style="min-height:80px"><?= e($modelsText) ?></textarea></div>
  <button class="btn" type="submit">Save AI settings</button>
</form>

<form method="post" class="card">
  <?= csrf_field() ?><input type="hidden" name="action" value="loans">
  <h2>Loans &amp; BNPL rules</h2>
  <p class="sub">Used by the app's Loans tracker for its warnings and for the list of plan types.</p>
  <?php if ($problems['loans']): ?><ul class="problems" role="alert"><?php foreach ($problems['loans'] as $p): ?><li><?= e($p) ?></li><?php endforeach; ?></ul><?php endif; ?>
  <div class="row">
    <div class="field"><label for="watch">"Be careful" above (% of income)</label><input type="number" id="watch" name="watch" step="0.5" min="1" max="99" value="<?= e($watchPct) ?>">
      <div class="hint">Instalments take this share of monthly income or more.</div></div>
    <div class="field"><label for="high">"High" above (% of income)</label><input type="number" id="high" name="high" step="0.5" min="1" max="100" value="<?= e($highPct) ?>">
      <div class="hint">A stronger warning. Must be higher than the first.</div></div>
    <div class="field"><label for="bnpl_count">Warn at this many BNPL plans</label><input type="number" id="bnpl_count" name="bnpl_count" min="1" max="20" value="<?= e($bnplCount) ?>">
      <div class="hint">Plans running at the same time.</div></div>
  </div>

  <div class="field"><span class="label">Plan types</span>
    <div class="hint" style="margin:0 0 8px">Name, usual number of monthly payments, and whether it counts as BNPL.</div>
    <div data-rows>
      <?php foreach ($providers as $i => $p) { echo provider_row($i, (string)($p['name'] ?? ''), !empty($p['bnpl']), $p['installments'] ?? ''); } ?>
    </div>
    <template id="provider-template"><?= provider_row('__i__', '', false, 6) ?></template>
    <button class="btn ghost small" type="button" data-add-row>+ Add a plan type</button></div>
  <button class="btn" type="submit">Save loan rules</button>
</form>

<section class="card">
  <h2>App connection</h2>
  <p class="sub">The app proves it belongs to you by sending this token. Build the app with it using <code>--dart-define=APP_TOKEN=...</code>. Treat it like a password.</p>
  <div class="token-box">
    <code id="token" data-secret="<?= e($token) ?>" data-mask="<?= e($maskedToken) ?>" data-shown="0"><?= e($maskedToken) ?></code>
    <button class="btn ghost small" type="button" data-reveal="#token">Show</button>
    <button class="btn ghost small" type="button" data-copy="#token">Copy</button>
    <form method="post" data-confirm="Make a new token? Apps built with the old one will stop working until they are rebuilt."><?= csrf_field() ?>
      <input type="hidden" name="action" value="rotate_token"><button class="btn danger small" type="submit">Make a new token</button></form>
  </div>
</section>
<?php page_footer();

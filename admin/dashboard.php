<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
require_admin();

$pdo = db();

$art = $pdo->query("SELECT COALESCE(SUM(status='published'),0) AS pub, COALESCE(SUM(status='draft'),0) AS dr FROM articles")->fetch();
$fb  = $pdo->query("SELECT COALESCE(SUM(status='new'),0) AS fresh, COUNT(*) AS total FROM feedback")->fetch();
$ai  = $pdo->query(
    "SELECT COUNT(*) AS total,
            COALESCE(SUM(status = 200),0) AS ok,
            COALESCE(SUM(status = 429),0) AS limited,
            COALESCE(SUM(status NOT IN (200, 429)),0) AS errors,
            ROUND(AVG(CASE WHEN status = 200 THEN latency_ms END)) AS avg_ms,
            COALESCE(SUM(prompt_tokens),0) AS tin,
            COALESCE(SUM(output_tokens),0) AS tout
       FROM ai_usage WHERE created_at > (UTC_TIMESTAMP() - INTERVAL 7 DAY)"
)->fetch();
$activeAnn = (int)$pdo->query(
    "SELECT COUNT(*) FROM announcements
      WHERE active = 1 AND (starts_at IS NULL OR starts_at <= UTC_TIMESTAMP()) AND (ends_at IS NULL OR ends_at >= UTC_TIMESTAMP())"
)->fetchColumn();

// Requests per day for the last 14 days (UTC days), with the failed ones marked.
$days = [];
for ($i = 13; $i >= 0; $i--) {
    $days[gmdate('Y-m-d', time() - $i * 86400)] = ['n' => 0, 'err' => 0];
}
$rows = $pdo->query(
    "SELECT DATE(created_at) AS d, COUNT(*) AS n, SUM(status NOT IN (200, 429)) AS err
       FROM ai_usage WHERE created_at > (UTC_TIMESTAMP() - INTERVAL 14 DAY) GROUP BY DATE(created_at)"
)->fetchAll();
foreach ($rows as $r) {
    if (isset($days[$r['d']])) {
        $days[$r['d']] = ['n' => (int)$r['n'], 'err' => (int)$r['err']];
    }
}
$maxDay = max(1, ...array_column($days, 'n'));

[$aiReady, $aiReason] = ai_status();
$recent = $pdo->query("SELECT id, category, message, status, created_at FROM feedback ORDER BY id DESC LIMIT 5")->fetchAll();

$successRate = $ai['total'] > 0 ? round(100 * (int)$ai['ok'] / max(1, (int)$ai['total'] - (int)$ai['limited'])) : null;

page_header('Dashboard', 'dashboard');
?>
<div class="grid cols-4" style="margin-bottom:18px">
  <div class="stat accent">
    <div class="label">Articles published</div>
    <div class="value"><?= (int)$art['pub'] ?></div>
    <div class="note"><?= (int)$art['dr'] ?> draft<?= (int)$art['dr'] === 1 ? '' : 's' ?></div>
  </div>
  <div class="stat">
    <div class="label">New feedback</div>
    <div class="value"><?= (int)$fb['fresh'] ?></div>
    <div class="note"><?= (int)$fb['total'] ?> in total</div>
  </div>
  <div class="stat">
    <div class="label">AI requests (7 days)</div>
    <div class="value"><?= number_format((int)$ai['total']) ?></div>
    <div class="note"><?= $successRate === null ? 'No requests yet' : $successRate . '% succeeded' ?></div>
  </div>
  <div class="stat">
    <div class="label">Average AI response</div>
    <div class="value"><?= $ai['avg_ms'] === null ? '–' : number_format((float)$ai['avg_ms'] / 1000, 1) . ' s' ?></div>
    <div class="note"><?= number_format((int)$ai['tin'] + (int)$ai['tout']) ?> tokens used</div>
  </div>
</div>

<div class="grid cols-2">
  <section class="card">
    <h2>AI requests per day</h2>
    <p class="sub">Last 14 days. <span style="color:var(--danger)">Red</span> bars had errors.</p>
    <div class="bars" role="img" aria-label="Bar chart of AI requests per day">
      <?php foreach ($days as $date => $d): ?>
        <div class="bar" title="<?= e($date) ?>: <?= $d['n'] ?> request<?= $d['n'] === 1 ? '' : 's' ?>">
          <b><?= $d['n'] > 0 ? $d['n'] : '' ?></b>
          <i class="<?= $d['err'] > 0 ? 'err' : '' ?>" style="height:<?= $d['n'] > 0 ? max(3, (int)round(100 * $d['n'] / $maxDay)) : 1 ?>%"></i>
          <span><?= e(date('d/m', strtotime($date))) ?></span>
        </div>
      <?php endforeach; ?>
    </div>
  </section>

  <section class="card">
    <h2>System status</h2>
    <p class="sub">What the app can use right now.</p>
    <table class="data" style="border:0">
      <tr><td>AI proxy</td><td class="num"><?= $aiReady ? badge('Working', 'ok') : badge($aiReason === 'switched_off' ? 'Switched off' : 'No Gemini key', 'warn') ?></td></tr>
      <tr><td>Rate limit (per install)</td><td class="num"><?= (int)get_setting('ai_hourly_limit') ?> / hour</td></tr>
      <tr><td>Daily limit (everyone)</td><td class="num"><?= number_format((int)get_setting('ai_daily_limit')) ?></td></tr>
      <tr><td>Announcement showing</td><td class="num"><?= $activeAnn > 0 ? badge($activeAnn . ' live', 'info') : badge('None', 'muted') ?></td></tr>
      <tr><td>Database</td><td class="num"><?= badge('Connected', 'ok') ?></td></tr>
    </table>
    <?php if (!$aiReady && $aiReason === 'no_key'): ?>
      <p class="sub" style="margin-top:12px">To turn the AI on, put your Gemini key in <code>config/config.local.php</code> (<code>gemini_api_key</code>).</p>
    <?php endif; ?>
  </section>
</div>

<section class="card">
  <div class="actions" style="justify-content:space-between;margin-bottom:10px">
    <h2>Latest feedback</h2>
    <a class="btn ghost small" href="feedback.php">See all</a>
  </div>
  <?php if (!$recent): ?>
    <div class="empty">No feedback yet. It will appear here when people send it from the app.</div>
  <?php else: ?>
    <div class="table-wrap"><table class="data">
      <?php foreach ($recent as $r): ?>
        <tr>
          <td style="width:1%"><?= badge($r['category'], $r['category'] === 'bug' ? 'danger' : ($r['category'] === 'idea' ? 'info' : 'muted')) ?></td>
          <td><?= e(mb_strimwidth($r['message'], 0, 140, '…')) ?></td>
          <td class="sub" style="white-space:nowrap"><?= e(local_dt($r['created_at'])) ?></td>
          <td style="width:1%"><?= $r['status'] === 'new' ? badge('New', 'warn') : '' ?></td>
        </tr>
      <?php endforeach; ?>
    </table></div>
  <?php endif; ?>
</section>

<div class="actions">
  <a class="btn" href="article_edit.php">New article</a>
  <a class="btn ghost" href="announcements.php">Add announcement</a>
  <a class="btn ghost" href="settings.php">App settings</a>
</div>
<?php page_footer();

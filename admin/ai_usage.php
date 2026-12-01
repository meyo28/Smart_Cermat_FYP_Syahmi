<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
require_admin();
$pdo = db();

$asked = (int)($_GET['days'] ?? 7);
$daysBack = in_array($asked, [1, 7, 30], true) ? $asked : 7;
$since = "(UTC_TIMESTAMP() - INTERVAL $daysBack DAY)";

$sum = $pdo->query(
    "SELECT COUNT(*) AS total,
            COALESCE(SUM(status = 200),0) AS ok,
            COALESCE(SUM(status = 429),0) AS limited,
            COALESCE(SUM(status NOT IN (200, 429)),0) AS errors,
            ROUND(AVG(CASE WHEN status = 200 THEN latency_ms END)) AS avg_ms,
            COALESCE(SUM(prompt_tokens),0) AS tin, COALESCE(SUM(output_tokens),0) AS tout,
            COUNT(DISTINCT install_hash) AS installs
       FROM ai_usage WHERE created_at > $since"
)->fetch();

$byTask  = $pdo->query("SELECT task, COUNT(*) n, SUM(status = 200) ok, ROUND(AVG(CASE WHEN status = 200 THEN latency_ms END)) ms FROM ai_usage WHERE created_at > $since GROUP BY task ORDER BY n DESC")->fetchAll();
$byModel = $pdo->query("SELECT model, COUNT(*) n, SUM(status = 200) ok, SUM(prompt_tokens) tin, SUM(output_tokens) tout FROM ai_usage WHERE created_at > $since GROUP BY model ORDER BY n DESC")->fetchAll();
$byCode  = $pdo->query("SELECT status, COUNT(*) n FROM ai_usage WHERE created_at > $since GROUP BY status ORDER BY n DESC")->fetchAll();
$top     = $pdo->query("SELECT install_hash, COUNT(*) n, SUM(status = 429) limited FROM ai_usage WHERE created_at > $since GROUP BY install_hash ORDER BY n DESC LIMIT 8")->fetchAll();
$recent  = $pdo->query("SELECT created_at, task, model, status, latency_ms, prompt_tokens, output_tokens FROM ai_usage ORDER BY id DESC LIMIT 25")->fetchAll();

$statusBadge = function (int $s): string {
    if ($s === 200) return badge('200 OK', 'ok');
    if ($s === 429) return badge('429 Limit', 'warn');
    return badge((string)$s, 'danger');
};
$taskNames = ['chat' => 'AI Coach', 'quick_entry' => 'Speak or Type', 'scan_receipt' => 'Scan Receipt', 'other' => 'Other'];

page_header('AI usage', 'ai');
?>
<div class="filters">
  <?php foreach ([1 => 'Last 24 hours', 7 => 'Last 7 days', 30 => 'Last 30 days'] as $d => $label): ?>
    <a class="btn <?= $daysBack === $d ? '' : 'ghost' ?> small" href="?days=<?= $d ?>"><?= e($label) ?></a>
  <?php endforeach; ?>
</div>

<div class="grid cols-4" style="margin-bottom:18px">
  <div class="stat accent"><div class="label">Requests</div><div class="value"><?= number_format((int)$sum['total']) ?></div><div class="note"><?= (int)$sum['installs'] ?> app install<?= (int)$sum['installs'] === 1 ? '' : 's' ?></div></div>
  <div class="stat"><div class="label">Succeeded</div><div class="value"><?= number_format((int)$sum['ok']) ?></div><div class="note"><?= number_format((int)$sum['errors']) ?> failed · <?= number_format((int)$sum['limited']) ?> hit a limit</div></div>
  <div class="stat"><div class="label">Average response</div><div class="value"><?= $sum['avg_ms'] === null ? '–' : number_format((float)$sum['avg_ms'] / 1000, 1) . ' s' ?></div><div class="note">Successful requests only</div></div>
  <div class="stat"><div class="label">Tokens used</div><div class="value"><?= number_format((int)$sum['tin'] + (int)$sum['tout']) ?></div><div class="note"><?= number_format((int)$sum['tin']) ?> in · <?= number_format((int)$sum['tout']) ?> out</div></div>
</div>

<p class="muted">Only numbers are recorded here. What people typed, and what the AI answered, is never saved on this server.</p>

<?php if ((int)$sum['total'] === 0): ?>
  <div class="card empty">No AI requests in this period.</div>
<?php else: ?>
<div class="grid cols-2">
  <section><h3 style="margin-bottom:8px">By feature</h3><div class="table-wrap"><table class="data">
    <thead><tr><th>Feature</th><th class="num">Requests</th><th class="num">OK</th><th class="num">Avg time</th></tr></thead><tbody>
    <?php foreach ($byTask as $t): ?><tr><td><?= e($taskNames[$t['task']] ?? $t['task']) ?></td><td class="num"><?= (int)$t['n'] ?></td><td class="num"><?= (int)$t['ok'] ?></td><td class="num"><?= $t['ms'] === null ? '–' : number_format((float)$t['ms'] / 1000, 1) . ' s' ?></td></tr><?php endforeach; ?>
  </tbody></table></div></section>

  <section><h3 style="margin-bottom:8px">By model</h3><div class="table-wrap"><table class="data">
    <thead><tr><th>Model</th><th class="num">Requests</th><th class="num">OK</th><th class="num">Tokens</th></tr></thead><tbody>
    <?php foreach ($byModel as $m): ?><tr><td><code><?= e($m['model']) ?></code></td><td class="num"><?= (int)$m['n'] ?></td><td class="num"><?= (int)$m['ok'] ?></td><td class="num"><?= number_format((int)$m['tin'] + (int)$m['tout']) ?></td></tr><?php endforeach; ?>
  </tbody></table></div></section>

  <section><h3 style="margin-bottom:8px">Results</h3><div class="table-wrap"><table class="data">
    <thead><tr><th>Status</th><th class="num">Requests</th></tr></thead><tbody>
    <?php foreach ($byCode as $c): ?><tr><td><?= $statusBadge((int)$c['status']) ?></td><td class="num"><?= (int)$c['n'] ?></td></tr><?php endforeach; ?>
  </tbody></table></div></section>

  <section><h3 style="margin-bottom:8px">Busiest installs</h3><div class="table-wrap"><table class="data">
    <thead><tr><th>Install</th><th class="num">Requests</th><th class="num">Limited</th></tr></thead><tbody>
    <?php foreach ($top as $t): ?><tr><td><code><?= e(substr($t['install_hash'], 0, 8)) ?></code></td><td class="num"><?= (int)$t['n'] ?></td><td class="num"><?= (int)$t['limited'] ?></td></tr><?php endforeach; ?>
  </tbody></table></div></section>
</div>

<h3 style="margin:22px 0 8px">Latest requests</h3>
<div class="table-wrap"><table class="data">
  <thead><tr><th>When</th><th>Feature</th><th>Model</th><th>Result</th><th class="num">Time</th><th class="num">Tokens</th></tr></thead><tbody>
  <?php foreach ($recent as $r): ?>
    <tr><td class="sub" style="white-space:nowrap"><?= e(local_dt($r['created_at'], 'd M, H:i:s')) ?></td>
        <td><?= e($taskNames[$r['task']] ?? $r['task']) ?></td><td><code><?= e($r['model']) ?></code></td>
        <td><?= $statusBadge((int)$r['status']) ?></td>
        <td class="num"><?= (int)$r['latency_ms'] > 0 ? number_format($r['latency_ms'] / 1000, 1) . ' s' : '–' ?></td>
        <td class="num"><?= $r['prompt_tokens'] === null ? '–' : number_format((int)$r['prompt_tokens'] + (int)$r['output_tokens']) ?></td></tr>
  <?php endforeach; ?>
</tbody></table></div>
<?php endif; ?>
<?php page_footer();

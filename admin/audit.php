<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
require_admin();
$pdo = db();

$perPage = 50;
$total = (int)$pdo->query('SELECT COUNT(*) FROM audit_log')->fetchColumn();
$pages = max(1, (int)ceil($total / $perPage));
$page = min(current_page(), $pages);
$list = $pdo->query('SELECT admin_name, action, detail, ip, created_at FROM audit_log ORDER BY id DESC LIMIT ' . $perPage . ' OFFSET ' . (($page - 1) * $perPage))->fetchAll();

page_header('Audit log', 'audit');
?>
<p class="muted">A record of who changed what, newest first.</p>
<?php if (!$list): ?>
  <div class="card empty">Nothing recorded yet.</div>
<?php else: ?>
<div class="table-wrap"><table class="data">
  <thead><tr><th>When</th><th>Admin</th><th>Action</th><th>Details</th><th>From</th></tr></thead><tbody>
  <?php foreach ($list as $r): ?>
    <tr><td class="sub" style="white-space:nowrap"><?= e(local_dt($r['created_at'], 'd M Y, H:i:s')) ?></td>
        <td><?= e($r['admin_name'] !== '' ? '@' . $r['admin_name'] : '–') ?></td>
        <td><code><?= e($r['action']) ?></code></td>
        <td><?= e($r['detail']) ?></td>
        <td class="sub"><?= e($r['ip']) ?></td></tr>
  <?php endforeach; ?>
</tbody></table></div>
<?= pagination($page, $pages) ?>
<?php endif; ?>
<?php page_footer();

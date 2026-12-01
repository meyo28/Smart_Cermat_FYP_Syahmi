<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
$admin = require_admin();
$pdo = db();

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    require_post();
    $id = (int)($_POST['id'] ?? 0);
    $action = (string)($_POST['action'] ?? '');
    if ($action === 'update' && $id > 0) {
        $status = in_array($_POST['status'] ?? '', ['new', 'read', 'resolved'], true) ? $_POST['status'] : 'read';
        $note = mb_substr(trim((string)($_POST['admin_note'] ?? '')), 0, 500);
        $pdo->prepare('UPDATE feedback SET status = ?, admin_note = ? WHERE id = ?')->execute([$status, $note, $id]);
        audit('feedback_update', "#$id → $status");
        flash('ok', 'Saved.');
    } elseif ($action === 'delete' && $id > 0) {
        $pdo->prepare('DELETE FROM feedback WHERE id = ?')->execute([$id]);
        audit('feedback_delete', "#$id");
        flash('ok', 'Feedback deleted.');
    }
    redirect('feedback.php?' . http_build_query(array_filter(['status' => $_GET['status'] ?? '', 'category' => $_GET['category'] ?? '', 'page' => $_GET['page'] ?? ''])));
}

$status   = in_array($_GET['status'] ?? '', ['new', 'read', 'resolved'], true) ? $_GET['status'] : '';
$category = in_array($_GET['category'] ?? '', FEEDBACK_CATEGORIES, true) ? $_GET['category'] : '';
$where = [];
$args = [];
foreach (['status' => $status, 'category' => $category] as $col => $val) {
    if ($val !== '') { $where[] = "$col = ?"; $args[] = $val; }
}
$whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';

$perPage = 20;
$st = $pdo->prepare("SELECT COUNT(*) FROM feedback $whereSql");
$st->execute($args);
$total = (int)$st->fetchColumn();
$pages = max(1, (int)ceil($total / $perPage));
$page = min(current_page(), $pages);
$st = $pdo->prepare("SELECT * FROM feedback $whereSql ORDER BY id DESC LIMIT $perPage OFFSET " . (($page - 1) * $perPage));
$st->execute($args);
$list = $st->fetchAll();
$query = array_filter(['status' => $status, 'category' => $category]);

$kindOf = ['bug' => 'danger', 'idea' => 'info', 'other' => 'muted'];
page_header('Feedback', 'feedback');
?>
<p class="muted">Messages sent from the app. They are anonymous: there is no name or email, only a random install code.</p>
<form class="filters" method="get">
  <div class="field"><label for="status">Status</label><select id="status" name="status"><option value="">All</option>
    <?php foreach (['new' => 'New', 'read' => 'Read', 'resolved' => 'Resolved'] as $k => $v): ?><option value="<?= e($k) ?>" <?= $status === $k ? 'selected' : '' ?>><?= e($v) ?></option><?php endforeach; ?></select></div>
  <div class="field"><label for="category">Type</label><select id="category" name="category"><option value="">All</option>
    <?php foreach (FEEDBACK_CATEGORIES as $c): ?><option value="<?= e($c) ?>" <?= $category === $c ? 'selected' : '' ?>><?= e(ucfirst($c)) ?></option><?php endforeach; ?></select></div>
  <button class="btn ghost" type="submit">Filter</button>
</form>

<?php if (!$list): ?>
  <div class="card empty">Nothing here yet.</div>
<?php endif; ?>

<?php foreach ($list as $f): ?>
  <details class="row-details">
    <summary>
      <?= badge(ucfirst($f['category']), $kindOf[$f['category']] ?? 'muted') ?>
      <?= $f['status'] === 'new' ? badge('New', 'warn') : ($f['status'] === 'resolved' ? badge('Resolved', 'ok') : badge('Read', 'muted')) ?>
      <span style="flex:1;min-width:200px"><?= e(mb_strimwidth($f['message'], 0, 130, '…')) ?></span>
      <span class="sub" style="white-space:nowrap"><?= e(local_dt($f['created_at'])) ?></span>
    </summary>
    <div class="details-body">
      <p class="message-text"><?= e($f['message']) ?></p>
      <p class="sub">
        <?= $f['rating'] !== null ? 'Rating: ' . (int)$f['rating'] . '/5 · ' : '' ?>
        App <?= e($f['app_version'] !== '' ? $f['app_version'] : 'unknown') ?> · Install <code><?= e(substr($f['install_hash'], 0, 8)) ?></code>
      </p>
      <form method="post" action="?<?= e(http_build_query($query + ['page' => $page])) ?>">
        <?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$f['id'] ?>"><input type="hidden" name="action" value="update">
        <div class="row">
          <div class="field"><label for="st<?= (int)$f['id'] ?>">Status</label><select id="st<?= (int)$f['id'] ?>" name="status">
            <?php foreach (['new' => 'New', 'read' => 'Read', 'resolved' => 'Resolved'] as $k => $v): ?><option value="<?= e($k) ?>" <?= $f['status'] === $k ? 'selected' : '' ?>><?= e($v) ?></option><?php endforeach; ?></select></div>
          <div class="field" style="grid-column:span 2"><label for="n<?= (int)$f['id'] ?>">Your note <small>(only admins see this)</small></label>
            <input type="text" id="n<?= (int)$f['id'] ?>" name="admin_note" maxlength="500" value="<?= e($f['admin_note']) ?>"></div>
        </div>
        <div class="actions"><button class="btn small" type="submit">Save</button></div>
      </form>
      <form method="post" action="?<?= e(http_build_query($query + ['page' => $page])) ?>" data-confirm="Delete this feedback for good?" style="margin-top:8px">
        <?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$f['id'] ?>"><input type="hidden" name="action" value="delete">
        <button class="btn danger small" type="submit">Delete</button></form>
    </div>
  </details>
<?php endforeach; ?>
<?= pagination($page, $pages, $query) ?>
<?php page_footer();

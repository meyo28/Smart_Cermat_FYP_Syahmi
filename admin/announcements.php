<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
$admin = require_admin();
$pdo = db();

$levels = ['info' => 'Info', 'warning' => 'Warning', 'success' => 'Good news'];
$problems = [];
$editId = (int)($_GET['edit'] ?? $_POST['id'] ?? 0);
$form = ['id' => 0, 'title' => '', 'message' => '', 'level' => 'info', 'starts_at' => null, 'ends_at' => null, 'active' => 1];

if ($editId > 0) {
    $st = $pdo->prepare('SELECT * FROM announcements WHERE id = ?');
    $st->execute([$editId]);
    $form = $st->fetch() ?: $form;
}

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    require_post();
    $action = (string)($_POST['action'] ?? 'save');
    $id = (int)($_POST['id'] ?? 0);

    if ($action === 'toggle' && $id > 0) {
        $pdo->prepare('UPDATE announcements SET active = 1 - active, updated_at = ? WHERE id = ?')->execute([now_utc(), $id]);
        audit('announcement_toggle', '#' . $id);
        flash('ok', 'Updated.');
        redirect('announcements.php');
    }
    if ($action === 'delete' && $id > 0) {
        $pdo->prepare('DELETE FROM announcements WHERE id = ?')->execute([$id]);
        audit('announcement_delete', '#' . $id);
        flash('ok', 'Announcement deleted.');
        redirect('announcements.php');
    }

    // save
    $form = [
        'id'        => $id,
        'title'     => trim((string)($_POST['title'] ?? '')),
        'message'   => trim((string)($_POST['message'] ?? '')),
        'level'     => (string)($_POST['level'] ?? 'info'),
        'starts_at' => local_input_to_utc((string)($_POST['starts_at'] ?? '')),
        'ends_at'   => local_input_to_utc((string)($_POST['ends_at'] ?? '')),
        'active'    => !empty($_POST['active']) ? 1 : 0,
    ];
    if ($form['title'] === '' || mb_strlen($form['title']) > 120) {
        $problems[] = 'Title is required (120 characters at most).';
    }
    if ($form['message'] === '' || mb_strlen($form['message']) > 500) {
        $problems[] = 'Message is required (500 characters at most).';
    }
    if (!isset($levels[$form['level']])) {
        $problems[] = 'Choose a level from the list.';
    }
    if ($form['starts_at'] && $form['ends_at'] && $form['ends_at'] <= $form['starts_at']) {
        $problems[] = 'The end time must be after the start time.';
    }
    if (!$problems) {
        $now = now_utc();
        if ($id > 0) {
            $pdo->prepare('UPDATE announcements SET title=?, message=?, level=?, starts_at=?, ends_at=?, active=?, updated_at=? WHERE id=?')
                ->execute([$form['title'], $form['message'], $form['level'], $form['starts_at'], $form['ends_at'], $form['active'], $now, $id]);
            audit('announcement_update', $form['title']);
        } else {
            $pdo->prepare('INSERT INTO announcements (title, message, level, starts_at, ends_at, active, created_at, updated_at) VALUES (?,?,?,?,?,?,?,?)')
                ->execute([$form['title'], $form['message'], $form['level'], $form['starts_at'], $form['ends_at'], $form['active'], $now, $now]);
            audit('announcement_create', $form['title']);
        }
        flash('ok', 'Saved.');
        redirect('announcements.php');
    }
}

$list = $pdo->query('SELECT * FROM announcements ORDER BY id DESC LIMIT 100')->fetchAll();
$now = now_utc();
$statusOf = function (array $a) use ($now): array {
    if (!(int)$a['active']) return ['Off', 'muted'];
    if ($a['starts_at'] && $a['starts_at'] > $now) return ['Scheduled', 'info'];
    if ($a['ends_at'] && $a['ends_at'] < $now) return ['Expired', 'muted'];
    return ['Live', 'ok'];
};

page_header('Announcements', 'announcements');
?>
<p class="muted">A short notice shown at the top of the app's Home screen. People can dismiss it. The app shows up to 3 live announcements.</p>

<?php if ($problems): ?>
  <ul class="problems" role="alert"><?php foreach ($problems as $p): ?><li><?= e($p) ?></li><?php endforeach; ?></ul>
<?php endif; ?>

<section class="card">
  <h2><?= (int)$form['id'] > 0 ? 'Edit announcement' : 'New announcement' ?></h2>
  <form method="post" action="announcements.php<?= (int)$form['id'] > 0 ? '?edit=' . (int)$form['id'] : '' ?>">
    <?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$form['id'] ?>"><input type="hidden" name="action" value="save">
    <div class="field"><label for="title">Title</label><input type="text" id="title" name="title" maxlength="120" value="<?= e($form['title']) ?>" required></div>
    <div class="field"><label for="message">Message</label><textarea id="message" name="message" maxlength="500" required><?= e($form['message']) ?></textarea></div>
    <div class="row">
      <div class="field"><label for="level">Look</label><select id="level" name="level"><?php foreach ($levels as $k => $v): ?>
        <option value="<?= e($k) ?>" <?= $form['level'] === $k ? 'selected' : '' ?>><?= e($v) ?></option><?php endforeach; ?></select></div>
      <div class="field"><label for="starts_at">Show from <small>(optional)</small></label><input type="datetime-local" id="starts_at" name="starts_at" value="<?= e(utc_to_local_input($form['starts_at'])) ?>"></div>
      <div class="field"><label for="ends_at">Hide after <small>(optional)</small></label><input type="datetime-local" id="ends_at" name="ends_at" value="<?= e(utc_to_local_input($form['ends_at'])) ?>"></div>
    </div>
    <div class="field"><label class="check"><input type="checkbox" name="active" value="1" <?= (int)$form['active'] ? 'checked' : '' ?>> Switched on</label></div>
    <div class="actions"><button class="btn" type="submit">Save</button>
      <?php if ((int)$form['id'] > 0): ?><a class="btn ghost" href="announcements.php">Cancel</a><?php endif; ?></div>
  </form>
</section>

<?php if (!$list): ?>
  <div class="card empty">No announcements yet.</div>
<?php else: ?>
<div class="table-wrap"><table class="data">
  <thead><tr><th>Announcement</th><th>Status</th><th>Shown</th><th></th></tr></thead><tbody>
  <?php foreach ($list as $a): [$label, $kind] = $statusOf($a); ?>
    <tr>
      <td><div class="title"><?= e($a['title']) ?> <?= badge($levels[$a['level']] ?? $a['level'], $a['level'] === 'warning' ? 'warn' : ($a['level'] === 'success' ? 'ok' : 'info')) ?></div>
          <div class="sub"><?= e(mb_strimwidth($a['message'], 0, 120, '…')) ?></div></td>
      <td><?= badge($label, $kind) ?></td>
      <td class="sub"><?= $a['starts_at'] ? 'From ' . e(local_dt($a['starts_at'])) : 'From now' ?><br><?= $a['ends_at'] ? 'Until ' . e(local_dt($a['ends_at'])) : 'No end' ?></td>
      <td><div class="actions" style="justify-content:flex-end">
        <a class="btn ghost small" href="?edit=<?= (int)$a['id'] ?>">Edit</a>
        <form method="post"><?= csrf_field() ?><input type="hidden" name="action" value="toggle"><input type="hidden" name="id" value="<?= (int)$a['id'] ?>">
          <button class="btn ghost small" type="submit"><?= (int)$a['active'] ? 'Switch off' : 'Switch on' ?></button></form>
        <form method="post" data-confirm="Delete this announcement?"><?= csrf_field() ?><input type="hidden" name="action" value="delete"><input type="hidden" name="id" value="<?= (int)$a['id'] ?>">
          <button class="btn danger small" type="submit">Delete</button></form>
      </div></td>
    </tr>
  <?php endforeach; ?>
</tbody></table></div>
<?php endif; ?>
<?php page_footer();

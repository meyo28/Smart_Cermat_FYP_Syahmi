<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
require_once __DIR__ . '/inc/validate.php';
$me = require_admin();
$pdo = db();

$problems = [];
$newUser = '';
$newName = '';

if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    require_post();
    $action = (string)($_POST['action'] ?? '');

    if ($action === 'create') {
        $newUser = trim((string)($_POST['username'] ?? ''));
        $newName = trim((string)($_POST['display_name'] ?? ''));
        $pw = (string)($_POST['password'] ?? '');
        if (!valid_username($newUser)) {
            $problems[] = 'Username: 3 to 50 letters, numbers, dots, dashes or underscores.';
        }
        if (mb_strlen($newName) > 100) {
            $problems[] = 'Name is 100 characters at most.';
        }
        $problems = array_merge($problems, password_problems($pw));
        if (!$problems) {
            $st = $pdo->prepare('SELECT 1 FROM admins WHERE username = ?');
            $st->execute([$newUser]);
            if ($st->fetchColumn()) {
                $problems[] = 'That username is already taken.';
            }
        }
        if (!$problems) {
            $pdo->prepare('INSERT INTO admins (username, display_name, password_hash, active, created_at) VALUES (?, ?, ?, 1, ?)')
                ->execute([$newUser, $newName, password_hash($pw, PASSWORD_DEFAULT), now_utc()]);
            audit('admin_create', $newUser);
            flash('ok', "Admin '$newUser' created.");
            redirect('admins.php');
        }
    }

    if ($action === 'toggle') {
        $id = (int)($_POST['id'] ?? 0);
        $st = $pdo->prepare('SELECT id, username, active FROM admins WHERE id = ?');
        $st->execute([$id]);
        $target = $st->fetch();
        $activeCount = (int)$pdo->query('SELECT COUNT(*) FROM admins WHERE active = 1')->fetchColumn();
        if (!$target) {
            flash('error', 'No such admin.');
        } elseif ($target['id'] === $me['id']) {
            flash('error', "You can't switch off your own account.");
        } elseif ((int)$target['active'] === 1 && $activeCount <= 1) {
            flash('error', 'There must be at least one active admin.');
        } else {
            $pdo->prepare('UPDATE admins SET active = 1 - active WHERE id = ?')->execute([$id]);
            audit('admin_toggle', $target['username']);
            flash('ok', 'Updated.');
        }
        redirect('admins.php');
    }

    if ($action === 'reset') {
        $id = (int)($_POST['id'] ?? 0);
        $pw = (string)($_POST['password'] ?? '');
        $st = $pdo->prepare('SELECT username FROM admins WHERE id = ?');
        $st->execute([$id]);
        $name = $st->fetchColumn();
        $p = password_problems($pw);
        if ($name === false) {
            flash('error', 'No such admin.');
        } elseif ($p) {
            flash('error', 'Password not changed. ' . implode(' ', $p));
        } else {
            $pdo->prepare('UPDATE admins SET password_hash = ? WHERE id = ?')->execute([password_hash($pw, PASSWORD_DEFAULT), $id]);
            audit('admin_reset_password', (string)$name);
            flash('ok', "Password changed for '$name'.");
        }
        redirect('admins.php');
    }

    if ($action === 'change_own') {
        $current = (string)($_POST['current'] ?? '');
        $new = (string)($_POST['password'] ?? '');
        $st = $pdo->prepare('SELECT password_hash FROM admins WHERE id = ?');
        $st->execute([$me['id']]);
        if (!password_verify($current, (string)$st->fetchColumn())) {
            flash('error', 'Your current password is not right.');
        } elseif ($p = password_problems($new)) {
            flash('error', 'Password not changed. ' . implode(' ', $p));
        } else {
            $pdo->prepare('UPDATE admins SET password_hash = ? WHERE id = ?')->execute([password_hash($new, PASSWORD_DEFAULT), $me['id']]);
            session_regenerate_id(true);
            audit('password_change', 'Changed own password');
            flash('ok', 'Your password was changed.');
        }
        redirect('admins.php');
    }
}

$list = $pdo->query('SELECT id, username, display_name, active, created_at, last_login FROM admins ORDER BY id')->fetchAll();

page_header('Admins', 'admins');
?>
<section class="card">
  <h2>Change my password</h2>
  <form method="post" class="row" style="align-items:end">
    <?= csrf_field() ?><input type="hidden" name="action" value="change_own">
    <div class="field"><label for="current">Current password</label><input type="password" id="current" name="current" autocomplete="current-password" required></div>
    <div class="field"><label for="own_new">New password</label><input type="password" id="own_new" name="password" autocomplete="new-password" required>
      <div class="hint">10+ characters with a letter and a number.</div></div>
    <div class="field"><button class="btn" type="submit">Change password</button></div>
  </form>
</section>

<div class="table-wrap" style="margin-bottom:18px"><table class="data">
  <thead><tr><th>Admin</th><th>Status</th><th>Last sign-in</th><th>Reset password</th><th></th></tr></thead><tbody>
  <?php foreach ($list as $a): ?>
    <tr>
      <td><div class="title"><?= e($a['display_name'] !== '' ? $a['display_name'] : $a['username']) ?> <?= (int)$a['id'] === (int)$me['id'] ? badge('You', 'info') : '' ?></div><div class="sub">@<?= e($a['username']) ?></div></td>
      <td><?= (int)$a['active'] ? badge('Active', 'ok') : badge('Switched off', 'muted') ?></td>
      <td class="sub"><?= $a['last_login'] ? e(local_dt($a['last_login'])) : 'Never' ?></td>
      <td><form method="post" class="actions"><?= csrf_field() ?><input type="hidden" name="action" value="reset"><input type="hidden" name="id" value="<?= (int)$a['id'] ?>">
        <input type="password" name="password" placeholder="New password" autocomplete="new-password" style="width:170px" aria-label="New password for <?= e($a['username']) ?>">
        <button class="btn ghost small" type="submit">Set</button></form></td>
      <td><?php if ((int)$a['id'] !== (int)$me['id']): ?>
        <form method="post" data-confirm="<?= (int)$a['active'] ? 'Switch this admin off? They will be signed out.' : 'Switch this admin back on?' ?>"><?= csrf_field() ?>
          <input type="hidden" name="action" value="toggle"><input type="hidden" name="id" value="<?= (int)$a['id'] ?>">
          <button class="btn ghost small" type="submit"><?= (int)$a['active'] ? 'Switch off' : 'Switch on' ?></button></form><?php endif; ?></td>
    </tr>
  <?php endforeach; ?>
</tbody></table></div>

<section class="card">
  <h2>Add an admin</h2>
  <?php if ($problems): ?><ul class="problems" role="alert"><?php foreach ($problems as $p): ?><li><?= e($p) ?></li><?php endforeach; ?></ul><?php endif; ?>
  <form method="post">
    <?= csrf_field() ?><input type="hidden" name="action" value="create">
    <div class="row">
      <div class="field"><label for="username">Username</label><input type="text" id="username" name="username" value="<?= e($newUser) ?>" maxlength="50" autocomplete="off" required></div>
      <div class="field"><label for="display_name">Name <small>(optional)</small></label><input type="text" id="display_name" name="display_name" value="<?= e($newName) ?>" maxlength="100"></div>
      <div class="field"><label for="password">Password</label><input type="password" id="password" name="password" autocomplete="new-password" required>
        <div class="hint">10+ characters with a letter and a number.</div></div>
    </div>
    <button class="btn" type="submit">Add admin</button>
  </form>
</section>
<?php page_footer();

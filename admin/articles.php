<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
$admin = require_admin();
$pdo = db();

// ---- actions (publish toggle, delete) -------------------------------------------
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    require_post();
    $id = (int)($_POST['id'] ?? 0);
    $st = $pdo->prepare('SELECT id, title, status FROM articles WHERE id = ?');
    $st->execute([$id]);
    $a = $st->fetch();
    if (!$a) {
        flash('error', 'That article no longer exists.');
    } elseif (($_POST['action'] ?? '') === 'toggle') {
        $new = $a['status'] === 'published' ? 'draft' : 'published';
        $pdo->prepare('UPDATE articles SET status = ?, updated_at = ? WHERE id = ?')->execute([$new, now_utc(), $id]);
        audit($new === 'published' ? 'article_publish' : 'article_unpublish', $a['title']);
        flash('ok', $new === 'published' ? 'Published. The app will show it next time it refreshes.' : 'Moved back to drafts.');
    } elseif (($_POST['action'] ?? '') === 'delete') {
        $pdo->prepare('DELETE FROM articles WHERE id = ?')->execute([$id]);
        audit('article_delete', $a['title']);
        flash('ok', 'Article deleted.');
    }
    redirect('articles.php?' . http_build_query(array_filter([
        'q' => $_GET['q'] ?? '', 'status' => $_GET['status'] ?? '', 'lang' => $_GET['lang'] ?? '', 'category' => $_GET['category'] ?? '', 'page' => $_GET['page'] ?? '',
    ])));
}

// ---- filters ----------------------------------------------------------------------
$q        = trim((string)($_GET['q'] ?? ''));
$status   = in_array($_GET['status'] ?? '', ['draft', 'published'], true) ? $_GET['status'] : '';
$lang     = array_key_exists($_GET['lang'] ?? '', ARTICLE_LANGUAGES) ? $_GET['lang'] : '';
$category = in_array($_GET['category'] ?? '', ARTICLE_CATEGORIES, true) ? $_GET['category'] : '';

$where = [];
$args = [];
if ($q !== '') {
    $where[] = '(title LIKE ? OR summary LIKE ?)';
    $like = '%' . addcslashes($q, '%_\\') . '%';
    array_push($args, $like, $like);
}
foreach (['status' => $status, 'language' => $lang, 'category' => $category] as $col => $val) {
    if ($val !== '') {
        $where[] = "$col = ?";
        $args[] = $val;
    }
}
$whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';

$perPage = 15;
$st = $pdo->prepare("SELECT COUNT(*) FROM articles $whereSql");
$st->execute($args);
$total = (int)$st->fetchColumn();
$pages = max(1, (int)ceil($total / $perPage));
$page = min(current_page(), $pages);

$st = $pdo->prepare("SELECT id, title, summary, category, language, status, sort_order, updated_at FROM articles $whereSql
                     ORDER BY language ASC, sort_order ASC, id ASC LIMIT $perPage OFFSET " . (($page - 1) * $perPage));
$st->execute($args);
$list = $st->fetchAll();

$query = array_filter(['q' => $q, 'status' => $status, 'lang' => $lang, 'category' => $category]);

page_header('Learn content', 'articles');
?>
<p class="muted">Articles shown in the app's <strong>Learn</strong> section. Only <em>published</em> articles reach the app.</p>

<form class="filters" method="get">
  <div class="field"><label for="q">Search</label><input type="search" id="q" name="q" value="<?= e($q) ?>" placeholder="Title or summary"></div>
  <div class="field"><label for="status">Status</label>
    <select id="status" name="status"><option value="">All</option>
      <option value="published" <?= $status === 'published' ? 'selected' : '' ?>>Published</option>
      <option value="draft" <?= $status === 'draft' ? 'selected' : '' ?>>Draft</option></select></div>
  <div class="field"><label for="lang">Language</label>
    <select id="lang" name="lang"><option value="">All</option>
      <?php foreach (ARTICLE_LANGUAGES as $k => $v): ?><option value="<?= e($k) ?>" <?= $lang === $k ? 'selected' : '' ?>><?= e($v) ?></option><?php endforeach; ?></select></div>
  <div class="field"><label for="category">Category</label>
    <select id="category" name="category"><option value="">All</option>
      <?php foreach (ARTICLE_CATEGORIES as $c): ?><option <?= $category === $c ? 'selected' : '' ?>><?= e($c) ?></option><?php endforeach; ?></select></div>
  <button class="btn ghost" type="submit">Filter</button>
  <a class="btn" href="article_edit.php">New article</a>
</form>

<?php if (!$list): ?>
  <div class="card empty">No articles match. <a href="article_edit.php">Write the first one</a>.</div>
<?php else: ?>
<div class="table-wrap"><table class="data">
  <thead><tr><th>Article</th><th>Language</th><th>Status</th><th class="num">Order</th><th>Updated</th><th></th></tr></thead>
  <tbody>
  <?php foreach ($list as $a): ?>
    <tr>
      <td><div class="title"><a href="article_edit.php?id=<?= (int)$a['id'] ?>"><?= e($a['title']) ?></a></div>
          <div class="sub"><?= e($a['category']) ?><?= $a['summary'] !== '' ? ' · ' . e(mb_strimwidth($a['summary'], 0, 90, '…')) : '' ?></div></td>
      <td><?= e(ARTICLE_LANGUAGES[$a['language']] ?? $a['language']) ?></td>
      <td><?= $a['status'] === 'published' ? badge('Published', 'ok') : badge('Draft', 'muted') ?></td>
      <td class="num"><?= (int)$a['sort_order'] ?></td>
      <td class="sub" style="white-space:nowrap"><?= e(local_dt($a['updated_at'])) ?></td>
      <td><div class="actions" style="justify-content:flex-end">
        <a class="btn ghost small" href="article_edit.php?id=<?= (int)$a['id'] ?>">Edit</a>
        <form method="post" action="?<?= e(http_build_query($query + ['page' => $page])) ?>"><?= csrf_field() ?>
          <input type="hidden" name="id" value="<?= (int)$a['id'] ?>"><input type="hidden" name="action" value="toggle">
          <button class="btn ghost small" type="submit"><?= $a['status'] === 'published' ? 'Unpublish' : 'Publish' ?></button></form>
        <form method="post" action="?<?= e(http_build_query($query + ['page' => $page])) ?>" data-confirm="Delete this article for good?"><?= csrf_field() ?>
          <input type="hidden" name="id" value="<?= (int)$a['id'] ?>"><input type="hidden" name="action" value="delete">
          <button class="btn danger small" type="submit">Delete</button></form>
      </div></td>
    </tr>
  <?php endforeach; ?>
  </tbody>
</table></div>
<?= pagination($page, $pages, $query) ?>
<?php endif; ?>
<?php page_footer();

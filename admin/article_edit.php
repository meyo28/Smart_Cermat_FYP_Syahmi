<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/layout.php';
require_once __DIR__ . '/inc/validate.php';
$admin = require_admin();
$pdo = db();

$id = (int)($_GET['id'] ?? $_POST['id'] ?? 0);
$article = ['id' => 0, 'title' => '', 'summary' => '', 'body' => '', 'category' => 'Money Basics',
            'language' => 'en', 'status' => 'draft', 'sort_order' => 100];
if ($id > 0) {
    $st = $pdo->prepare('SELECT * FROM articles WHERE id = ?');
    $st->execute([$id]);
    $found = $st->fetch();
    if (!$found) {
        flash('error', 'That article does not exist.');
        redirect('articles.php');
    }
    $article = $found;
}

$problems = [];
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    require_post();
    $article['title']      = trim((string)($_POST['title'] ?? ''));
    $article['summary']    = trim((string)($_POST['summary'] ?? ''));
    $article['body']       = str_replace("\r\n", "\n", (string)($_POST['body'] ?? ''));
    $article['category']   = (string)($_POST['category'] ?? '');
    $article['language']   = (string)($_POST['language'] ?? '');
    $article['sort_order'] = (int)($_POST['sort_order'] ?? 100);
    $article['status']     = ($_POST['status'] ?? '') === 'published' ? 'published' : 'draft';

    $problems = article_problems($article['title'], $article['summary'], $article['body'], $article['category'], $article['language']);
    if ($article['sort_order'] < 0 || $article['sort_order'] > 100000) {
        $problems[] = 'Order must be between 0 and 100000.';
    }

    if (!$problems) {
        $now = now_utc();
        if ($id > 0) {
            $pdo->prepare('UPDATE articles SET title=?, summary=?, body=?, category=?, language=?, status=?, sort_order=?, updated_at=? WHERE id=?')
                ->execute([$article['title'], $article['summary'], $article['body'], $article['category'], $article['language'], $article['status'], $article['sort_order'], $now, $id]);
            audit('article_update', $article['title']);
        } else {
            $pdo->prepare('INSERT INTO articles (title, summary, body, category, language, status, sort_order, created_by, created_at, updated_at) VALUES (?,?,?,?,?,?,?,?,?,?)')
                ->execute([$article['title'], $article['summary'], $article['body'], $article['category'], $article['language'], $article['status'], $article['sort_order'], $admin['id'], $now, $now]);
            audit('article_create', $article['title']);
        }
        flash('ok', $article['status'] === 'published' ? 'Saved and published.' : 'Saved as a draft.');
        redirect('articles.php');
    }
}

page_header($id > 0 ? 'Edit article' : 'New article', 'articles');
?>
<?php if ($problems): ?>
  <ul class="problems" role="alert"><?php foreach ($problems as $p): ?><li><?= e($p) ?></li><?php endforeach; ?></ul>
<?php endif; ?>

<form method="post" action="article_edit.php<?= $id > 0 ? '?id=' . $id : '' ?>">
  <?= csrf_field() ?>
  <input type="hidden" name="id" value="<?= (int)$id ?>">
  <div class="editor">
    <div class="card">
      <div class="field"><label for="title">Title</label>
        <input type="text" id="title" name="title" maxlength="160" value="<?= e($article['title']) ?>" required data-preview-title></div>
      <div class="field"><label for="summary">Summary</label>
        <textarea id="summary" name="summary" maxlength="300" style="min-height:70px"><?= e($article['summary']) ?></textarea>
        <div class="hint">One or two sentences shown in the list. 300 characters at most.</div></div>
      <div class="row">
        <div class="field"><label for="category">Category</label>
          <select id="category" name="category"><?php foreach (ARTICLE_CATEGORIES as $c): ?>
            <option <?= $article['category'] === $c ? 'selected' : '' ?>><?= e($c) ?></option><?php endforeach; ?></select></div>
        <div class="field"><label for="language">Language</label>
          <select id="language" name="language"><?php foreach (ARTICLE_LANGUAGES as $k => $v): ?>
            <option value="<?= e($k) ?>" <?= $article['language'] === $k ? 'selected' : '' ?>><?= e($v) ?></option><?php endforeach; ?></select></div>
        <div class="field"><label for="sort_order">Order</label>
          <input type="number" id="sort_order" name="sort_order" min="0" max="100000" value="<?= (int)$article['sort_order'] ?>">
          <div class="hint">Lower numbers come first.</div></div>
      </div>
      <div class="field"><label for="body">Article</label>
        <textarea id="body" name="body" class="tall" data-preview-source required><?= e($article['body']) ?></textarea>
        <div class="hint">Leave a blank line between paragraphs. <code>## Heading</code> · <code>- bullet</code> · <code>**bold**</code></div></div>
      <div class="actions">
        <button class="btn" type="submit" name="status" value="published">Publish</button>
        <button class="btn ghost" type="submit" name="status" value="draft">Save as draft</button>
        <a class="btn ghost" href="articles.php">Cancel</a>
      </div>
    </div>

    <div>
      <div class="muted" style="margin-bottom:6px;font-weight:600">Preview (how it reads in the app)</div>
      <div class="preview" data-preview-target></div>
    </div>
  </div>
</form>
<?php page_footer();

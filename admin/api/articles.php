<?php
declare(strict_types=1);

/**
 * GET /api/articles.php[?lang=en|ms]
 * Published articles for the app's Learn section.
 */
require_once __DIR__ . '/../inc/api.php';

api_require_method('GET');
api_require_token();

$lang = (string)($_GET['lang'] ?? '');
$sql = "SELECT id, title, summary, body, category, language, sort_order, updated_at
          FROM articles
         WHERE status = 'published'";
$args = [];
if ($lang !== '' && array_key_exists($lang, ARTICLE_LANGUAGES)) {
    $sql .= ' AND language = ?';
    $args[] = $lang;
}
$sql .= ' ORDER BY sort_order ASC, id ASC LIMIT 200';

$st = db()->prepare($sql);
$st->execute($args);

$articles = array_map(fn($r) => [
    'id'         => (int)$r['id'],
    'title'      => $r['title'],
    'summary'    => $r['summary'],
    'body'       => $r['body'],
    'category'   => $r['category'],
    'language'   => $r['language'],
    'sort_order' => (int)$r['sort_order'],
    'updated_at' => gmdate('Y-m-d\TH:i:s\Z', strtotime($r['updated_at'] . ' UTC')),
], $st->fetchAll());

json_out(['ok' => true, 'articles' => $articles]);

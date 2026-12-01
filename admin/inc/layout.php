<?php
declare(strict_types=1);

/**
 * The page frame shared by every admin page: sidebar, header, flash messages.
 * Call require_admin() first, then page_header(), then your content, then page_footer().
 */
require_once __DIR__ . '/auth.php';

/** A small inline SVG icon (24x24, drawn with lines so it follows the text colour). */
function icon(string $name): string
{
    static $paths = [
        'dashboard' => '<rect x="3" y="3" width="7" height="9"/><rect x="14" y="3" width="7" height="5"/><rect x="14" y="12" width="7" height="9"/><rect x="3" y="16" width="7" height="5"/>',
        'articles'  => '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>',
        'announce'  => '<polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/><path d="M19.07 4.93a10 10 0 0 1 0 14.14"/>',
        'settings'  => '<line x1="4" y1="21" x2="4" y2="14"/><line x1="4" y1="10" x2="4" y2="3"/><line x1="12" y1="21" x2="12" y2="12"/><line x1="12" y1="8" x2="12" y2="3"/><line x1="20" y1="21" x2="20" y2="16"/><line x1="20" y1="12" x2="20" y2="3"/><line x1="1" y1="14" x2="7" y2="14"/><line x1="9" y1="8" x2="15" y2="8"/><line x1="17" y1="16" x2="23" y2="16"/>',
        'feedback'  => '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/>',
        'ai'        => '<polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/>',
        'admins'    => '<path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>',
        'audit'     => '<path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><rect x="8" y="2" width="8" height="4" rx="1" ry="1"/>',
        'logout'    => '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/>',
        'menu'      => '<line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/>',
    ];
    return '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        . ($paths[$name] ?? '') . '</svg>';
}

/** A small coloured label: kind is ok, warn, danger, info or muted. */
function badge(string $text, string $kind = 'muted'): string
{
    return '<span class="badge badge-' . e($kind) . '">' . e($text) . '</span>';
}

function page_header(string $title, string $active = ''): void
{
    $admin = $GLOBALS['ADMIN'] ?? ['display_name' => '', 'username' => ''];
    $newFeedback = (int)db()->query("SELECT COUNT(*) FROM feedback WHERE status = 'new'")->fetchColumn();

    $nav = [
        'dashboard'     => ['Dashboard', 'dashboard.php', 'dashboard'],
        'articles'      => ['Learn content', 'articles.php', 'articles'],
        'announcements' => ['Announcements', 'announcements.php', 'announce'],
        'settings'      => ['App settings', 'settings.php', 'settings'],
        'feedback'      => ['Feedback', 'feedback.php', 'feedback'],
        'ai'            => ['AI usage', 'ai_usage.php', 'ai'],
        'admins'        => ['Admins', 'admins.php', 'admins'],
        'audit'         => ['Audit log', 'audit.php', 'audit'],
    ];

    header('Content-Type: text/html; charset=utf-8');
    header('Cache-Control: no-store');
    header("Content-Security-Policy: default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; script-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'self'");

    echo '<!doctype html><html lang="en"><head><meta charset="utf-8">'
        . '<meta name="viewport" content="width=device-width, initial-scale=1">'
        . '<title>' . e($title) . ' · SmartCermat Admin</title>'
        . '<link rel="stylesheet" href="assets/style.css"></head><body>';

    echo '<div class="shell"><aside class="sidebar" id="sidebar">'
        . '<div class="brand"><span class="brand-mark">S</span><span>SmartCermat<small>Admin</small></span></div><nav>';
    foreach ($nav as $key => [$label, $href, $ic]) {
        $count = ($key === 'feedback' && $newFeedback > 0) ? '<span class="nav-count">' . $newFeedback . '</span>' : '';
        echo '<a href="' . e($href) . '" class="nav-link' . ($key === $active ? ' active' : '') . '">'
            . icon($ic) . '<span>' . e($label) . '</span>' . $count . '</a>';
    }
    echo '</nav><form method="post" action="logout.php" class="logout">' . csrf_field()
        . '<div class="who">' . e($admin['display_name'] !== '' ? $admin['display_name'] : $admin['username'])
        . '<small>@' . e($admin['username']) . '</small></div>'
        . '<button class="btn ghost small" type="submit">' . icon('logout') . ' Sign out</button></form></aside>';

    echo '<main class="main"><header class="topbar">'
        . '<button class="menu-btn" type="button" data-toggle="#sidebar" aria-label="Menu">' . icon('menu') . '</button>'
        . '<h1>' . e($title) . '</h1></header><div class="content">';

    foreach (take_flashes() as $f) {
        echo '<div class="flash flash-' . e($f['type']) . '" role="status">' . e($f['message']) . '</div>';
    }
}

function page_footer(): void
{
    echo '</div></main></div><script src="assets/app.js"></script></body></html>';
}

/** Previous / next links for a list. $query is the current filters (without "page"). */
function pagination(int $page, int $pages, array $query = []): string
{
    if ($pages <= 1) {
        return '';
    }
    $link = function (int $p, string $label, bool $enabled) use ($query): string {
        if (!$enabled) {
            return '<span class="page disabled">' . $label . '</span>';
        }
        return '<a class="page" href="?' . e(http_build_query($query + ['page' => $p])) . '">' . $label . '</a>';
    };
    return '<nav class="pagination">' . $link($page - 1, '‹ Previous', $page > 1)
        . '<span class="page-info">Page ' . $page . ' of ' . $pages . '</span>'
        . $link($page + 1, 'Next ›', $page < $pages) . '</nav>';
}

/** The page number from ?page=, at least 1. */
function current_page(): int
{
    return max(1, (int)($_GET['page'] ?? 1));
}

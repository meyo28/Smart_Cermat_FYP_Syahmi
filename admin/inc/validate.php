<?php
declare(strict_types=1);

/**
 * Checks for what admins type in. Each returns an array of problems (empty = OK)
 * or a cleaned value, so pages can show every problem at once.
 */

function valid_username(string $u): bool
{
    return (bool)preg_match('/^[A-Za-z0-9_.-]{3,50}$/', $u);
}

/** @return string[] problems */
function password_problems(string $p): array
{
    $out = [];
    if (mb_strlen($p) < 10) {
        $out[] = 'Use at least 10 characters.';
    }
    if (!preg_match('/[A-Za-z]/', $p) || !preg_match('/\d/', $p)) {
        $out[] = 'Include at least one letter and one number.';
    }
    return $out;
}

/**
 * Loan warning rules. Returns [cleaned array, problems].
 * watch < high <= 1, and the BNPL count is a whole number from 1 to 20.
 */
function clean_loan_thresholds($watch, $high, $count): array
{
    $problems = [];
    $w = is_numeric($watch) ? (float)$watch : null;
    $h = is_numeric($high) ? (float)$high : null;
    $c = is_numeric($count) && (string)(int)$count === (string)$count ? (int)$count : null;

    if ($w === null || $w <= 0 || $w >= 1) {
        $problems[] = '"Watch" must be a share between 1% and 99%.';
    }
    if ($h === null || $h <= 0 || $h > 1) {
        $problems[] = '"High" must be a share between 1% and 100%.';
    }
    if ($w !== null && $h !== null && $w >= $h) {
        $problems[] = '"Watch" must be lower than "High".';
    }
    if ($c === null || $c < 1 || $c > 20) {
        $problems[] = 'The BNPL plan count must be a whole number from 1 to 20.';
    }
    return [['watch' => $w, 'high' => $h, 'bnpl_count' => $c], $problems];
}

/**
 * Plans for the Loans tracker. $rows is a list of
 * ['name' => ..., 'bnpl' => ..., 'installments' => ...].
 * Returns [cleaned list, problems]. Blank rows are dropped.
 */
function clean_loan_providers(array $rows): array
{
    $out = [];
    $problems = [];
    $seen = [];
    foreach ($rows as $r) {
        $name = trim((string)($r['name'] ?? ''));
        if ($name === '') {
            continue;
        }
        if (mb_strlen($name) > 30) {
            $problems[] = "\"$name\" is too long (30 characters at most).";
            continue;
        }
        $key = mb_strtolower($name);
        if (isset($seen[$key])) {
            $problems[] = "\"$name\" is listed twice.";
            continue;
        }
        $seen[$key] = true;

        $n = $r['installments'] ?? '';
        if (!is_numeric($n) || (string)(int)$n !== (string)$n || (int)$n < 1 || (int)$n > 360) {
            $problems[] = "\"$name\": payments must be a whole number from 1 to 360.";
            continue;
        }
        $out[] = ['name' => $name, 'bnpl' => !empty($r['bnpl']), 'installments' => (int)$n];
    }
    if (count($out) < 1) {
        $problems[] = 'Keep at least one plan type.';
    }
    if (count($out) > 12) {
        $problems[] = 'Twelve plan types at most.';
    }
    return [$out, $problems];
}

/** @return string[] problems for an article form */
function article_problems(string $title, string $summary, string $body, string $category, string $lang): array
{
    $out = [];
    if ($title === '' || mb_strlen($title) > 160) {
        $out[] = 'Title is required (160 characters at most).';
    }
    if (mb_strlen($summary) > 300) {
        $out[] = 'Summary is 300 characters at most.';
    }
    if (trim($body) === '') {
        $out[] = 'Write something in the article body.';
    }
    if (mb_strlen($body) > 20000) {
        $out[] = 'The body is too long (20,000 characters at most).';
    }
    if (!in_array($category, ARTICLE_CATEGORIES, true)) {
        $out[] = 'Choose a category from the list.';
    }
    if (!array_key_exists($lang, ARTICLE_LANGUAGES)) {
        $out[] = 'Choose a language from the list.';
    }
    return $out;
}

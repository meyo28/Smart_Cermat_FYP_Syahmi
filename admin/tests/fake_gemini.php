<?php
declare(strict_types=1);

/**
 * A stand-in for Google's Gemini API, used only by the automated tests and for
 * trying the app against this server without spending real quota.
 *
 * The proxy is pointed here with config/config.test.php. This folder is only
 * reachable from this computer (see tests/.htaccess).
 *
 * Special words in the prompt make it misbehave on purpose:
 *   FAKE_FAIL_500 / FAKE_FAIL_429 / FAKE_SLOW
 */

header('Content-Type: application/json; charset=utf-8');

// Like the real API, it refuses requests without the right key.
if (($_SERVER['HTTP_X_GOOG_API_KEY'] ?? '') !== 'TEST_KEY') {
    http_response_code(403);
    echo json_encode(['error' => ['code' => 403, 'message' => 'API key not valid (fake).']]);
    exit;
}

$body = json_decode((string)file_get_contents('php://input'), true);
$text = (string)($body['contents'][0]['parts'][0]['text'] ?? '');
$hasImage = isset($body['contents'][0]['parts'][1]['inline_data']);

if (str_contains($text, 'FAKE_FAIL_500')) {
    http_response_code(500);
    echo json_encode(['error' => ['code' => 500, 'message' => 'fake internal error']]);
    exit;
}
if (str_contains($text, 'FAKE_FAIL_429')) {
    http_response_code(429);
    echo json_encode(['error' => ['code' => 429, 'message' => 'fake quota']]);
    exit;
}
if (str_contains($text, 'FAKE_SLOW')) {
    sleep(2);
}

if ($hasImage) {
    $answer = ['title' => 'Fake Mart', 'amount' => 12.5, 'category' => 'Food'];
} elseif (str_contains($text, 'The user asks:')) {
    $answer = ['answer' => 'Fake coach reply.', 'dataUsed' => ['fake data'], 'limitations' => 'This is a test.'];
} elseif (preg_match('/Note: "(.*)"/', $text, $m)) {
    // Quick entry: pull the first number out of the note.
    $amount = preg_match('/(\d+(?:\.\d+)?)/', $m[1], $n) ? (float)$n[1] : 8.0;
    $answer = [
        'title' => 'Fake Entry', 'amount' => $amount, 'type' => 'expense', 'category' => 'Food',
        'date' => gmdate('Y-m-d'), 'wallet' => null, 'note' => '', 'paymentMethod' => null,
    ];
} else {
    $answer = ['ok' => true];
}

echo json_encode([
    'candidates' => [['content' => ['role' => 'model', 'parts' => [['text' => json_encode($answer)]]]]],
    'usageMetadata' => ['promptTokenCount' => max(1, intdiv(strlen($text), 4)), 'candidatesTokenCount' => 20, 'totalTokenCount' => intdiv(strlen($text), 4) + 20],
]);

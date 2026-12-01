<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/auth.php';

if (current_admin() !== null) {
    redirect('dashboard.php');
}

$error = null;
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    csrf_verify();
    $error = attempt_login((string)($_POST['username'] ?? ''), (string)($_POST['password'] ?? ''));
    if ($error === null) {
        redirect('dashboard.php');
    }
}

header('Content-Type: text/html; charset=utf-8');
header('Cache-Control: no-store');
header("Content-Security-Policy: default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; script-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'self'");
?>
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Sign in · SmartCermat Admin</title>
  <link rel="stylesheet" href="assets/style.css">
</head>
<body>
  <div class="login-wrap">
    <form class="card login-card" method="post" action="login.php" autocomplete="on">
      <div class="brand"><span class="brand-mark">S</span><span>SmartCermat<small>Admin</small></span></div>
      <h2>Sign in</h2>
      <p class="sub">Manage learning content, app settings and AI usage.</p>
      <?php if ($error !== null): ?>
        <div class="flash flash-error" role="alert"><?= e($error) ?></div>
      <?php endif; ?>
      <?= csrf_field() ?>
      <div class="field">
        <label for="username">Username</label>
        <input type="text" id="username" name="username" value="<?= e($_POST['username'] ?? '') ?>" autocomplete="username" required autofocus>
      </div>
      <div class="field">
        <label for="password">Password</label>
        <input type="password" id="password" name="password" autocomplete="current-password" required>
      </div>
      <button class="btn" type="submit" style="width:100%">Sign in</button>
    </form>
  </div>
</body>
</html>

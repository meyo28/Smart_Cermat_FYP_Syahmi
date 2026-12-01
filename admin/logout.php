<?php
declare(strict_types=1);
require_once __DIR__ . '/inc/auth.php';

// Signing out is a POST with a CSRF token, so another site cannot sign you out.
if (($_SERVER['REQUEST_METHOD'] ?? '') === 'POST') {
    csrf_verify();
    $admin = current_admin();
    if ($admin) {
        audit('logout', 'Signed out', $admin);
    }
    sign_out();
}
redirect('login.php');

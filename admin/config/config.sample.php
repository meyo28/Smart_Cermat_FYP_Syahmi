<?php
// Copy to config.local.php (setup.php does this for you). Never commit
// config.local.php: it holds the database password and the Gemini key.
return [
    'db' => [
        'host' => '127.0.0.1',
        'port' => 3306,
        'name' => 'smartcermat_admin',
        'user' => 'smartcermat',
        'pass' => '',
    ],

    // Mixed into the hash of each app install id. Keep it secret and do not
    // change it later (old feedback and usage rows would stop matching).
    'install_salt' => 'CHANGE_ME',

    // Your Google AI Studio key. Used by api/gemini.php; it never leaves the server.
    'gemini_api_key' => '',

    // Leave empty to call Google. (Tests point this at a local fake.)
    'gemini_base_url' => '',

    'timezone' => 'Asia/Kuala_Lumpur',
];

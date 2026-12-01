<?php
declare(strict_types=1);

/**
 * Names, defaults and limits for everything an admin can change.
 * A setting that is missing from the database falls back to these.
 */

const ARTICLE_CATEGORIES = [
    'Money Basics',
    'Budgeting',
    'Saving',
    'BNPL & Loans',
    'Scams & Safety',
    'Other',
];

const ARTICLE_LANGUAGES = [
    'en' => 'English',
    'ms' => 'Bahasa Malaysia',
];

const FEEDBACK_CATEGORIES = ['bug', 'idea', 'other'];

function default_settings(): array
{
    return [
        // The AI proxy (api/gemini.php).
        'ai_enabled'      => '1',
        'ai_hourly_limit' => '40',    // requests per app install per hour
        'ai_daily_limit'  => '2000',  // requests for everyone per day
        'ai_models'       => json_encode(['gemini-3.5-flash-lite', 'gemini-3.6-flash']),

        // Loan & BNPL warnings in the app: share of income that is "watch"
        // and "high", and how many BNPL plans at once is too many.
        'loan_thresholds' => json_encode(['watch' => 0.20, 'high' => 0.35, 'bnpl_count' => 3]),

        // Plans the app offers in the Loans tracker.
        'loan_providers'  => json_encode([
            ['name' => 'Atome',          'bnpl' => true,  'installments' => 3],
            ['name' => 'SPayLater',      'bnpl' => true,  'installments' => 3],
            ['name' => 'Grab PayLater',  'bnpl' => true,  'installments' => 3],
            ['name' => 'Bank financing', 'bnpl' => false, 'installments' => 12],
            ['name' => 'Other',          'bnpl' => false, 'installments' => 6],
        ]),

        // Shared secret the app sends with every request (set by setup).
        'app_token'       => '',
    ];
}

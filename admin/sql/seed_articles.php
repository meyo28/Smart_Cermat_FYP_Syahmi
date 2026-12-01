<?php
declare(strict_types=1);

/**
 * Starter articles for the app's Learn section. setup.php loads these once.
 *
 * Body format (same as the app and the admin preview understand):
 *   blank line = new paragraph    "## text" = heading
 *   "- text" = bullet             **text** = bold
 *
 * The advice here is general and avoids rates and rules that change over time.
 */
return [
    // ---------------------------------------------------------------- English
    [
        'title'      => 'BNPL: handy, until it is not',
        'summary'    => 'Buy now, pay later splits a purchase into small payments. Here is how to use it without getting stuck.',
        'category'   => 'BNPL & Loans',
        'language'   => 'en',
        'sort_order' => 10,
        'body'       => <<<'TXT'
Buy now, pay later (BNPL) lets you split a purchase into a few smaller payments. Atome, SPayLater and Grab PayLater are popular examples. If you pay on time it can cost nothing extra, which is why it feels so easy.

## Where it goes wrong

- Each plan looks small, but **several plans at once add up** to a big monthly bill.
- Late payments can bring fees, and some plans report to your credit record.
- It makes things you cannot afford in cash feel affordable.

## A simple test before you tap "pay later"

Ask: **could I pay the full price today without touching my emergency money?** If the answer is no, wait.

## Keep it under control

- Write every plan down in one place. The Loans tracker in SmartCermat does this and reminds you before each due date.
- Many advisers suggest keeping all instalments below about **30% of your monthly income**.
- Finish one plan before starting the next.
TXT,
    ],
    [
        'title'      => 'The 50/30/20 rule, made simple',
        'summary'    => 'A starting point for splitting your money between needs, wants and saving.',
        'category'   => 'Budgeting',
        'language'   => 'en',
        'sort_order' => 20,
        'body'       => <<<'TXT'
The 50/30/20 rule is an easy way to start a budget. After tax, aim to split your income like this:

- **50% needs**: rent, food at home, transport, bills, minimum loan payments.
- **30% wants**: eating out, shopping, streaming, trips.
- **20% saving and extra debt payments**: emergency fund, goals, paying loans faster.

## Make it fit your life

Nobody's month is exactly 50/30/20. If your rent is high you might need 60/20/20 for now. The point is to **decide the split on purpose** instead of finding out at the end of the month.

## Try it this week

- Add your monthly income in your Profile.
- Set a budget for the category you overspend on most.
- Check Reports at the end of the month and adjust.
TXT,
    ],
    [
        'title'      => 'Start an emergency fund with RM 500',
        'summary'    => 'A small cushion stops a surprise bill from becoming a loan.',
        'category'   => 'Saving',
        'language'   => 'en',
        'sort_order' => 30,
        'body'       => <<<'TXT'
An emergency fund is money you keep for surprises: a phone repair, a medical bill, a gap between jobs. Without one, a surprise often turns into a loan.

## Start small

Your first target does not have to be big. **RM 500** is enough to cover many small emergencies. Once you reach it, aim for one month of basic expenses, then slowly build towards three months.

## How to build it

- Make a separate wallet or a savings goal so it does not get mixed with spending money.
- Move money **the day you are paid**, even if it is RM 20.
- Top it up with extra income such as allowance, bonuses or part-time pay.

## Keep it for real emergencies

A sale is not an emergency. If you do use it, refill it before you spend on wants again.
TXT,
    ],
    [
        'title'      => 'Flat rate vs reducing balance: why the same number costs more',
        'summary'    => 'Two loans can quote the same percentage and still cost very different amounts.',
        'category'   => 'BNPL & Loans',
        'language'   => 'en',
        'sort_order' => 40,
        'body'       => <<<'TXT'
Loans often quote an interest "rate", but the way it is calculated changes the real cost.

## Flat rate

Interest is worked out on the **original amount for the whole period**, even though you keep paying the loan down. You pay interest on money you no longer owe.

## Reducing balance

Interest is worked out on **what you still owe**. As the balance drops, so does the interest.

## Why it matters

At the same quoted percentage, a flat-rate loan costs more. The real (effective) rate of a flat-rate loan can be close to **double** the number in the advert.

## Compare before you sign

Use the Loan Calculator in SmartCermat to see the same loan under flat and reducing rates side by side. Always ask for the **total amount you will pay back**, not only the monthly figure.
TXT,
    ],
    [
        'title'      => 'Spot the scam before it spots you',
        'summary'    => 'Scammers copy banks, police and delivery companies. These warning signs help you stop in time.',
        'category'   => 'Scams & Safety',
        'language'   => 'en',
        'sort_order' => 50,
        'body'       => <<<'TXT'
Scammers pretend to be banks, the police, couriers or a friend in trouble. They want you to act before you think.

## Warning signs

- **Pressure and urgency**: "Your account will be closed today."
- Someone asks for your **OTP/TAC, PIN or password**. A real bank never does.
- A call about a parcel, fine or case, then a "transfer to a safe account".
- Returns that are too good to be true.
- Links in messages that ask you to log in.

## What to do

- **Stop. Hang up.** Do not click the link.
- Call the bank or company using the number on their official website or your card, not the number that contacted you.
- If you already paid or shared details, **call your bank immediately** and report it. Malaysia's National Scam Response Centre (997) helps with this; check the latest details on the official site.

Talk to someone you trust before sending money. A few minutes of doubt is cheap.
TXT,
    ],
    [
        'title'      => 'Small spending adds up',
        'summary'    => 'Tracking every ringgit for a month shows where your money really goes.',
        'category'   => 'Budgeting',
        'language'   => 'en',
        'sort_order' => 60,
        'body'       => <<<'TXT'
Coffee, snacks, top-ups and delivery fees feel too small to matter, but a few ringgit a day can be hundreds a month.

## A 30-day experiment

- Log **every** purchase for a month. Speak or Type makes it quick: just say "teh ais 3 ringgit".
- At the end, open Reports and look at your top three categories.
- Pick one category and set a monthly budget for it.

## Do not aim for perfect

You are not trying to cut everything you enjoy. You are choosing what is worth your money, and spending less on what is not.
TXT,
    ],
    [
        'title'      => 'Pay on time: how to avoid late fees',
        'summary'    => 'Missed due dates cost money and stress. A few habits keep you ahead of them.',
        'category'   => 'BNPL & Loans',
        'language'   => 'en',
        'sort_order' => 70,
        'body'       => <<<'TXT'
Late fees and missed payments are the most avoidable cost of loans and BNPL.

## Habits that help

- **Set reminders** for every due date. SmartCermat can remind you before each plan is due.
- Pay **a day or two early**, so a delay at the bank does not make you late.
- Keep a small cushion in the wallet you pay from.
- Line up due dates with payday where you can.

## If you cannot pay

Contact the provider **before** the due date. Many will talk about options, and early contact usually goes better than silence.
TXT,
    ],
    [
        'title'      => 'Your first month with a budget: a checklist',
        'summary'    => 'Five small steps that make budgeting stick.',
        'category'   => 'Money Basics',
        'language'   => 'en',
        'sort_order' => 80,
        'body'       => <<<'TXT'
Budgeting is a habit, not a test. Start with these five steps:

- **Know your income.** Add it to your Profile, including allowance and part-time pay.
- **List fixed costs.** Rent, phone, loans and subscriptions.
- **Set a spending limit** for one or two categories that run away from you.
- **Create one savings goal**, even a small one.
- **Review once a week.** Five minutes in Reports is enough.

Missing a day does not matter. Just carry on.
TXT,
    ],

    // ------------------------------------------------------- Bahasa Malaysia
    [
        'title'      => 'BNPL: mudah, sehingga ia menjadi beban',
        'summary'    => 'Beli sekarang, bayar kemudian memecahkan bayaran kepada ansuran kecil. Ini cara guna tanpa terperangkap.',
        'category'   => 'BNPL & Loans',
        'language'   => 'ms',
        'sort_order' => 10,
        'body'       => <<<'TXT'
Beli sekarang, bayar kemudian (BNPL) membolehkan anda membahagikan pembelian kepada beberapa bayaran kecil. Atome, SPayLater dan Grab PayLater ialah contoh yang popular. Jika dibayar tepat pada masanya, ia mungkin tiada kos tambahan, sebab itu ia kelihatan mudah.

## Bila ia jadi masalah

- Setiap pelan nampak kecil, tetapi **beberapa pelan serentak** menjadikan bil bulanan besar.
- Bayaran lewat boleh dikenakan caj, dan sesetengah pelan dilaporkan kepada rekod kredit.
- Ia membuat barang yang tidak mampu dibeli tunai terasa mampu.

## Ujian mudah sebelum tekan "bayar kemudian"

Tanya diri: **bolehkah saya bayar harga penuh hari ini tanpa menyentuh duit kecemasan?** Jika tidak, tunggu dahulu.

## Kawal dengan baik

- Catat semua pelan di satu tempat. Penjejak Pinjaman dalam SmartCermat membantu dan mengingatkan anda sebelum tarikh bayaran.
- Ramai penasihat mencadangkan jumlah ansuran tidak melebihi kira-kira **30% pendapatan bulanan**.
- Habiskan satu pelan sebelum memulakan yang lain.
TXT,
    ],
    [
        'title'      => 'Peraturan 50/30/20 dengan mudah',
        'summary'    => 'Titik permulaan untuk membahagikan wang antara keperluan, kehendak dan simpanan.',
        'category'   => 'Budgeting',
        'language'   => 'ms',
        'sort_order' => 20,
        'body'       => <<<'TXT'
Peraturan 50/30/20 ialah cara mudah untuk memulakan bajet. Selepas cukai, bahagikan pendapatan anda begini:

- **50% keperluan**: sewa, makanan di rumah, pengangkutan, bil, bayaran minimum pinjaman.
- **30% kehendak**: makan di luar, membeli-belah, langganan, percutian.
- **20% simpanan dan bayaran hutang tambahan**: dana kecemasan, matlamat, melunaskan pinjaman lebih cepat.

## Sesuaikan dengan hidup anda

Tiada bulan yang tepat 50/30/20. Jika sewa tinggi, mungkin 60/20/20 buat masa ini. Yang penting ialah **anda memutuskan pembahagian itu dengan sengaja**, bukan mengetahuinya pada hujung bulan.

## Cuba minggu ini

- Masukkan pendapatan bulanan anda dalam Profil.
- Tetapkan bajet untuk kategori yang paling anda belanjakan berlebihan.
- Semak Laporan pada hujung bulan dan laraskan.
TXT,
    ],
    [
        'title'      => 'Kenali penipuan sebelum anda menjadi mangsa',
        'summary'    => 'Penipu menyamar sebagai bank, polis dan syarikat kurier. Tanda amaran ini membantu anda berhenti tepat pada masanya.',
        'category'   => 'Scams & Safety',
        'language'   => 'ms',
        'sort_order' => 30,
        'body'       => <<<'TXT'
Penipu menyamar sebagai pihak bank, polis, kurier atau rakan yang dalam kesusahan. Mereka mahu anda bertindak sebelum sempat berfikir.

## Tanda amaran

- **Tekanan dan gesaan**: "Akaun anda akan ditutup hari ini."
- Seseorang meminta **OTP/TAC, PIN atau kata laluan**. Bank sebenar tidak pernah meminta.
- Panggilan tentang bungkusan, saman atau kes, kemudian disuruh "pindah wang ke akaun selamat".
- Pulangan yang terlalu baik untuk jadi kenyataan.
- Pautan dalam mesej yang meminta anda log masuk.

## Apa yang perlu dibuat

- **Berhenti. Letak telefon.** Jangan klik pautan.
- Hubungi bank atau syarikat melalui nombor di laman web rasmi atau kad anda, bukan nombor yang menghubungi anda.
- Jika sudah membayar atau berkongsi maklumat, **hubungi bank anda dengan segera** dan buat laporan. Pusat Respons Scam Kebangsaan (NSRC) di 997 boleh membantu; semak maklumat terkini di laman rasmi.

Berbincanglah dengan orang yang anda percayai sebelum menghantar wang.
TXT,
    ],
    [
        'title'      => 'Kadar rata vs baki berkurangan: kenapa nombor sama kosnya lebih',
        'summary'    => 'Dua pinjaman boleh menyebut peratusan yang sama tetapi kos sebenar jauh berbeza.',
        'category'   => 'BNPL & Loans',
        'language'   => 'ms',
        'sort_order' => 40,
        'body'       => <<<'TXT'
Pinjaman sering menyebut "kadar" faedah, tetapi cara pengiraan mengubah kos sebenar.

## Kadar rata

Faedah dikira atas **jumlah asal untuk seluruh tempoh**, walaupun anda terus membayar pinjaman itu. Anda membayar faedah untuk wang yang sudah tidak anda hutang.

## Baki berkurangan

Faedah dikira atas **baki yang masih anda hutang**. Apabila baki turun, faedah pun turun.

## Kenapa ini penting

Pada peratusan yang sama, pinjaman kadar rata lebih mahal. Kadar sebenar (efektif) pinjaman kadar rata boleh menghampiri **dua kali ganda** nombor dalam iklan.

## Bandingkan sebelum tandatangan

Gunakan Kalkulator Pinjaman dalam SmartCermat untuk melihat pinjaman yang sama di bawah kadar rata dan baki berkurangan. Sentiasa tanya **jumlah penuh yang akan dibayar balik**, bukan hanya angka bulanan.
TXT,
    ],
];

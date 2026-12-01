import '../models/remote_models.dart';

/// Articles that ship inside the app, shown until the app has downloaded the
/// server's own. They let the Learn section work with no server and no network.
/// Their ids are negative so they can never clash with a server article.
const List<Article> starterArticles = [
  Article(
    id: -1,
    title: 'BNPL: handy, until it is not',
    summary:
        'Buy now, pay later splits a purchase into small payments. Here is how to use it without getting stuck.',
    category: 'BNPL & Loans',
    language: 'en',
    sortOrder: 10,
    body: '''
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
''',
  ),
  Article(
    id: -2,
    title: 'The 50/30/20 rule, made simple',
    summary: 'A starting point for splitting your money between needs, wants and saving.',
    category: 'Budgeting',
    language: 'en',
    sortOrder: 20,
    body: '''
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
''',
  ),
  Article(
    id: -3,
    title: 'Spot the scam before it spots you',
    summary:
        'Scammers copy banks, police and delivery companies. These warning signs help you stop in time.',
    category: 'Scams & Safety',
    language: 'en',
    sortOrder: 50,
    body: '''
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
- If you already paid or shared details, **call your bank immediately** and report it.

Talk to someone you trust before sending money. A few minutes of doubt is cheap.
''',
  ),
  Article(
    id: -4,
    title: 'BNPL: mudah, sehingga ia menjadi beban',
    summary:
        'Beli sekarang, bayar kemudian memecahkan bayaran kepada ansuran kecil. Ini cara guna tanpa terperangkap.',
    category: 'BNPL & Loans',
    language: 'ms',
    sortOrder: 10,
    body: '''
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
''',
  ),
];

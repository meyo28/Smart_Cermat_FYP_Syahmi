# SmartCermat: semua untuk diisi di Play Console

Dikemas kini **15 Disember 2026**. Salin jawapan di bawah ke Play Console.
Dokumen ini menggantikan bahagian **Data safety** dalam `play-console-answers.md`,
yang ditulis sebelum sync Firebase ditambah dan sudah lapuk.

## 0. Maklumat tetap

| Perkara | Nilai |
| --- | --- |
| Nama app | **SmartCermat** |
| Package name | `com.smartcermat.app` (tidak boleh ditukar selepas muat naik pertama) |
| Fail untuk dimuat naik | `C:\xampp\htdocs\FYP1\smartfinance\build\app\outputs\bundle\release\app-release.aab` |
| Versi | `1.0.0` (versionCode 1) |
| URL dasar privasi | `https://meyo28.github.io/Smart_Cermat_FYP_Syahmi/privacy.html` |
| URL padam akaun | `https://meyo28.github.io/Smart_Cermat_FYP_Syahmi/privacy.html#delete` |
| Laman web (pilihan) | `https://meyo28.github.io/Smart_Cermat_FYP_Syahmi/` |
| E-mel hubungan | `khairinsyahmi0208@gmail.com` (sama seperti dalam dasar privasi) |
| Kategori | **Finance** |
| Jenis | App (bukan permainan), **Percuma** |

## 1. Sebelum anda muat naik: perkara yang mesti betul

1. **`.aab` mesti dibina dengan arahan ini** (ada ID klien Google, kalau tidak butang
   *Continue with Google* tidak muncul dan sync tidak boleh dipakai):

   ```
   flutter build appbundle --release ^
     --dart-define=API_BASE=https://smartcermat-jp.japaneast.cloudapp.azure.com/admin/api ^
     --dart-define=APP_TOKEN=<token semasa dari panel> ^
     --dart-define=GOOGLE_SERVER_CLIENT_ID=476288981908-s2sn08rptf0nf2cdfolrsa71ft3ket17.apps.googleusercontent.com
   ```

   ID klien itu diambil daripada `google-services.json` (klien jenis web). Ia bukan
   rahsia. **Sahkan** di Google Cloud Console → APIs & Services → Credentials bahawa
   ia ialah *Web client* yang anda mahu, dan cuba log masuk Google sekali di emulator
   sebelum memuat naik.
2. **Kunci Gemini mesti pada tahap berbayar** (Cloud Billing dihidupkan di Google AI
   Studio). Pada tahap percuma, Google boleh menggunakan prompt untuk menambah baik
   produknya. Kalau begitu, Google dikira pihak ketiga dan jawapan Data safety di
   bawah ("Dikongsi: Tidak") menjadi salah. Tetapkan juga had bayaran.
3. **Sandarkan kunci muat naik** (`C:\Users\khair\smartcermat-keys\upload-keystore.jks`
   dan kata laluannya) di dua tempat lain.
4. Kalau anda menggunakan akaun yang dijemput, pastikan penyelia memberi anda
   kebenaran mencipta dan melancarkan keluaran ujian.

## 2. Store listing (Main store listing)

**App name** (maks 30): `SmartCermat`

**Short description** (maks 80). Bahasa Inggeris:
```
Track spending, budgets and BNPL, with an AI money coach for Malaysian youth.
```
Bahasa Malaysia:
```
Jejak belanja, bajet & BNPL dengan jurulatih wang AI untuk belia Malaysia.
```

**Full description** (maks 4000), Bahasa Inggeris:
```
SmartCermat helps young Malaysians understand and manage their money.

TRACK EVERYTHING
• Record income and spending in seconds, by wallet (cash, e-wallet, bank, card)
• Set monthly budgets and savings goals, and see where your money goes with simple charts
• Keep several wallets and see each balance at a glance

SPEAK OR TYPE
Just say or type "lunch RM12" or "makan nasi lemak 8 ringgit". SmartCermat turns it into a transaction in English, Bahasa Malaysia or a mix of both.

SCAN RECEIPTS
Take a photo of a receipt and SmartCermat fills in the shop, amount and category for you.

AI MONEY COACH
Ask questions about your own spending, such as "Where did most of my money go this month?", and get short, friendly answers in your language. The coach can also use your loan and BNPL plans to point out risks, for education only.

LOANS & BNPL TRACKER
Record loans and Buy Now Pay Later plans (for example Atome and SPayLater), see what is left to pay, and get reminders before instalments are due. SmartCermat does not offer, arrange or advertise loans.

LEARN
Short, practical articles on budgeting, saving, BNPL and loans, and spotting scams, in English and Bahasa Malaysia.

YOUR DATA, YOUR CHOICE
• No ads, no tracking and no analytics tools. We never sell your data.
• With a username and password account, everything stays on your phone.
• With Continue with Google, your records are also backed up to a private space in the cloud so you can move to a new phone. Only you can read them.
• AI features are optional and only send what is needed for each request.
• Delete your account and all its data any time in More > Delete Account.

Export a monthly PDF statement, choose from three looks (Neon Dark, Midnight, Light), and use the app in English or Bahasa Malaysia.

SmartCermat is a Final Year Project at Universiti Teknikal Malaysia Melaka (UTeM). It gives educational guidance, not licensed financial advice.

Questions or feedback? khairinsyahmi0208@gmail.com
```

Bahasa Malaysia (untuk terjemahan store listing, pilihan):
```
SmartCermat membantu belia Malaysia memahami dan mengurus wang mereka.

JEJAK SEMUANYA
• Rekod pendapatan dan perbelanjaan dalam beberapa saat, mengikut dompet (tunai, e-dompet, bank, kad)
• Tetapkan bajet bulanan dan sasaran simpanan, dan lihat ke mana wang anda pergi melalui carta ringkas
• Simpan beberapa dompet dan lihat baki setiap satu dengan mudah

CAKAP ATAU TAIP
Sebut atau taip "makan nasi lemak 8 ringgit" atau "lunch RM12". SmartCermat menukarnya menjadi transaksi dalam Bahasa Malaysia, Inggeris atau campuran kedua-duanya.

IMBAS RESIT
Ambil gambar resit dan SmartCermat mengisi nama kedai, jumlah dan kategori untuk anda.

JURULATIH WANG AI
Tanya tentang perbelanjaan anda sendiri, contohnya "Ke mana kebanyakan wang saya pergi bulan ini?", dan dapat jawapan ringkas yang mesra dalam bahasa anda. Jurulatih ini juga boleh menggunakan pelan pinjaman dan BNPL anda untuk menunjukkan risiko, untuk pendidikan sahaja.

PENJEJAK PINJAMAN & BNPL
Rekod pinjaman dan pelan Beli Sekarang Bayar Kemudian (contohnya Atome dan SPayLater), lihat baki yang tinggal dan terima peringatan sebelum ansuran tiba. SmartCermat tidak menawar, mengatur atau mengiklankan pinjaman.

BELAJAR
Artikel pendek dan praktikal tentang bajet, simpanan, BNPL dan pinjaman, serta cara mengenali penipuan, dalam Bahasa Malaysia dan Inggeris.

DATA ANDA, PILIHAN ANDA
• Tiada iklan, tiada penjejakan dan tiada alat analitik. Kami tidak menjual data anda.
• Dengan akaun nama pengguna dan kata laluan, semuanya kekal di telefon anda.
• Dengan Continue with Google, rekod anda juga disandarkan ke ruang peribadi di awan supaya anda boleh bertukar telefon. Hanya anda boleh membacanya.
• Ciri AI adalah pilihan dan hanya menghantar apa yang diperlukan bagi setiap permintaan.
• Padam akaun dan semua datanya pada bila-bila masa di More > Delete Account.

Eksport penyata PDF bulanan, pilih antara tiga rupa (Neon Dark, Midnight, Light), dan guna app dalam Bahasa Malaysia atau Inggeris.

SmartCermat ialah Projek Tahun Akhir di Universiti Teknikal Malaysia Melaka (UTeM). Ia memberi panduan pendidikan, bukan nasihat kewangan berlesen.

Soalan atau maklum balas? khairinsyahmi0208@gmail.com
```

**Grafik:**

| Aset | Spesifikasi | Status |
| --- | --- | --- |
| Ikon app | 512 × 512 PNG, maks 1 MB | Sudah disediakan: `docs/play-store/icon-512.png` |
| Feature graphic | 1024 × 500 PNG/JPG, tanpa kelegapan | Anda perlu buat (cth. di Canva dengan logo + tajuk "AI money coach for Malaysian youth") |
| Tangkap skrin telefon | Sekurang-kurangnya 2, maks 8; 16:9 atau 9:16; sisi 320–3840 px | Ambil dari emulator. Cadangan: Home, Tambah transaksi (Speak or Type), AI Coach, Bajet, Loans & BNPL, Learn |

Jangan tunjuk data peribadi sebenar dalam tangkap skrin. Guna data contoh.

## 3. App content (Dashboard → Set up your app)

| Bahagian | Jawapan |
| --- | --- |
| **Privacy policy** | URL dasar privasi di atas |
| **App access** | *All functionality is available without special access.* Pengulas boleh membuat akaun di skrin log masuk. Tiada akaun ujian diperlukan |
| **Ads** | **No**, app tidak mengandungi iklan |
| **Content rating** | Kategori **Utility, Productivity, Communication or Other**. Keganasan, seks, bahasa kasar, dadah, judi: **No**. Pengguna berinteraksi atau bertukar kandungan: **No** (AI Coach hanya antara pengguna dan AI). Kongsi lokasi: **No**. Pembelian digital: **No**. Jangkaan: Everyone / PEGI 3 |
| **Target audience** | **18 and over** sahaja. Tidak menarik kanak-kanak secara tidak sengaja: **No** |
| **Data safety** | Lihat bahagian 4 |
| **Government app** / **News app** / **COVID-19** / **Health apps** | **No** untuk semua |
| **Financial features** | Pilih hanya **Personal finance → budgeting / money management / financial education**. **Jangan** pilih pinjaman peribadi atau memudahkan pinjaman. Kalau diminta penjelasan: *SmartCermat does not offer, arrange or advertise loans. Its Loans & BNPL page is a tracker where users record loans they already have, and the Loan Calculator only estimates instalments for education.* |
| **Advertising ID** | **No** (tiada iklan atau SDK analitik) |
| **Sensitive permissions** | Tiada deklarasi diperlukan: tiada kebenaran SMS, lokasi, latar belakang atau alarm tepat |

## 4. Data safety (dikemas kini untuk Firebase sync)

### Soalan umum

| Soalan | Jawapan |
| --- | --- |
| Adakah app mengumpul atau berkongsi jenis data pengguna yang diperlukan? | **Yes** |
| Adakah semua data disulitkan semasa penghantaran? | **Yes** (HTTPS sahaja) |
| Adakah anda menyediakan cara untuk pengguna meminta data dipadam? | **Yes** |
| URL padam akaun | `https://meyo28.github.io/Smart_Cermat_FYP_Syahmi/privacy.html#delete` |
| Pembuatan akaun | **Yes**: nama pengguna dan kata laluan, **dan** OAuth (Continue with Google) |

Untuk **setiap** jenis data di bawah: **Dikongsi = No** (Google Gemini dan Firebase
bertindak sebagai pembekal perkhidmatan anda), **Diproses secara sementara = No**.

> Anggapan "Dikongsi = No" untuk Gemini hanya sah pada **tahap berbayar** (lihat
> bahagian 1, nombor 2).

### Jenis data yang diisytiharkan

| Jenis data (nama dalam Play) | Apa dalam SmartCermat | Wajib / pilihan | Tujuan |
| --- | --- | --- | --- |
| **Personal info → Name** | Nama daripada akaun Google, nama profil (sync, hanya akaun Google) | Pilihan | App functionality, Account management |
| **Personal info → Email address** | E-mel akaun Google (Firebase Authentication) | Pilihan | App functionality, Account management |
| **Personal info → User IDs** | ID akaun Google/Firebase; kod pemasangan rawak (disimpan terhash di server) | Pilihan | App functionality, Account management, Fraud prevention, security and compliance |
| **Financial info → Purchase history** | Transaksi (tarikh, tajuk, kategori, jumlah) yang disync atau dihantar kepada AI; butiran belanja dalam Speak or Type dan Scan Receipt | Pilihan | App functionality |
| **Financial info → Other financial info** | Dompet dan baki, bajet, sasaran, pelan pinjaman/BNPL, pendapatan bulanan (sync dan AI Coach) | Pilihan | App functionality |
| **Photos and videos → Photos** | Foto resit untuk Scan Receipt (dihantar kepada AI, tidak disimpan di server). Foto resit dan profil tidak disync | Pilihan | App functionality |
| **App activity → Other user-generated content** | Soalan AI Coach, teks Speak or Type, mesej dan penilaian maklum balas | Pilihan | App functionality, Developer communications |
| **App activity → App interactions** | Server merekod bagi setiap pemasangan: masa, ciri AI, model, hasil, bilangan token | Wajib (bila AI digunakan) | Analytics, Fraud prevention, security and compliance |

**Jangan isytihar:** Audio/rakaman suara (perkhidmatan pertuturan telefon menukar suara
kepada teks, app hanya terima teks), Lokasi, Kenalan, Kalendar, Mesej, Kesihatan,
Sejarah web, Crash logs/diagnostik (tiada alat pelaporan ranap), dan Advertising ID.

### Amalan keselamatan

- Data disulitkan semasa penghantaran: **Yes**
- Pengguna boleh meminta pemadaman: **Yes** (More → Delete Account dalam app)
- Komited kepada Play Families Policy: **No**
- Semakan keselamatan bebas: **No**

## 5. Muat naik dan ujian

1. **Test and release → Testing → Closed testing → Create track → Create new release**
2. Terima **Play App Signing**, muat naik `.aab`.
3. **Release name:** `1.0.0 (1)`
4. **Release notes:**
```
<en-US>
First release of SmartCermat: track spending and budgets, Speak or Type entry, receipt scanning, an AI money coach, a loans and BNPL tracker, and learning articles.
</en-US>
<ms>
Keluaran pertama SmartCermat: jejak perbelanjaan dan bajet, kemasukan Cakap atau Taip, imbas resit, jurulatih wang AI, penjejak pinjaman dan BNPL, serta artikel pembelajaran.
</ms>
```
5. Tab **Testers**: cipta senarai e-mel penguji (akaun Google) dan simpan. Salin pautan
   penyertaan.
6. **Send for review**.

Akaun peribadi baharu biasanya mesti ada **12 penguji aktif selama 14 hari berturut-turut**
sebelum memohon akses produksi. Semak syarat semasa di Dashboard → *Apply for production*.

**Mesej untuk penguji** (hantar bersama pautan penyertaan):
```
Hi! Please help test SmartCermat, my UTeM final year project.
1. Open this link and tap "Become a tester": <PAUTAN PENYERTAAN>
2. Install the app from Google Play and use it for a few minutes. Try adding a transaction, the AI Coach and the Learn tab.
3. Keep it installed for the next 14 days, and use it now and then.
Feedback: More > Send feedback in the app. Thank you!
```
```
Hai! Tolong uji SmartCermat, projek tahun akhir saya di UTeM.
1. Buka pautan ini dan tekan "Become a tester": <PAUTAN PENYERTAAN>
2. Pasang app dari Google Play dan guna beberapa minit. Cuba tambah transaksi, AI Coach dan tab Learn.
3. Biarkan app terpasang selama 14 hari ke depan dan guna sekali sekala.
Maklum balas: More > Send feedback dalam app. Terima kasih!
```

## 6. Selepas muat naik pertama (jangan langkau)

Pengguna Play Store memuat turun salinan yang **ditandatangani semula oleh Google**.
Kunci itu mesti didaftarkan, kalau tidak *Continue with Google* gagal untuk semua
orang yang memasang dari Play Store.

1. Play Console → **Test and release → App integrity → App signing**. Salin **SHA-1** dan
   **SHA-256** bagi *App signing key certificate*.
2. **Google Cloud Console** → Credentials → Create credentials → OAuth client ID →
   Android. Nama `SmartCermat (Play)`, package `com.smartcermat.app`, tampal SHA-1 itu.
3. **Firebase Console** → Project settings → app Android `com.smartcermat.app` →
   **Add fingerprint**. Tambah SHA-1 dan SHA-256 itu.
4. Kalau Firebase meminta, muat turun `google-services.json` baharu ke
   `smartfinance/android/app/` dan bina semula (naikkan nombor selepas `+` dalam
   `pubspec.yaml` kerana Play menolak versionCode yang sama).
5. Uji log masuk Google pada telefon yang memasang app dari Play (pautan ujian).

SHA-1 kunci muat naik anda (sudah didaftarkan mengikut `google-sign-in-setup.md`):
`92:06:06:75:76:B8:A2:1E:50:BB:7B:64:01:1D:45:5E:2D:79:D3:DE`

## 7. Senarai semak akhir

- [ ] `.aab` dibina dengan ketiga-tiga `--dart-define` (API_BASE, APP_TOKEN, GOOGLE_SERVER_CLIENT_ID)
- [ ] Log masuk Google diuji di emulator
- [ ] Kunci Gemini berbayar, dengan had bayaran
- [ ] Kata laluan admin panel ditukar; token ditukar selepas ditampal dalam sembang
- [ ] Kunci muat naik disandarkan di dua tempat
- [ ] Store listing, grafik dan sekurang-kurangnya 2 tangkap skrin siap
- [ ] Semua bahagian *Set up your app* bertanda hijau
- [ ] Selepas muat naik: SHA-1 Play App Signing didaftarkan (bahagian 6)
- [ ] VM Azure lama di East Asia dipadam

import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/services/quick_entry.dart';

void main() {
  group('QuickEntry.parseOffline', () {
    test('Malay food expense with ringgit', () {
      final r = QuickEntry.parseOffline('makan nasi lemak 8 ringgit')!;
      expect(r.amount, 8);
      expect(r.isIncome, false);
      expect(r.category, 'Food');
      expect(r.title, 'Makan Nasi Lemak');
    });

    test('RM prefix with decimals', () {
      final r = QuickEntry.parseOffline('grab ke kelas RM12.50')!;
      expect(r.amount, 12.5);
      expect(r.category, 'Transport');
    });

    test('grabfood is food, not transport', () {
      final r = QuickEntry.parseOffline('grabfood 23 ringgit')!;
      expect(r.category, 'Food');
    });

    test('income: gaji part time', () {
      final r = QuickEntry.parseOffline('dapat gaji part time 350')!;
      expect(r.isIncome, true);
      expect(r.amount, 350);
      expect(r.category, 'Salary');
    });

    test('PTPTN income', () {
      final r = QuickEntry.parseOffline('ptptn masuk rm 2000')!;
      expect(r.isIncome, true);
      expect(r.category, 'PTPTN');
    });

    test('semalam moves date to yesterday', () {
      final r = QuickEntry.parseOffline('semalam beli buku 30 ringgit')!;
      final y = DateTime.now().subtract(const Duration(days: 1));
      expect(r.date.day, y.day);
      expect(r.category, 'Education'); // specific word beats generic "beli"
    });

    test('beli on its own falls back to Shopping', () {
      final r = QuickEntry.parseOffline('beli barang dapur 45 ringgit')!;
      expect(r.category, 'Shopping');
    });

    test('sen amounts', () {
      final r = QuickEntry.parseOffline('teh o ais 50 sen')!;
      expect(r.amount, 0.5);
    });

    test('no amount returns null', () {
      expect(QuickEntry.parseOffline('makan nasi lemak'), isNull);
    });
  });

  group('payment method', () {
    String? m(String s) => QuickEntry.detectPaymentMethod(s);

    test('detects each method in Malay and English', () {
      expect(m('makan nasi lemak 8 ringgit guna QR'), 'qr');
      expect(m('bayar guna touch n go'), 'qr');
      expect(m('topup via TNG 20'), 'qr');
      expect(m('grabpay 12 ringgit'), 'qr');
      expect(m('beli baju pakai kad debit'), 'card');
      expect(m('paid by credit card'), 'card');
      expect(m('bayar tunai 5 ringgit'), 'cash');
      expect(m('lunch cash 9'), 'cash');
      expect(m('bayar sewa transfer 500'), 'transfer');
      expect(m('bayar bil fpx 120'), 'transfer');
      expect(m('online banking 300'), 'transfer');
    });

    test('nothing mentioned means null', () {
      expect(m('makan nasi lemak 8 ringgit'), isNull);
      expect(m(''), isNull);
    });

    test('does not match inside other words', () {
      expect(m('beli kadbury 5 ringgit'), isNull); // not "kad"
      expect(m('cashew nuts 6 ringgit'), isNull); // not "cash"
    });

    test('QR wins over card when both appear', () {
      expect(m('kad touch n go 10'), 'qr');
    });

    test('offline parse carries the method and keeps it out of the title', () {
      final r = QuickEntry.parseOffline('nasi lemak 8 ringgit guna QR')!;
      expect(r.paymentMethod, 'qr');
      expect(r.amount, 8);
      expect(r.title, 'Nasi Lemak');
    });

    test('offline parse without a method leaves it null', () {
      expect(QuickEntry.parseOffline('nasi lemak 8 ringgit')!.paymentMethod,
          isNull);
    });
  });

  group('QuickEntry.parseOffline spoken numbers', () {
    double? amountOf(String s) => QuickEntry.parseOffline(s)?.amount;

    test('single digits and teens in Malay', () {
      expect(amountOf('nasi lemak lapan ringgit'), 8);
      expect(amountOf('kopi sebelas ringgit'), 11);
      expect(amountOf('makan dua belas ringgit'), 12);
    });

    test('tens, hundreds, thousands in Malay', () {
      expect(amountOf('parking dua puluh lima ringgit'), 25);
      expect(amountOf('beli baju seratus ringgit'), 100);
      expect(amountOf('beli kasut dua ratus lima puluh ringgit'), 250);
      expect(amountOf('sewa seribu lima ratus ringgit'), 1500);
      expect(amountOf('yuran dua ribu ringgit'), 2000);
    });

    test('sen words', () {
      expect(amountOf('teh o ais lima puluh sen'), 0.5);
    });

    test('ringgit and sen together', () {
      expect(amountOf('roti satu ringgit lima puluh sen'), 1.5);
      expect(amountOf('roti 1 ringgit 50 sen'), 1.5);
      expect(amountOf('roti 3 ringgit 5 sen'), 3.05);
    });

    test('English number words', () {
      expect(amountOf('lunch twenty five ringgit'), 25);
      expect(amountOf('laptop two thousand five hundred ringgit'), 2500);
      expect(amountOf('book one hundred and fifty ringgit'), 150);
    });

    test('RM before the number word', () {
      expect(amountOf('makan rm lima puluh'), 50);
    });

    test('number words away from money words are left alone', () {
      // "dua" is a headcount, the amount is the digits.
      expect(amountOf('makan dengan dua kawan 24 ringgit'), 24);
      expect(amountOf('lunch with three friends 24 ringgit'), 24);
      // A word-amount wins over an untagged headcount digit.
      expect(amountOf('makan 2 orang lima puluh ringgit'), 50);
    });

    test('number word with no money word is not an amount', () {
      expect(QuickEntry.parseOffline('makan nasi lemak lapan'), isNull);
    });

    test('title drops the converted amount', () {
      final r = QuickEntry.parseOffline('nasi lemak lapan ringgit')!;
      expect(r.title, 'Nasi Lemak');
    });
  });
}

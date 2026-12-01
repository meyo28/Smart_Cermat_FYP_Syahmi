import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/category_data.dart';
import 'package:smartfinance/pages/wallet_page.dart';

Map<String, dynamic> _tx(String title, double amount, {String? method}) => {
      'title': title,
      'category': 'Food',
      'amount': amount,
      'date': '2026-12-01T10:00:00.000',
      'note': '',
      'paymentMethod': method,
    };

void main() {
  final txs = [
    _tx('Nasi lemak', -8, method: 'qr'),
    _tx('Petrol', -50, method: 'card'),
    _tx('Gaji', 1200, method: 'transfer'),
    _tx('Old transaction', -3), // saved before payment methods existed
  ];

  List<String> titles(TxFilter f, [String q = '']) =>
      f.apply(txs, q).map((t) => t['title'] as String).toList()..sort();

  group('payment method filter', () {
    test('no method selected shows everything, including older rows', () {
      expect(titles(const TxFilter()).length, 4);
    });

    test('one method', () {
      expect(titles(const TxFilter(methods: {'qr'})), ['Nasi lemak']);
    });

    test('several methods', () {
      expect(titles(const TxFilter(methods: {'qr', 'card'})),
          ['Nasi lemak', 'Petrol']);
    });

    test('a chosen method hides rows with no method', () {
      expect(titles(const TxFilter(methods: {'cash'})), isEmpty);
    });

    test('counts as one active filter', () {
      expect(const TxFilter().activeCount, 0);
      expect(const TxFilter(methods: {'qr', 'card'}).activeCount, 1);
    });

    test('combines with other filters', () {
      final f = const TxFilter(methods: {'qr', 'card', 'transfer'})
          .copyWith(type: TxType.expense);
      expect(titles(f), ['Nasi lemak', 'Petrol']);
    });

    test('copyWith keeps methods when not given', () {
      final f = const TxFilter(methods: {'qr'}).copyWith(sort: TxSort.oldest);
      expect(f.methods, {'qr'});
    });
  });

  test('search also matches the method name', () {
    expect(titles(const TxFilter(), 'transfer'), ['Gaji']);
    expect(titles(const TxFilter(), 'card'), ['Petrol']);
  });

  group('getPaymentMethod', () {
    test('known keys', () {
      expect(getPaymentMethod('qr')?.label, 'QR / e-wallet');
      expect(getPaymentMethod('cash')?.label, 'Cash');
    });

    test('null and unknown give null', () {
      expect(getPaymentMethod(null), isNull);
      expect(getPaymentMethod(''), isNull);
      expect(getPaymentMethod('bitcoin'), isNull);
    });
  });
}

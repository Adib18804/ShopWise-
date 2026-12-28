import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shopwise_app/services/legacy_sale_import.dart';

void main() {
  test('imports only identifiable rows for the current shop', () {
    final row = {
      'id': 'invoice-1',
      'shopId': 'shop-a',
      'createdAt': '2026-12-01T12:00:00Z',
      'payload': {'items': [{'product_id': 1, 'quantity': 2, 'unit_price': 5}]},
    };
    final rows = LegacySaleImport.parse(jsonEncode([jsonEncode(row)]), 'shop-a');
    expect(rows.single.id, 'invoice-1');
    expect(rows.single.payload['items'], isNotEmpty);
    expect(LegacySaleImport.parse([row], 'shop-b'), isEmpty);
    expect(LegacySaleImport.parse([{...row, 'id': null}], 'shop-a'), isEmpty);
  });

  test('malformed data is skipped without throwing', () {
    expect(LegacySaleImport.parse('invalid json', 'shop-a'), isEmpty);
    expect(LegacySaleImport.parse(['{', null], 'shop-a'), isEmpty);
  });
}

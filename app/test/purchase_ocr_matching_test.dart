import 'package:flutter_test/flutter_test.dart';
import 'package:smart_store/src/core/services/product_matching_service.dart';

void main() {
  group('ProductMatchingService Unit Tests', () {
    final matchingService = ProductMatchingService.instance;

    final mockSuppliers = [
      {
        'id': 'sup-1',
        'name': 'Fashion Hub Wholesalers Pvt Ltd',
        'businessName': 'Fashion Hub',
        'gstin': '07ABCDE1234F1Z5',
      },
      {
        'id': 'sup-2',
        'name': 'Surat Textile Traders',
        'businessName': 'Surat Textiles',
        'gstin': '24AABCS5678Q1Z2',
      },
    ];

    final mockInventory = [
      {
        'id': 'item-1',
        'name': 'Cotton Slim Fit Shirt Blue',
        'sku': 'SHIRT-SLIM-BLU',
        'items_size': [
          {'id': 'sz-1', 'size': 'M', 'variant_name': 'Blue', 'stock': 20},
          {'id': 'sz-2', 'size': 'L', 'variant_name': 'Blue', 'stock': 15},
        ]
      },
      {
        'id': 'item-2',
        'name': 'Slim Stretch Denim Navy Jeans',
        'sku': 'JEANS-STR-NAVY',
        'items_size': [
          {'id': 'sz-3', 'size': '32', 'variant_name': 'Navy', 'stock': 10},
        ]
      },
    ];

    test('Supplier matching by exact GSTIN', () {
      final match = matchingService.matchSupplier(
        gstin: '07ABCDE1234F1Z5',
        name: 'Random Billing Name',
        existingSuppliers: mockSuppliers,
      );

      expect(match['status'], equals('matched'));
      expect(match['supplier']['id'], equals('sup-1'));
      expect(match['confidence'], equals(1.0));
    });

    test('Supplier matching by normalized business name', () {
      final match = matchingService.matchSupplier(
        gstin: null,
        name: 'Fashion Hub Wholesalers',
        existingSuppliers: mockSuppliers,
      );

      expect(match['status'], equals('matched'));
      expect(match['supplier']['id'], equals('sup-1'));
    });

    test('Line item matching by exact SKU', () {
      final results = matchingService.matchItems(
        extractedItems: [
          {
            'raw_name': 'Men Shirt Blue',
            'sku': 'SHIRT-SLIM-BLU',
            'size': 'M',
            'colour': 'Blue',
            'quantity': 10,
            'rate': 650.0,
          }
        ],
        inventoryItems: mockInventory,
      );

      expect(results.length, equals(1));
      expect(results.first['matchStatus'], equals(ProductMatchStatus.matched));
      expect(results.first['matchedProduct']['id'], equals('item-1'));
      expect(results.first['matchedVariant']['id'], equals('sz-1'));
    });

    test('Line item fuzzy matching by clothing description', () {
      final results = matchingService.matchItems(
        extractedItems: [
          {
            'raw_name': 'Slim Stretch Denim Jeans Navy',
            'sku': 'UNKNOWN-SKU',
            'size': '32',
            'colour': 'Navy',
            'quantity': 5,
            'rate': 850.0,
          }
        ],
        inventoryItems: mockInventory,
      );

      expect(results.length, equals(1));
      // Either matched or possibleMatch depending on similarity score
      expect(
        results.first['matchStatus'] == ProductMatchStatus.matched ||
            results.first['matchStatus'] == ProductMatchStatus.possibleMatch,
        isTrue,
      );
      expect(results.first['matchedProduct']['id'], equals('item-2'));
    });

    test('Unmatched line item returns unmatched status', () {
      final results = matchingService.matchItems(
        extractedItems: [
          {
            'raw_name': 'Completely New Silk Embroidered Kurta Saree',
            'sku': 'NEW-KURTA-001',
            'size': 'XL',
            'colour': 'Maroon',
            'quantity': 2,
            'rate': 1200.0,
          }
        ],
        inventoryItems: mockInventory,
      );

      expect(results.length, equals(1));
      expect(results.first['matchStatus'], equals(ProductMatchStatus.unmatched));
    });
  });
}

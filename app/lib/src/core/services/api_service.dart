import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../env/env.dart';
import '../models/analytics_models.dart';
import '../models/item_variant_model.dart';
import '../utils/purchase_edit_audit_helper.dart';
import '../utils/sales_invoice_helper.dart';
import 'data_repository.dart';

class ApiService {
  static SupabaseClient get _db => Supabase.instance.client;

  // ─── Image URL helper ────────────────────────────────────────────
  static String imageUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    return '${Env.storageUrl}$path';
  }

  // ─── UUID RESOLVERS & WARMUP ─────────────────────────────────────
  static final Map<String, String> _branchIdCache = {};
  static final Map<String, String> _categoryIdCache = {};
  static final Map<String, String> _supplierIdCache = {};
  static String? _cachedStoreSettingsId;

  Future<void> warmupCaches() async {
    try {
      final results = await Future.wait([
        _db.from('branches').select('id, name'),
        _db.from('categories').select('id, name'),
        _db.from('suppliers').select('id, name'),
      ]);
      for (var b in (results[0] as List)) {
        if (b['name'] != null && b['id'] != null) {
          _branchIdCache[b['name'].toString()] = b['id'].toString();
        }
      }
      for (var c in (results[1] as List)) {
        if (c['name'] != null && c['id'] != null) {
          _categoryIdCache[c['name'].toString()] = c['id'].toString();
        }
      }
      for (var s in (results[2] as List)) {
        if (s['name'] != null && s['id'] != null) {
          _supplierIdCache[s['name'].toString()] = s['id'].toString();
        }
      }
    } catch (e) {
      debugPrint('ApiService warmup error: $e');
    }
  }

  Future<String?> _getBranchId(String? name) async {
    if (name == null || name.isEmpty) return null;
    if (_branchIdCache.containsKey(name)) {
      return _branchIdCache[name];
    }
    try {
      final res = await _db.from('branches').select('id').eq('name', name).maybeSingle();
      final id = res?['id']?.toString();
      if (id != null) {
        _branchIdCache[name] = id;
      }
      return id;
    } catch (_) { return null; }
  }

  Future<String?> _getCategoryId(String? name) async {
    if (name == null || name.isEmpty) return null;
    if (_categoryIdCache.containsKey(name)) {
      return _categoryIdCache[name];
    }
    try {
      final res = await _db.from('categories').select('id').eq('name', name).maybeSingle();
      final id = res?['id']?.toString();
      if (id != null) {
        _categoryIdCache[name] = id;
      }
      return id;
    } catch (_) { return null; }
  }

  Future<String?> getSupplierId(String? idOrName) async {
    if (idOrName == null || idOrName.isEmpty) return null;
    if (idOrName.contains('-')) return idOrName; // already a UUID
    if (_supplierIdCache.containsKey(idOrName)) {
      return _supplierIdCache[idOrName];
    }
    try {
      final res = await _db.from('suppliers').select('id').eq('name', idOrName).maybeSingle();
      final id = res?['id']?.toString();
      if (id != null) {
        _supplierIdCache[idOrName] = id;
      }
      return id;
    } catch (_) { return null; }
  }

  // ─── BRANCHES ───────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getBranches() async {
    try {
      List<dynamic> rows;
      try {
        rows = await _db
            .from('branches')
            .select('id, name, address, contact_num, created_at')
            .order('created_at', ascending: true);
      } catch (_) {
        try {
          rows = await _db
              .from('branches')
              .select('id, name, address, contact_phone, created_at')
              .order('created_at', ascending: true);
        } catch (_) {
          rows = await _db
              .from('branches')
              .select('id, name, created_at')
              .order('created_at', ascending: true);
        }
      }
      
      final list = rows.map((r) => {
        'id': r['id'].toString(),
        'name': r['name'].toString(),
        'location': r['address']?.toString() ?? '',
        'contact_phone': r['contact_num']?.toString() ?? r['contact_phone']?.toString() ?? '',
        'createdAt': r['created_at']?.toString() ?? '',
      }).toList();

      list.sort((a, b) {
        final aName = a['name'].toString();
        final bName = b['name'].toString();
        if (aName == 'Main Store') return -1;
        if (bName == 'Main Store') return 1;
        if (aName == 'Warehouse') return -1;
        if (bName == 'Warehouse') return 1;
        return 0;
      });

      return list;
    } catch (e) {
      debugPrint('SUPABASE DIAGNOSTIC - getBranches failed: $e');
      return [
        {'id': 'e312a11b-d02e-4d0d-bd9a-935046a3cbf8', 'name': 'Main Store'},
        {'id': 'bd436c95-513c-4ce0-a116-15b19b0a1361', 'name': 'Warehouse'},
      ];
    }
  }

  Future<void> createBranch(String name, {String? location, String? contactPhone}) async {
    try {
      try {
        await _db.from('branches').insert({
          'name': name,
          'address': location,
          'contact_num': contactPhone,
        });
      } catch (e) {
        try {
          await _db.from('branches').insert({
            'name': name,
            'address': location,
            'contact_phone': contactPhone,
          });
        } catch (_) {
          await _db.from('branches').insert({
            'name': name,
            'location': ?location,
          });
        }
      }
    } catch (e) {
      throw Exception('Failed to create branch: $e');
    }
  }

  Future<void> updateBranch(String id, String newName, {String? location, String? contactPhone}) async {
    try {
      try {
        await _db.from('branches').update({
          'name': newName,
          'address': location,
          'contact_num': contactPhone,
        }).eq('id', id);
      } catch (e) {
        try {
          await _db.from('branches').update({
            'name': newName,
            'address': location,
            'contact_phone': contactPhone,
          }).eq('id', id);
        } catch (_) {
          await _db.from('branches').update({
            'name': newName,
          }).eq('id', id);
        }
      }
    } catch (e) {
      throw Exception('Failed to update branch: $e');
    }
  }

  Future<void> deleteBranch(String id) async {
    try {
      await _db.from('branches').delete().eq('id', id);
    } catch (e) {
      throw Exception('Failed to delete branch: $e');
    }
  }

  // ─── ITEMS (INVENTORY) ───────────────────────────────────────────

  Future<List<dynamic>> getInventory({String? branch}) async {
    try {
      String? branchId;
      if (branch != null && branch.isNotEmpty) {
        branchId = await _getBranchId(branch);
      }

      List<dynamic> rows;
      try {
        var query = _db.from('items').select('*, categories(name), branches(name), items_size(*)');
        if (branchId != null) {
          if (branch == 'Main Store') {
            query = query.or('branch_id.eq.$branchId,branch_id.is.null');
          } else {
            query = query.eq('branch_id', branchId);
          }
        }
        rows = await query.order('created_at', ascending: false);
      } catch (joinErr) {
        debugPrint('[ApiService] getInventory relational join query failed ($joinErr), trying fallback select...');
        try {
          var query = _db.from('items').select('*, categories(name), branches(name)');
          if (branchId != null) {
            if (branch == 'Main Store') {
              query = query.or('branch_id.eq.$branchId,branch_id.is.null');
            } else {
              query = query.eq('branch_id', branchId);
            }
          }
          rows = await query.order('created_at', ascending: false);
        } catch (_) {
          var fallbackQuery = _db.from('items').select('*');
          rows = await fallbackQuery.order('created_at', ascending: false);
        }
      }

      // Auto-heal items with missing items_size (e.g. from previously failed branch transfers)
      final List<Future<void>> healTasks = [];
      for (var r in rows) {
        if (r is Map<String, dynamic>) {
          final relSizes = r['items_size'];
          final bool hasNoSizes = relSizes == null || (relSizes is List && relSizes.isEmpty);
          if (hasNoSizes) {
            healTasks.add(_healOrphanedItem(r));
          }
        }
      }
      if (healTasks.isNotEmpty) {
        await Future.wait(healTasks);
      }

      return rows.map((r) => _normalizeItemRow(r)).toList();
    } catch (e) {
      debugPrint('[ApiService] getInventory error: $e');
      return [];
    }
  }

  Future<void> _healOrphanedItem(Map<String, dynamic> r) async {
    try {
      final itemId = r['id']?.toString();
      if (itemId == null || itemId.isEmpty) return;
      final itemName = (r['item_name'] ?? r['name'] ?? '').toString().trim();
      if (itemName.isEmpty) return;

      int totalTransferredQty = 0;
      double transferredCost = 0.0;

      // 1. Check stock_movements for this item
      try {
        final movements = await _db
            .from('stock_movements')
            .select('*')
            .eq('item_id', itemId)
            .order('created_at', ascending: false);
        if (movements.isNotEmpty) {
          for (var m in movements) {
            final qty = int.tryParse((m['quantity_in'] ?? m['quantity'] ?? '0').toString()) ?? 0;
            final mType = (m['movement_type'] ?? '').toString();
            if (mType == 'Transfer In' || mType == 'Adjustment' || mType == 'Purchase') {
              totalTransferredQty += qty;
            }
            if (transferredCost == 0) {
              transferredCost = double.tryParse((m['unit_cost'] ?? m['price'] ?? m['cost_price'] ?? '0').toString()) ?? 0.0;
            }
          }
        }
      } catch (_) {}

      // 1b. Check stock_transfer_items by item_name if movements yielded 0
      if (totalTransferredQty == 0) {
        try {
          final transferItems = await _db
              .from('stock_transfer_items')
              .select('*')
              .eq('item_name', itemName)
              .order('created_at', ascending: false);
          for (var ti in transferItems) {
            totalTransferredQty += int.tryParse(ti['quantity']?.toString() ?? '0') ?? 0;
          }
        } catch (_) {}
      }

      // 2. Look up donor item from other branches (e.g. Main Store) with the same name
      Map<String, dynamic>? donorItem;
      Map<String, dynamic>? donorSize;
      try {
        final sourceItems = await _db
            .from('items')
            .select('*, items_size(*)')
            .neq('id', itemId)
            .eq('item_name', itemName)
            .limit(1);

        if (sourceItems.isNotEmpty) {
          donorItem = sourceItems.first;
          final dSizes = donorItem['items_size'] as List?;
          if (dSizes != null && dSizes.isNotEmpty) {
            donorSize = Map<String, dynamic>.from(dSizes.first as Map);
          }
        }
      } catch (_) {}

      final resolvedSize = donorSize?['size']?.toString() ?? r['size']?.toString() ?? 'Standard';
      final resolvedColor = donorSize?['variant_name']?.toString() ?? donorItem?['color']?.toString() ?? r['color']?.toString();
      final resolvedBarcode = donorSize?['barcode']?.toString() ?? donorItem?['sku']?.toString() ?? donorItem?['barcode'] ?? '';
      final resolvedCost = transferredCost > 0
          ? transferredCost
          : (double.tryParse((donorSize?['cost_price'] ?? donorItem?['price'] ?? r['price'] ?? '0').toString()) ?? 0.0);
      final resolvedRetail = double.tryParse((donorSize?['retail_price'] ?? donorItem?['retail_price'] ?? r['retail_price'] ?? '0').toString()) ?? 0.0;
      final stockToSet = totalTransferredQty > 0 ? totalTransferredQty : (int.tryParse(r['stock']?.toString() ?? '0') ?? 1);

      final insertData = <String, dynamic>{
        'item_id': itemId,
        'variant_id': itemId,
        'item_name': itemName,
        'size': resolvedSize.isNotEmpty ? resolvedSize : 'Standard',
        'stock': stockToSet,
        'cost_price': resolvedCost,
        'retail_price': resolvedRetail,
        if (resolvedBarcode.isNotEmpty) 'barcode': resolvedBarcode,
        if (resolvedColor != null && resolvedColor.isNotEmpty) 'variant_name': resolvedColor,
      };

      final newSize = await _db.from('items_size').insert(insertData).select().maybeSingle();
      if (newSize != null) {
        r['items_size'] = [newSize];
        r['price'] = resolvedCost;
        r['retail_price'] = resolvedRetail;
        r['stock'] = stockToSet;
        debugPrint('[ApiService] Auto-healed orphaned item "$itemName" in branch with stock=$stockToSet, price=$resolvedCost, retail=$resolvedRetail');
      }
    } catch (e) {
      debugPrint('[ApiService] Auto-heal orphaned item warning: $e');
    }
  }

  Future<dynamic> createInventoryItem(
    Map<String, dynamic> item, {
    XFile? imageFile,
    String? branch,
  }) async {
    try {
      String imageUrl = '';
      if (imageFile != null) {
        imageUrl = await _uploadImage(imageFile);
      }

      final branchId = await _getBranchId(branch ?? 'Main Store');
      final categoryId = await _getCategoryId(item['category'] ?? item['primeCategory']);

      final payload = <String, dynamic>{
        'item_name': item['name'] ?? item['item_name'] ?? '',
        'category_id': ?categoryId,
        'category_name': item['category'] ?? item['primeCategory'] ?? '',
        'branch_id': ?branchId,
        if (item['supplierId'] != null) 'supplier_id': item['supplierId'],
        if (item['supplierName'] != null || item['supplier'] != null)
          'supplier_name': item['supplierName'] ?? item['supplier'],
        'purchase_date': item['purchaseDate'] ?? DateTime.now().toIso8601String(),
        'stock_updated_at': DateTime.now().toIso8601String(),
        'color': item['color'] ?? '',
        if (item['lowStockThreshold'] != null)
          'low_stock_threshold': item['lowStockThreshold'],
        if (imageUrl.isNotEmpty) 'image_url': imageUrl,
        'has_variants': item['hasVariants'] ?? false,
        'size': (item['hasVariants'] == true)
            ? ''
            : (item['size'] ?? '').toString().trim(),
        'variants': [],
        'variants_count': (item['variants'] is List && (item['variants'] as List).isNotEmpty)
            ? (item['variants'] as List).length
            : 1,
      };

      Map<String, dynamic> row;
      while (true) {
        try {
          row = await _db
              .from('items')
              .insert(payload)
              .select('*, categories(name), branches(name)')
              .single();
          break;
        } catch (err) {
          final errStr = err.toString();
          if (errStr.contains('PGRST204') || errStr.contains('Could not find')) {
            final match = RegExp(r"Could not find the '([^']+)' column").firstMatch(errStr);
            if (match != null) {
              final missingCol = match.group(1)!;
              if (payload.containsKey(missingCol)) {
                debugPrint('[ApiService] Pruning missing column "$missingCol" from items payload');
                payload.remove(missingCol);
                continue;
              }
            }
          }
          rethrow;
        }
      }

      DataRepository().invalidateInventory();

      final itemId = row['id'].toString();
      List<dynamic> variantsToSync;
      if (item['variants'] is List && (item['variants'] as List).isNotEmpty) {
        variantsToSync = item['variants'] as List;
      } else {
        final rawSize = (item['size'] ?? '').toString().trim();
        final initStock = int.tryParse(item['stock']?.toString() ?? '0') ?? 0;
        final resolvedSize = rawSize.isNotEmpty
            ? rawSize
            : (initStock == 0 ? 'Standard' : '');
        final rawColor = (item['color'] ?? '').toString().trim();
        final resolvedColor = rawColor.isNotEmpty ? rawColor : 'Default';
        variantsToSync = [
          {
            'id': itemId,
            'color': resolvedColor,
            'sizes': [
              {
                'size': resolvedSize,
                'stock': initStock,
                'cost_price': double.tryParse((item['costPrice'] ?? item['cost_price'] ?? item['price'] ?? '0').toString()) ?? 0.0,
                'retail_price': double.tryParse((item['retailPrice'] ?? item['retail_price'] ?? '0').toString()) ?? 0.0,
                'barcode': item['barcode']?.toString() ?? '',
              }
            ]
          }
        ];
      }

      await _syncRelationalVariants(itemId, variantsToSync, itemName: item['name'] ?? item['item_name']);

      final normalized = _normalizeItemRow(row);
      final inputBarcode = item['barcode']?.toString() ?? '';
      if ((normalized['barcode'] as String).isEmpty && inputBarcode.isNotEmpty) {
        normalized['barcode'] = inputBarcode;
      }
      return normalized;
    } catch (e) {
      throw Exception('Failed to create item: $e');
    }
  }

  Future<void> bulkCreateInventoryItems(List<Map<String, dynamic>> items) async {
    try {
      if (items.isEmpty) return;

      // Group items by branch to fetch existing items efficiently
      for (var item in items) {
        final itemName = (item['name'] ?? item['item_name'] ?? '').toString().trim();
        if (itemName.isEmpty) continue;

        final branchName = (item['branch'] != null && item['branch'].toString().trim().isNotEmpty)
            ? item['branch'].toString().trim()
            : 'Main Store';
        final branchId = await _getBranchId(branchName);
        final categoryName = (item['category'] ?? item['primeCategory'] ?? '').toString().trim();
        final categoryId = categoryName.isNotEmpty ? await _getCategoryId(categoryName) : null;

        final color = (item['color'] ?? '').toString().trim();
        final size = (item['size'] ?? '').toString().trim();
        final barcode = (item['barcode'] ?? '').toString().trim();
        final importedStock = int.tryParse(item['stock']?.toString() ?? '0') ?? 0;
        final importedPrice = double.tryParse(item['price']?.toString() ?? '');
        final importedRetail = double.tryParse((item['retailPrice'] ?? item['retail_price'])?.toString() ?? '');

        // Search for existing item in branch by name, color, and size
        var query = _db
            .from('items')
            .select('id, item_name, color, size, price, retail_price, stock, barcode, branch_id')
            .eq('item_name', itemName);

        if (branchId != null) {
          query = query.eq('branch_id', branchId);
        }
        if (color.isNotEmpty) {
          query = query.eq('color', color);
        }
        if (size.isNotEmpty) {
          query = query.eq('size', size);
        }

        final existingRows = await query.limit(1);

        if (existingRows.isNotEmpty) {
          // SMART UPDATE: Add stock & update provided fields (preserve existing if blank)
          final existing = existingRows.first;
          final existingId = existing['id'].toString();
          final currentStock = int.tryParse(existing['stock']?.toString() ?? '0') ?? 0;
          final newStock = currentStock + importedStock;

          final updateData = <String, dynamic>{
            'stock': newStock,
            'stock_updated_at': DateTime.now().toIso8601String(),
            'price': ?importedPrice,
            'retail_price': ?importedRetail,
            if (barcode.isNotEmpty) 'barcode': barcode,
            'category_id': ?categoryId,
            if (categoryName.isNotEmpty) 'category_name': categoryName,
          };

          await _db.from('items').update(updateData).eq('id', existingId);

          // Update matching row in items_size
          try {
            var szQuery = _db.from('items_size').select('id, stock').eq('item_id', existingId);
            if (size.isNotEmpty) {
              szQuery = szQuery.eq('size', size);
            }
            final existingSizeRows = await szQuery.limit(1);
            if (existingSizeRows.isNotEmpty) {
              final szRow = existingSizeRows.first;
              final currentSzStock = int.tryParse(szRow['stock']?.toString() ?? '0') ?? 0;
              final szUpdate = <String, dynamic>{
                'stock': currentSzStock + importedStock,
                'cost_price': ?importedPrice,
                'retail_price': ?importedRetail,
                if (barcode.isNotEmpty) 'barcode': barcode,
              };
              await _db.from('items_size').update(szUpdate).eq('id', szRow['id']);
            } else {
              // Insert into items_size if missing
              await _db.from('items_size').insert({
                'item_id': existingId,
                'variant_id': existingId,
                'item_name': itemName,
                'variant_name': color.isNotEmpty ? color : null,
                'size': size.isNotEmpty ? size : 'Standard',
                'stock': newStock,
                'cost_price': importedPrice ?? (double.tryParse(existing['price']?.toString() ?? '0') ?? 0.0),
                'retail_price': importedRetail ?? (double.tryParse(existing['retail_price']?.toString() ?? '0') ?? 0.0),
                'barcode': barcode.isNotEmpty ? barcode : (existing['barcode']?.toString() ?? ''),
              });
            }
          } catch (e) {
            debugPrint('[ApiService] Smart update items_size error: $e');
          }

          if (barcode.isNotEmpty) {
            DataRepository().saveItemBarcode(existingId, itemName, barcode);
          }
        } else {
          // INSERT NEW ITEM
          final costVal = importedPrice ?? 0.0;
          final retailVal = importedRetail ?? 0.0;

          final newRow = await _db.from('items').insert({
            'item_name': itemName,
            'category_id': ?categoryId,
            'category_name': categoryName,
            'branch_id': ?branchId,
            'price': costVal,
            'retail_price': retailVal,
            'stock': importedStock,
            'image_url': item['image_url'] ?? '',
            'color': color,
            'size': size,
            'barcode': barcode,
            'purchase_date': DateTime.now().toIso8601String(),
            'stock_updated_at': DateTime.now().toIso8601String(),
          }).select('id').single();

          final newItemId = newRow['id']?.toString();
          if (newItemId != null) {
            try {
              await _db.from('items_size').insert({
                'item_id': newItemId,
                'variant_id': newItemId,
                'item_name': itemName,
                'variant_name': color.isNotEmpty ? color : null,
                'size': size.isNotEmpty ? size : 'Standard',
                'stock': importedStock,
                'cost_price': costVal,
                'retail_price': retailVal,
                'barcode': barcode,
              });
            } catch (e) {
              debugPrint('[ApiService] Insert items_size on new item error: $e');
            }

            if (barcode.isNotEmpty) {
              DataRepository().saveItemBarcode(newItemId, itemName, barcode);
            }
          }
        }
      }

      DataRepository().invalidateInventory();
    } catch (e) {
      debugPrint('[ApiService] bulkCreateInventoryItems error: $e');
      throw Exception('Failed to process bulk items: $e');
    }
  }

  Future<dynamic> updateInventoryItem(
    String id,
    Map<String, dynamic> item, {
    XFile? imageFile,
  }) async {
    try {
      String? newImageUrl;
      if (imageFile != null) {
        newImageUrl = await _uploadImage(imageFile);
      }

      final branchId = item.containsKey('branch') ? await _getBranchId(item['branch']) : null;
      final categoryId = await _getCategoryId(item['category'] ?? item['primeCategory']);

      final updateData = <String, dynamic>{
        'item_name': item['name'] ?? item['item_name'] ?? '',
        'category_id': ?categoryId,
        if (item['category'] != null || item['primeCategory'] != null)
          'category_name': item['category'] ?? item['primeCategory'],
        if (item['supplierId'] != null) 'supplier_id': item['supplierId'],
        if (item['supplierName'] != null || item['supplier'] != null)
          'supplier_name': item['supplierName'] ?? item['supplier'],
        'stock_updated_at': DateTime.now().toIso8601String(),
        'color': item['color'] ?? '',
        if (item['lowStockThreshold'] != null)
          'low_stock_threshold': item['lowStockThreshold'],
        if (newImageUrl != null && newImageUrl.isNotEmpty) 'image_url': newImageUrl,
        'branch_id': ?branchId,
        'has_variants': item['hasVariants'] ?? false,
        'size': (item['hasVariants'] == true)
            ? ''
            : (item['size'] ?? '').toString().trim(),
        'variants': [],
        'variants_count': (item['variants'] is List && (item['variants'] as List).isNotEmpty)
            ? (item['variants'] as List).length
            : 1,
      };

      Map<String, dynamic> row;
      while (true) {
        try {
          row = await _db
              .from('items')
              .update(updateData)
              .eq('id', id)
              .select('*, categories(name), branches(name)')
              .single();
          break;
        } catch (err) {
          final errStr = err.toString();
          if (errStr.contains('PGRST204') || errStr.contains('Could not find')) {
            final match = RegExp(r"Could not find the '([^']+)' column").firstMatch(errStr);
            if (match != null) {
              final missingCol = match.group(1)!;
              if (updateData.containsKey(missingCol)) {
                debugPrint('[ApiService] Pruning missing column "$missingCol" from items updateData');
                updateData.remove(missingCol);
                continue;
              }
            }
          }
          rethrow;
        }
      }

      DataRepository().invalidateInventory();

      List<dynamic> variantsToSync;
      if (item['variants'] is List && (item['variants'] as List).isNotEmpty) {
        variantsToSync = item['variants'] as List;
      } else {
        final resolvedSize = (item['size'] ?? '').toString().trim();
        final rawColor = (item['color'] ?? '').toString().trim();
        final resolvedColor = rawColor.isNotEmpty ? rawColor : 'Default';
        variantsToSync = [
          {
            'id': id,
            'color': resolvedColor,
            'sizes': [
              {
                'size': resolvedSize,
                'stock': int.tryParse(item['stock']?.toString() ?? '0') ?? 0,
                'cost_price': double.tryParse((item['costPrice'] ?? item['cost_price'] ?? item['price'] ?? '0').toString()) ?? 0.0,
                'retail_price': double.tryParse((item['retailPrice'] ?? item['retail_price'] ?? '0').toString()) ?? 0.0,
                'barcode': item['barcode']?.toString() ?? '',
              }
            ]
          }
        ];
      }

      await _syncRelationalVariants(id, variantsToSync, itemName: item['name'] ?? item['item_name']);

      final normalized = _normalizeItemRow(row);
      final inputBarcode = item['barcode']?.toString() ?? '';
      if ((normalized['barcode'] as String).isEmpty && inputBarcode.isNotEmpty) {
        normalized['barcode'] = inputBarcode;
      }
      return normalized;
    } catch (e) {
      throw Exception('Failed to update item: $e');
    }
  }

  Future<void> bulkUpdateInventoryItems(List<String> ids, Map<String, dynamic> data) async {
    try {
      if (ids.isEmpty) return;
      final mappedData = <String, dynamic>{};
      
      if (data.containsKey('primeCategory')) {
        final catId = await _getCategoryId(data['primeCategory']);
        if (catId != null) mappedData['category_id'] = catId;
      }
      if (data.containsKey('price')) mappedData['price'] = double.tryParse(data['price'].toString()) ?? 0;
      if (data.containsKey('retailPrice')) mappedData['retail_price'] = double.tryParse(data['retailPrice'].toString()) ?? 0;
      if (data.containsKey('stock')) mappedData['stock'] = int.tryParse(data['stock'].toString()) ?? 0;
      if (data.containsKey('color')) mappedData['color'] = data['color'];
      if (data.containsKey('size')) mappedData['size'] = data['size'];

      if (mappedData.isNotEmpty) {
        await _db.from('items').update(mappedData).inFilter('id', ids);
        DataRepository().invalidateInventory();
      }
    } catch (e) {
      throw Exception('Failed to bulk update items: $e');
    }
  }

  Future<void> bulkDeleteInventoryItems(List<String> ids) async {
    try {
      if (ids.isEmpty) return;
      
      final rows = await _db.from('items').select('image_url').inFilter('id', ids);
      final paths = rows
          .where((r) => r['image_url'] != null && r['image_url'] != '')
          .map((r) => _extractStoragePath(r['image_url']))
          .where((p) => p.isNotEmpty)
          .toList();
      
      if (paths.isNotEmpty) await _db.storage.from('product-images').remove(paths);
      await _db.from('items').delete().inFilter('id', ids);
      DataRepository().invalidateInventory();
    } catch (e) {
      throw Exception('Failed to bulk delete items: $e');
    }
  }

  Future<void> deleteInventoryItem(String id) async {
    try {
      final row = await _db.from('items').select('image_url').eq('id', id).maybeSingle();
      if (row != null && row['image_url'] != null && row['image_url'] != '') {
        final path = _extractStoragePath(row['image_url']);
        if (path.isNotEmpty) await _db.storage.from('product-images').remove([path]);
      }
      await _db.from('items').delete().eq('id', id);
      DataRepository().invalidateInventory();
    } catch (e) {
      throw Exception('Error: $e');
    }
  }

  bool _isValidUuid(String? s) {
    if (s == null || s.isEmpty) return false;
    final uuidRegExp = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
    return uuidRegExp.hasMatch(s);
  }

  // ─── SALES ───────────────────────────────────────────────────────

  Future<List<dynamic>> getSales({String? branch}) async {
    try {
      String? branchId;
      if (branch != null && branch.isNotEmpty) {
        branchId = await _getBranchId(branch);
      }

      List<dynamic> rows;
      try {
        var query = _db.from('sales').select('*, branches(name), sale_items(*, items(*, categories(name)))');
        if (branchId != null) {
          if (branch == 'Main Store') {
            query = query.or('branch_id.eq.$branchId,branch_id.is.null');
          } else {
            query = query.eq('branch_id', branchId);
          }
        }
        rows = await query.order('created_at', ascending: false);
      } catch (joinErr) {
        debugPrint('[ApiService] getSales join query failed ($joinErr), trying fallback select...');
        try {
          var fallbackQuery = _db.from('sales').select('*, sale_items(*)');
          if (branchId != null) {
            if (branch == 'Main Store') {
              fallbackQuery = fallbackQuery.or('branch_id.eq.$branchId,branch_id.is.null');
            } else {
              fallbackQuery = fallbackQuery.eq('branch_id', branchId);
            }
          }
          rows = await fallbackQuery.order('created_at', ascending: false);
        } catch (_) {
          var unFilteredQuery = _db.from('sales').select('*, sale_items(*)');
          rows = await unFilteredQuery.order('created_at', ascending: false);
        }
      }

      return rows.map((r) => _normalizeSaleRow(r)).toList();
    } catch (e) {
      debugPrint('[ApiService] getSales error: $e');
      return [];
    }
  }

  static String? toUtcIsoString(dynamic rawDate) {
    if (rawDate == null) return null;
    final parsed = rawDate is DateTime
        ? rawDate
        : DateTime.tryParse(rawDate.toString());
    return parsed?.toUtc().toIso8601String();
  }

  Future<String> getNextSalesInvoiceNumber({DateTime? saleDate}) async {
    final targetDate = saleDate ?? DateTime.now();
    try {
      final rpcRes = await _db.rpc(
        'next_sales_invoice_number',
        params: {'p_sale_date': targetDate.toUtc().toIso8601String()},
      );
      final rpcStr = rpcRes?.toString().trim() ?? '';
      if (rpcStr.isNotEmpty) return rpcStr;
    } catch (_) {}

    try {
      final fy = SalesInvoiceHelper.financialYearCode(targetDate);
      final rows = await _db
          .from('sales')
          .select('invoice_number')
          .ilike('invoice_number', 'PC/INV/$fy/%');
      return SalesInvoiceHelper.nextInvoiceNumberFromSales(
        rows,
        date: targetDate,
      );
    } catch (_) {
      return SalesInvoiceHelper.nextInvoiceNumberFromSales(
        DataRepository().getCachedSales(null) ?? const [],
        date: targetDate,
      );
    }
  }

  Future<String> _resolveSalesInvoiceNumber(
    String rawInvoiceNumber, {
    DateTime? saleDate,
  }) async {
    final clean = rawInvoiceNumber.trim();
    if (clean.isEmpty || clean.startsWith('DIG-')) {
      return getNextSalesInvoiceNumber(saleDate: saleDate);
    }
    try {
      final existing = await _db
          .from('sales')
          .select('id')
          .eq('invoice_number', clean)
          .limit(1);
      if ((existing as List).isNotEmpty) {
        return await getNextSalesInvoiceNumber(saleDate: saleDate);
      }
    } catch (_) {}
    return clean;
  }

  Future<dynamic> createSale(Map<String, dynamic> sale, {String? branch}) async {
    try {
      String? branchId = await _getBranchId(branch ?? 'Main Store');
      if (branchId == null || !_isValidUuid(branchId)) {
        final branches = await getBranches();
        if (branches.isNotEmpty) {
          branchId = branches.first['id']?.toString();
        }
      }

      final currentUser = _db.auth.currentUser;
      final String? userId = currentUser?.id;
      final String? email = currentUser?.email;
      final String userName = (currentUser?.userMetadata?['full_name'] as String?) ??
          (email != null && email.contains('@')
              ? email.split('@').first
              : 'Store Admin');

      final String invNo = (sale['invoiceNumber'] ?? sale['invoice_number'] ?? '').toString();
      final DateTime? parsedSaleDate =
          sale['date'] != null ? DateTime.tryParse(sale['date'].toString()) : null;
      String invoiceNumber = await _resolveSalesInvoiceNumber(
        invNo,
        saleDate: parsedSaleDate,
      );

      final rawItemId = sale['itemId']?.toString() ?? sale['id']?.toString() ?? '';
      String realItemId = rawItemId;
      if (rawItemId.contains('_')) {
        realItemId = rawItemId.split('_').first;
      }
      final validItemId = _isValidUuid(realItemId) ? realItemId : null;
      final rawSkuId = (sale['itemSizeId'] ?? sale['item_size_id'] ?? '').toString();
      final validSkuId = _isValidUuid(rawSkuId) ? rawSkuId : null;
      final qty = int.tryParse(sale['quantity'].toString()) ?? 1;
      final total = double.tryParse(sale['totalAmount'].toString()) ?? 0;
      final unitCost = double.tryParse(
            (sale['costPrice'] ?? sale['cost_price'] ?? sale['unitCost'] ?? '0').toString(),
          ) ??
          0.0;

      final String? utcSaleDate = toUtcIsoString(sale['date']);
      dynamic response;
      bool rpcSucceeded = false;
      try {
        response = await _db.rpc('create_sale_with_items', params: {
          'p_branch_id': branchId,
          'p_user_id': userId,
          'p_invoice_number': invoiceNumber,
          'p_user_name': userName,
          'p_customer_name': sale['customerName'] ?? 'Walk-in Customer',
          'p_customer_phone': sale['customerPhone'] ?? '',
          'p_total_amount': total,
          'p_discount': 0,
          'p_final_amount': total,
          'p_payment_method': sale['paymentMethod'] ?? 'Cash',
          'p_items': [
            {
              'item_id': validItemId,
              'item_size_id': ?validSkuId,
              'name': sale['name'] ?? 'Sale Item',
              'item_name': sale['name'] ?? 'Sale Item',
              'variant_name': sale['color']?.toString() ?? '',
              'color': sale['color']?.toString() ?? '',
              'size': sale['size']?.toString() ?? '',
              'quantity': qty,
              'unit_price': (qty > 0) ? total / qty : 0,
              'unit_cost': unitCost,
              'cost_price': unitCost,
              'subtotal': total,
              'final_amount': total,
            }
          ],
          'p_sale_date': ?utcSaleDate,
        }).timeout(const Duration(seconds: 12));
        if (response != null) {
          rpcSucceeded = true;
        }
      } catch (rpcErr) {
        debugPrint('[ApiService] RPC createSale failed ($rpcErr), executing direct fallback insert...');
        final customerAddress =
            (sale['customerAddress'] ?? sale['customer_address'] ?? '')
                .toString()
                .trim();
        final payloadToInsert = <String, dynamic>{
          'branch_id': branchId,
          if (userId != null && userId.isNotEmpty) 'user_id': userId,
          'invoice_number': invoiceNumber,
          'user_name': userName,
          'customer_name': sale['customerName'] ?? 'Walk-in Customer',
          'customer_phone': sale['customerPhone'] ?? '',
          'customer_address': customerAddress,
          'total_amount': total,
          'discount': 0,
          'final_amount': total,
          'payment_method': sale['paymentMethod'] ?? 'Cash',
          'sale_date': ?utcSaleDate,
        };
        try {
          final saleInsert = await _db.from('sales').insert(payloadToInsert).select('id').single();
          response = saleInsert['id'];
        } catch (dbErr) {
          final errStr = dbErr.toString();
          if (errStr.contains('invoice_number') ||
              errStr.contains('user_name') ||
              errStr.contains('customer_address') ||
              errStr.contains('PGRST204')) {
            payloadToInsert.remove('invoice_number');
            payloadToInsert.remove('user_name');
            if (errStr.contains('customer_address')) {
              payloadToInsert.remove('customer_address');
            }
            try {
              final saleInsert = await _db.from('sales').insert(payloadToInsert).select('id').single();
              response = saleInsert['id'];
            } catch (_) {}
          }
        }

        if (response != null && validItemId != null) {
          try {
            final saleItemPayload = <String, dynamic>{
              'sale_id': response,
              'invoice_number': invoiceNumber,
              'item_id': validItemId,
              'item_size_id': ?validSkuId,
              'item_name': sale['name'] ?? 'Sale Item',
              'quantity': qty,
              'unit_price': (qty > 0) ? total / qty : 0,
              'unit_cost': unitCost,
              'subtotal': total,
              'final_amount': total,
            };
            try {
              await _db.from('sale_items').insert(saleItemPayload);
            } catch (siErr) {
              final errStr = siErr.toString();
              if (errStr.contains('invoice_number') ||
                  errStr.contains('item_name') ||
                  errStr.contains('final_amount') ||
                  errStr.contains('item_size_id') ||
                  errStr.contains('unit_cost')) {
                saleItemPayload.remove('invoice_number');
                saleItemPayload.remove('item_name');
                saleItemPayload.remove('final_amount');
                saleItemPayload.remove('item_size_id');
                saleItemPayload.remove('unit_cost');
                await _db.from('sale_items').insert(saleItemPayload);
              }
            }
          } catch (itemErr) {
            debugPrint('[ApiService] Insert sale_item failed: $itemErr');
          }
        }
      }

      final saleCustomerAddress =
          (sale['customerAddress'] ?? sale['customer_address'] ?? '')
              .toString()
              .trim();
      final saleId = response?.toString() ?? 'S-${DateTime.now().millisecondsSinceEpoch}';
      if (rpcSucceeded && _isValidUuid(saleId)) {
        try {
          final saved = await _db
              .from('sales')
              .select('invoice_number')
              .eq('id', saleId)
              .maybeSingle();
          final dbInv = saved?['invoice_number']?.toString().trim() ?? '';
          if (dbInv.isNotEmpty) invoiceNumber = dbInv;
        } catch (_) {}
        if (saleCustomerAddress.isNotEmpty) {
          try {
            await _db
                .from('sales')
                .update({'customer_address': saleCustomerAddress})
                .eq('id', saleId);
          } catch (addrErr) {
            debugPrint('[ApiService] Could not save customer_address: $addrErr');
          }
        }
      }
      final newSaleRow = {
        'id': saleId,
        'invoiceNumber': invoiceNumber,
        'invoice_number': invoiceNumber,
        'userId': userId,
        'user_id': userId,
        'userName': userName,
        'user_name': userName,
        'date': sale['date'] ?? DateTime.now().toIso8601String(),
        'createdAt': sale['date'] ?? DateTime.now().toIso8601String(),
        'customerName': (sale['customerName'] != null && sale['customerName'].toString().trim().isNotEmpty)
            ? sale['customerName'].toString()
            : 'Walk-in Customer',
        'customerPhone': sale['customerPhone'] ?? '',
        'customerAddress': saleCustomerAddress,
        'customer_address': saleCustomerAddress,
        'items': [
          {
            'name': sale['name'] ?? 'Sale Item',
            'itemSizeId': ?validSkuId,
            'quantity': qty,
            'price': (qty > 0) ? total / qty : 0,
            'costPrice': unitCost,
            'totalPrice': total,
          }
        ],
        'subTotal': total,
        'discount': 0,
        'grandTotal': total,
        'totalAmount': total,
        'paymentMethod': sale['paymentMethod'] ?? 'Cash',
        'branch': branch ?? 'Main Store',
      };

      final deductionPayload = [
        {
          'itemId': rawItemId,
          'id': rawItemId,
          'itemSizeId': ?validSkuId,
          'quantity': qty,
          'color': sale['color'],
          'size': sale['size'],
        }
      ];
      if (rpcSucceeded) {
        deductLocalStockForSale(deductionPayload);
      } else {
        await deductStockForSale(deductionPayload);
      }

      DataRepository().addLocalSale(newSaleRow, branch: branch ?? 'Main Store');
      DataRepository().invalidateInventory();
      DataRepository().invalidateAnalytics();

      return newSaleRow;
    } catch (e) {
      debugPrint('[ApiService] createSale error: $e');
      throw Exception('Failed to create sale: $e');
    }
  }

  Future<dynamic> createInvoiceSale(Map<String, dynamic> invoice, {String? branch}) async {
    try {
      String? branchId = await _getBranchId(branch ?? 'Main Store');
      if (branchId == null || !_isValidUuid(branchId)) {
        final branches = await getBranches();
        if (branches.isNotEmpty) {
          branchId = branches.first['id']?.toString();
        }
      }

      final currentUser = _db.auth.currentUser;
      final String? userId = currentUser?.id;
      final String? email = currentUser?.email;
      final String userName = (currentUser?.userMetadata?['full_name'] as String?) ??
          (email != null && email.contains('@')
              ? email.split('@').first
              : 'Store Admin');

      final String invNo = (invoice['invoiceNumber'] ?? invoice['invoice_number'] ?? '').toString();
      final DateTime? parsedSaleDate =
          invoice['date'] != null ? DateTime.tryParse(invoice['date'].toString()) : null;
      String invoiceNumber = await _resolveSalesInvoiceNumber(
        invNo,
        saleDate: parsedSaleDate,
      );

      final items = invoice['items'] as List? ?? [];
      
      final grandTotal = double.tryParse(invoice['grandTotal'].toString()) ?? 0;
      final itemsForRpc = items.map((item) {
        final qty = int.tryParse(item['quantity'].toString()) ?? 1;
        final unitPrice = double.tryParse((item['pricePerPiece'] ?? item['price'] ?? '0').toString()) ?? 0.0;
        final unitCost = double.tryParse((item['costPrice'] ?? item['cost_price'] ?? item['unitCost'] ?? '0').toString()) ?? 0.0;
        final subtotal = double.tryParse((item['totalPrice'] ?? item['totalAmount'] ?? '0').toString()) ?? (unitPrice * qty);
        final rawId = (item['itemId'] ?? item['id'] ?? '').toString();
        String realId = rawId;
        if (rawId.contains('_')) {
          realId = rawId.split('_').first;
        }
        final validId = _isValidUuid(realId) ? realId : null;
        final rawSkuId = (item['itemSizeId'] ?? item['item_size_id'] ?? '').toString();
        final validSkuId = _isValidUuid(rawSkuId) ? rawSkuId : null;
        final itemName = item['name']?.toString() ?? 'Sale Item';
        final colorStr = item['color']?.toString() ?? '';
        final sizeStr = item['size']?.toString() ?? '';
        return {
          'item_id': validId,
          'item_size_id': ?validSkuId,
          'name': itemName,
          'item_name': itemName,
          'variant_name': colorStr,
          'color': colorStr,
          'size': sizeStr,
          'quantity': qty,
          'unit_price': unitPrice,
          'unit_cost': unitCost,
          'cost_price': unitCost,
          'subtotal': subtotal,
          'final_amount': grandTotal > 0 ? grandTotal : subtotal,
        };
      }).toList();

      final String? utcInvoiceDate = toUtcIsoString(invoice['date']);
      dynamic response;
      bool rpcSucceeded = false;
      try {
        response = await _db.rpc('create_sale_with_items', params: {
          'p_branch_id': branchId,
          'p_user_id': userId,
          'p_invoice_number': invoiceNumber,
          'p_user_name': userName,
          'p_customer_name': invoice['customerName'] ?? 'Walk-in Customer',
          'p_customer_phone': invoice['customerPhone'] ?? '',
          'p_total_amount': double.tryParse(invoice['subTotal'].toString()) ?? 0,
          'p_discount': double.tryParse(invoice['discount'].toString()) ?? 0,
          'p_final_amount': grandTotal,
          'p_payment_method': invoice['paymentMethod'] ?? 'Cash',
          'p_items': itemsForRpc,
          'p_sale_date': ?utcInvoiceDate,
        }).timeout(const Duration(seconds: 12));
        if (response != null) {
          rpcSucceeded = true;
        }
      } catch (rpcErr) {
        debugPrint('[ApiService] RPC createInvoiceSale failed ($rpcErr), executing direct fallback insert...');
        final customerAddress =
            (invoice['customerAddress'] ?? invoice['customer_address'] ?? '')
                .toString()
                .trim();
        final payloadToInsert = <String, dynamic>{
          'branch_id': branchId,
          if (userId != null && userId.isNotEmpty) 'user_id': userId,
          'invoice_number': invoiceNumber,
          'user_name': userName,
          'customer_name': invoice['customerName'] ?? 'Walk-in Customer',
          'customer_phone': invoice['customerPhone'] ?? '',
          'customer_address': customerAddress,
          'total_amount': double.tryParse(invoice['subTotal'].toString()) ?? 0,
          'discount': double.tryParse(invoice['discount'].toString()) ?? 0,
          'final_amount': grandTotal,
          'payment_method': invoice['paymentMethod'] ?? 'Cash',
          'sale_date': ?utcInvoiceDate,
        };
        try {
          final saleInsert = await _db.from('sales').insert(payloadToInsert).select('id').single().timeout(const Duration(seconds: 10));
          response = saleInsert['id'];
        } catch (dbErr) {
          final errStr = dbErr.toString();
          if (errStr.contains('invoice_number') ||
              errStr.contains('user_name') ||
              errStr.contains('customer_address') ||
              errStr.contains('PGRST204')) {
            payloadToInsert.remove('invoice_number');
            payloadToInsert.remove('user_name');
            if (errStr.contains('customer_address')) {
              payloadToInsert.remove('customer_address');
            }
            try {
              final saleInsert = await _db.from('sales').insert(payloadToInsert).select('id').single().timeout(const Duration(seconds: 10));
              response = saleInsert['id'];
            } catch (_) {}
          }
        }

        if (response != null && itemsForRpc.isNotEmpty) {
          final List<Map<String, dynamic>> saleItemPayloads = [];
          for (var item in itemsForRpc) {
            saleItemPayloads.add({
              'sale_id': response,
              'invoice_number': invoiceNumber,
              if (item['item_id'] != null) 'item_id': item['item_id'],
              if (item['item_size_id'] != null) 'item_size_id': item['item_size_id'],
              'item_name': item['name'],
              'quantity': item['quantity'],
              'unit_price': item['unit_price'],
              'unit_cost': item['unit_cost'],
              'subtotal': item['subtotal'],
              'final_amount': grandTotal,
            });
          }
          try {
            await _db.from('sale_items').insert(saleItemPayloads);
          } catch (siErr) {
            // Fallback for minimal schemas
            try {
              final sanitizedList = saleItemPayloads.map((p) {
                final copy = Map<String, dynamic>.from(p);
                copy.remove('invoice_number');
                copy.remove('item_name');
                copy.remove('final_amount');
                copy.remove('item_size_id');
                copy.remove('unit_cost');
                return copy;
              }).where((p) => p['item_id'] != null).toList();
              if (sanitizedList.isNotEmpty) {
                await _db.from('sale_items').insert(sanitizedList);
              }
            } catch (fallbackErr) {
              debugPrint('[ApiService] Batch insert sale_items failed: $fallbackErr');
            }
          }
        }
      }

      final invoiceCustomerAddress =
          (invoice['customerAddress'] ?? invoice['customer_address'] ?? '')
              .toString()
              .trim();
      final saleId = response?.toString() ?? 'S-${DateTime.now().millisecondsSinceEpoch}';
      if (rpcSucceeded && _isValidUuid(saleId)) {
        try {
          final saved = await _db
              .from('sales')
              .select('invoice_number')
              .eq('id', saleId)
              .maybeSingle();
          final dbInv = saved?['invoice_number']?.toString().trim() ?? '';
          if (dbInv.isNotEmpty) invoiceNumber = dbInv;
        } catch (_) {}
        if (invoiceCustomerAddress.isNotEmpty) {
          try {
            await _db
                .from('sales')
                .update({'customer_address': invoiceCustomerAddress})
                .eq('id', saleId);
          } catch (addrErr) {
            debugPrint('[ApiService] Could not save customer_address: $addrErr');
          }
        }
      }
      final newSaleRow = {
        'id': saleId,
        'invoiceNumber': invoiceNumber,
        'invoice_number': invoiceNumber,
        'userId': userId,
        'user_id': userId,
        'userName': userName,
        'user_name': userName,
        'date': invoice['date'] ?? DateTime.now().toIso8601String(),
        'createdAt': invoice['date'] ?? DateTime.now().toIso8601String(),
        'customerName': (invoice['customerName'] != null && invoice['customerName'].toString().trim().isNotEmpty)
            ? invoice['customerName'].toString()
            : 'Walk-in Customer',
        'customerPhone': invoice['customerPhone'] ?? '',
        'customerAddress': invoiceCustomerAddress,
        'customer_address': invoiceCustomerAddress,
        'items': items,
        'subTotal': double.tryParse(invoice['subTotal'].toString()) ?? 0,
        'discount': double.tryParse(invoice['discount'].toString()) ?? 0,
        'grandTotal': double.tryParse(invoice['grandTotal'].toString()) ?? 0,
        'totalAmount': double.tryParse(invoice['grandTotal'].toString()) ?? 0,
        'paymentMethod': invoice['paymentMethod'] ?? 'Cash',
        'branch': branch ?? 'Main Store',
      };

      if (rpcSucceeded) {
        deductLocalStockForSale(items);
      } else {
        await deductStockForSale(items);
      }
      DataRepository().addLocalSale(newSaleRow, branch: branch ?? 'Main Store');
      DataRepository().invalidateInventory();
      DataRepository().invalidateAnalytics();

      return newSaleRow;
    } catch (e) {
      debugPrint('[ApiService] createInvoiceSale error: $e');
      throw Exception('Failed to create sale: $e');
    }
  }

  void deductLocalStockForSale(List<dynamic> items) {
    if (items.isEmpty) return;
    for (var saleItem in items) {
      final rawId = (saleItem['itemId'] ?? saleItem['id'] ?? '').toString();
      if (rawId.isEmpty) continue;
      String realItemId = rawId;
      String soldColor = saleItem['color']?.toString().trim() ?? '';
      String soldSize = saleItem['size']?.toString().trim() ?? '';
      if (rawId.contains('_')) {
        final parts = rawId.split('_');
        realItemId = parts.first;
        if (soldColor.isEmpty && parts.length > 1) soldColor = parts[1].trim();
        if (soldSize.isEmpty && parts.length > 2) soldSize = parts[2].trim();
      }
      final qty = int.tryParse(saleItem['quantity'].toString()) ?? 1;
      DataRepository().deductItemStockLocally(
        realItemId,
        color: soldColor,
        size: soldSize,
        quantity: qty,
      );
    }
  }

  Future<void> deductStockForSale(List<dynamic> items) async {
    if (items.isEmpty) return;

    // 1. Immediately deduct all items in local cache for instant UI response
    deductLocalStockForSale(items);

    // 2. Process remote database deductions concurrently in parallel
    try {
      await Future.wait(
        items.map((saleItem) => _deductSingleItemStock(saleItem)),
      ).timeout(const Duration(seconds: 4), onTimeout: () => []);
    } catch (_) {}
  }

  Future<void> _deductSingleItemStock(dynamic saleItem) async {
    try {
      final rawId = (saleItem['itemId'] ?? saleItem['id'] ?? '').toString();
      if (rawId.isEmpty) return;

      String realItemId = rawId;
      String soldColor = saleItem['color']?.toString().trim() ?? '';
      String soldSize = saleItem['size']?.toString().trim() ?? '';

      if (rawId.contains('_')) {
        final parts = rawId.split('_');
        realItemId = parts.first;
        if (soldColor.isEmpty && parts.length > 1) soldColor = parts[1].trim();
        if (soldSize.isEmpty && parts.length > 2) soldSize = parts[2].trim();
      }

      if (!_isValidUuid(realItemId)) return;

      final qty = int.tryParse(saleItem['quantity'].toString()) ?? 1;

      // Fetch items_size records for this item from database
      List<dynamic> sizeRows = [];
      try {
        sizeRows = await _db
            .from('items_size')
            .select()
            .eq('item_id', realItemId);
      } catch (e) {
        debugPrint('[ApiService] Fetch items_size warning in deductStockForSale: $e');
      }

      if (sizeRows.isNotEmpty) {
        Map<String, dynamic>? matchedRow;

        // 1st Pass: Match color/variant_name and size
        for (var r in sizeRows) {
          final rColor = (r['variant_name'] ?? r['color'] ?? '').toString().trim().toLowerCase();
          final rSize = (r['size'] ?? '').toString().trim().toLowerCase();
          final bool colorMatch = soldColor.isEmpty ||
              soldColor.toLowerCase() == 'default' ||
              rColor == soldColor.toLowerCase() ||
              rColor.isEmpty;
          final bool sizeMatch = soldSize.isEmpty || rSize == soldSize.toLowerCase();
          if (colorMatch && sizeMatch) {
            matchedRow = r;
            break;
          }
        }

        // 2nd Pass: Match size across all variants
        if (matchedRow == null && soldSize.isNotEmpty) {
          for (var r in sizeRows) {
            final rSize = (r['size'] ?? '').toString().trim().toLowerCase();
            if (rSize == soldSize.toLowerCase()) {
              matchedRow = r;
              break;
            }
          }
        }

        // 3rd Pass: Match first with stock > 0
        if (matchedRow == null) {
          for (var r in sizeRows) {
            final sVal = int.tryParse(r['stock']?.toString() ?? '0') ?? 0;
            if (sVal > 0) {
              matchedRow = r;
              break;
            }
          }
        }

        // 4th Pass: Fallback to first row
        final targetRow = matchedRow ?? sizeRows.first;

        final curSizeStock = int.tryParse(targetRow['stock']?.toString() ?? '0') ?? 0;
        final newSizeStock = (curSizeStock - qty).clamp(0, 999999);
        targetRow['stock'] = newSizeStock;

        final updateFutures = <Future>[];

        // Directly UPDATE the matched items_size row in Supabase
        updateFutures.add(
          _db.from('items_size').update({
            'stock': newSizeStock,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', targetRow['id']).catchError((szUpErr) {
            debugPrint('[ApiService] Error updating items_size row: $szUpErr');
            return null;
          }),
        );

        // Also update legacy item_variant_sizes if present
        if (targetRow['variant_id'] != null) {
          updateFutures.add(
            _db.from('item_variant_sizes').update({
              'stock': newSizeStock,
              'updated_at': DateTime.now().toIso8601String(),
            }).eq('variant_id', targetRow['variant_id']).eq('size', targetRow['size']).catchError((_) => null),
          );
        }

        // Calculate new aggregate total stock from all sizeRows
        int totalAggregatedStock = 0;
        for (var r in sizeRows) {
          totalAggregatedStock += (int.tryParse(r['stock']?.toString() ?? '0') ?? 0);
        }

        // Update items table total stock
        updateFutures.add(
          _db.from('items').update({
            'stock': totalAggregatedStock,
            'stock_updated_at': DateTime.now().toIso8601String(),
          }).eq('id', realItemId).catchError((itemUpErr) {
            debugPrint('[ApiService] Error updating items aggregate stock: $itemUpErr');
            return null;
          }),
        );

        await Future.wait(updateFutures);
      } else {
        // Fallback: If no items_size rows exist, directly decrement stock on items table
        final row = await _db.from('items').select('stock').eq('id', realItemId).maybeSingle();
        if (row != null) {
          final curStock = int.tryParse(row['stock']?.toString() ?? '0') ?? 0;
          final newStock = (curStock - qty).clamp(0, 999999);
          await _db.from('items').update({
            'stock': newStock,
            'stock_updated_at': DateTime.now().toIso8601String(),
          }).eq('id', realItemId);
        }
      }
    } catch (e) {
      debugPrint('[ApiService] Error deducting stock for item ($saleItem): $e');
    }
  }

  // ─── SUPPLIERS ───────────────────────────────────────────────────

  Future<List<dynamic>> getSuppliers({String? branch}) async {
    try {
      final rows = await _db.from('suppliers').select().order('name', ascending: true);
      return rows.map((r) => _normalizeSupplierRow(r)).toList();
    } catch (e) {
      throw Exception('Failed to fetch suppliers: $e');
    }
  }

  Future<dynamic> createSupplier(Map<String, dynamic> supplier, {String? branch}) async {
    try {
      final payload = <String, dynamic>{
        'name': supplier['name'],
        'phone': supplier['phone'],
        'email': supplier['email'],
        'gstin': (supplier['gstin']?.toString().trim().isNotEmpty ?? false)
            ? supplier['gstin'].toString().trim()
            : null,
        'address': supplier['address'],
        'business_name': supplier['businessName'] ?? supplier['business_name'],
        'contact_person': supplier['contactPerson'] ?? supplier['contact_person'],
        'state': supplier['state'],
        'state_code': supplier['stateCode'] ?? supplier['state_code'],
        'opening_balance': double.tryParse(supplier['openingBalance']?.toString() ?? '0') ?? 0,
        'payment_terms': supplier['paymentTerms'] ?? supplier['payment_terms'],
        'notes': supplier['notes'],
      };

      Map<String, dynamic> row;
      try {
        row = await _db.from('suppliers').insert(payload).select().single();
      } catch (colErr) {
        final colStr = colErr.toString();
        if (colStr.contains('state_code') || colStr.contains('42703') || colStr.contains('PGRST204')) {
          payload.remove('state_code');
          row = await _db.from('suppliers').insert(payload).select().single();
        } else {
          rethrow;
        }
      }
      return _normalizeSupplierRow(row);
    } catch (e) {
      if (e.toString().contains('idx_suppliers_gstin_unique')) {
        throw Exception('A supplier with this GSTIN already exists.');
      }
      throw Exception('Failed to create supplier: $e');
    }
  }

  Future<dynamic> updateSupplier(String id, Map<String, dynamic> supplier) async {
    try {
      final payload = <String, dynamic>{
        'name': supplier['name'],
        'phone': supplier['phone'],
        'email': supplier['email'],
        'gstin': (supplier['gstin']?.toString().trim().isNotEmpty ?? false)
            ? supplier['gstin'].toString().trim()
            : null,
        'address': supplier['address'],
        'business_name': supplier['businessName'] ?? supplier['business_name'],
        'contact_person': supplier['contactPerson'] ?? supplier['contact_person'],
        'state': supplier['state'],
        'state_code': supplier['stateCode'] ?? supplier['state_code'],
        'opening_balance': double.tryParse(supplier['openingBalance']?.toString() ?? '0') ?? 0,
        'payment_terms': supplier['paymentTerms'] ?? supplier['payment_terms'],
        'notes': supplier['notes'],
      };

      Map<String, dynamic> row;
      try {
        row = await _db.from('suppliers').update(payload).eq('id', id).select().single();
      } catch (colErr) {
        final colStr = colErr.toString();
        if (colStr.contains('state_code') || colStr.contains('42703') || colStr.contains('PGRST204')) {
          payload.remove('state_code');
          row = await _db.from('suppliers').update(payload).eq('id', id).select().single();
        } else {
          rethrow;
        }
      }
      return _normalizeSupplierRow(row);
    } catch (e) {
      if (e.toString().contains('idx_suppliers_gstin_unique')) {
        throw Exception('A supplier with this GSTIN already exists.');
      }
      throw Exception('Failed to update supplier: $e');
    }
  }

  Future<List<dynamic>> getSupplierPurchaseHistory(String supplierId) async {
    try {
      final rows = await _db
          .from('purchases')
          .select('*, purchase_items(*)')
          .eq('supplier_id', supplierId)
          .order('created_at', ascending: false);
      return rows.map((r) => _normalizePurchaseRow(r)).toList();
    } catch (e) {
      throw Exception('Failed to fetch supplier purchase history: $e');
    }
  }

  // ─── PURCHASES ───────────────────────────────────────────────────

  Future<List<dynamic>> getPurchases({
    String? branch,
    String? status,
    String? supplierId,
  }) async {
    Future<List<dynamic>> runSelect(String selectClause) async {
      var query = _db.from('purchases').select(selectClause);

      if (branch != null && branch.isNotEmpty) {
        final branchId = await _getBranchId(branch);
        if (branchId != null) query = query.eq('branch_id', branchId);
      }

      if (status != null && status.isNotEmpty && status != 'All') {
        query = query.eq('status', status);
      }

      if (supplierId != null && supplierId.isNotEmpty) {
        query = query.eq('supplier_id', supplierId);
      }

      final rows = await query.order('created_at', ascending: false);
      final normalized = rows.map((r) => _normalizePurchaseRow(r)).toList();
      await _hydrateMissingOcrBillUrls(normalized);
      return normalized;
    }

    try {
      try {
        return await runSelect(
          '*, suppliers(name, business_name, phone, gstin), branches(name), purchase_items(*), purchase_payments(*), purchase_bill_extractions(storage_path, original_file_name, mime_type, created_at)',
        );
      } catch (_) {
        try {
          return await runSelect(
            '*, suppliers(name, business_name, phone, gstin), branches(name), purchase_items(*), purchase_payments(*)',
          );
        } catch (_) {
          return await runSelect(
            '*, suppliers(name, business_name, phone, gstin), branches(name), purchase_items(*)',
          );
        }
      }
    } catch (e) {
      throw Exception('Failed to fetch purchases: $e');
    }
  }

  Future<Map<String, dynamic>?> getPurchaseDetails(String purchaseId) async {
    try {
      Map<String, dynamic>? row;
      try {
        row = await _db
            .from('purchases')
            .select(
              '*, suppliers(*), branches(name), purchase_items(*), purchase_payments(*), purchase_bill_extractions(storage_path, original_file_name, mime_type, created_at)',
            )
            .eq('id', purchaseId)
            .maybeSingle();
      } catch (_) {
        try {
          row = await _db
              .from('purchases')
              .select('*, suppliers(*), branches(name), purchase_items(*), purchase_payments(*)')
              .eq('id', purchaseId)
              .maybeSingle();
        } catch (_) {
          row = await _db
              .from('purchases')
              .select('*, suppliers(*), branches(name), purchase_items(*)')
              .eq('id', purchaseId)
              .maybeSingle();
        }
      }
      if (row == null) return null;
      final normalized = _normalizePurchaseRow(row);
      await _hydrateMissingOcrBillUrls([normalized]);
      normalized['auditLogs'] = await getPurchaseAuditLogs(purchaseId);
      return normalized;
    } catch (e) {
      throw Exception('Failed to fetch purchase details: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getPurchaseAuditLogs(
    String purchaseId,
  ) async {
    if (purchaseId.trim().isEmpty) return const [];
    try {
      final rows = await _db
          .from('purchase_audit_logs')
          .select('*')
          .eq('purchase_id', purchaseId)
          .order('created_at', ascending: false);
      if (rows.isNotEmpty) {
        return rows.whereType<Map>().map((r) {
          final map = Map<String, dynamic>.from(r);
          final rawChanges = map['changes'];
          final changesList = (rawChanges is List ? rawChanges : const [])
              .whereType<Map>()
              .map((c) => Map<String, dynamic>.from(c))
              .toList();
          return {
            'id': map['id']?.toString() ?? '',
            'purchaseId': map['purchase_id']?.toString() ?? purchaseId,
            'editedByName': (map['edited_by_name'] ?? 'Staff').toString(),
            'editedByRole': (map['edited_by_role'] ?? '').toString(),
            'editReason': (map['edit_reason'] ?? '').toString(),
            'changes': changesList,
            'createdAt': map['created_at']?.toString() ?? '',
          };
        }).toList();
      }
    } catch (_) {
      // Fall back to activity_logs if purchase_audit_logs table is not migrated yet
    }

    try {
      final logs = await _db
          .from('activity_logs')
          .select('*')
          .eq('action_type', 'PURCHASE_EDITED')
          .order('created_at', ascending: false)
          .limit(100);
      final matched = <Map<String, dynamic>>[];
      for (final r in logs) {
        final meta = r['metadata'] is Map
            ? Map<String, dynamic>.from(r['metadata'] as Map)
            : const <String, dynamic>{};
        if ((meta['purchase_id'] ?? meta['purchaseId'] ?? '').toString() !=
            purchaseId) {
          continue;
        }
        final rawChanges = meta['changes'];
        final changesList = (rawChanges is List ? rawChanges : const [])
            .whereType<Map>()
            .map((c) => Map<String, dynamic>.from(c))
            .toList();
        matched.add({
          'id': r['id']?.toString() ?? '',
          'purchaseId': purchaseId,
          'editedByName': (r['user_name'] ?? 'Staff').toString(),
          'editedByRole': (r['user_role'] ?? '').toString(),
          'editReason': (meta['edit_reason'] ?? '').toString(),
          'changes': changesList,
          'createdAt': r['created_at']?.toString() ?? '',
        });
      }
      return matched;
    } catch (_) {
      return const [];
    }
  }

  static String extractOcrFileNameFromNotes(String notes) {
    final match = RegExp(
      r'Extracted via AI OCR from\s+([^\r\n]+)',
      caseSensitive: false,
    ).firstMatch(notes);
    return match?.group(1)?.trim() ?? '';
  }

  Future<void> _hydrateMissingOcrBillUrls(
    List<Map<String, dynamic>> purchases,
  ) async {
    final candidates = purchases.where((p) {
      final url = (p['billUrl'] ?? '').toString().trim();
      final notes = (p['notes'] ?? '').toString();
      final type = (p['purchaseType'] ?? '').toString().toLowerCase();
      return url.isEmpty &&
          (type == 'ocr_bill' || extractOcrFileNameFromNotes(notes).isNotEmpty);
    }).toList();

    if (candidates.isEmpty) return;

    List<FileObject> storedInvoices = const <FileObject>[];
    try {
      storedInvoices = await _db.storage.from('purchase-bills').list(path: 'invoices');
    } catch (_) {
      storedInvoices = const <FileObject>[];
    }

    String? findStoredInvoicePath(String? targetName, {String? preferredStoragePath}) {
      if (storedInvoices.isNotEmpty) {
        if (preferredStoragePath != null && preferredStoragePath.trim().isNotEmpty) {
          final prefLeaf = preferredStoragePath.trim().split('/').last.toLowerCase();
          for (final obj in storedInvoices) {
            if (obj.name.toLowerCase() == prefLeaf) {
              return 'invoices/${obj.name}';
            }
          }
        }
        final cleanTarget = (targetName ?? '').trim();
        if (cleanTarget.isNotEmpty) {
          final normTarget = cleanTarget.replaceAll(RegExp(r'\s+'), '_').toLowerCase();
          for (final obj in storedInvoices) {
            final lowerObj = obj.name.toLowerCase();
            if (lowerObj == normTarget ||
                lowerObj.endsWith('_$normTarget') ||
                lowerObj.endsWith(normTarget)) {
              return 'invoices/${obj.name}';
            }
          }
        }
      }
      return null;
    }

    for (final p in candidates) {
      final purchaseId = p['id']?.toString() ?? '';
      final notes = (p['notes'] ?? '').toString();
      final noteFileName = extractOcrFileNameFromNotes(notes);
      String? resolvedPath;
      String? resolvedFileName =
          (p['billFileName'] ?? '').toString().trim().isNotEmpty
              ? p['billFileName'].toString().trim()
              : (noteFileName.isNotEmpty ? noteFileName : null);

      try {
        if (purchaseId.isNotEmpty) {
          final linked = await _db
              .from('purchase_bill_extractions')
              .select('storage_path, original_file_name')
              .eq('purchase_id', purchaseId)
              .order('created_at', ascending: false)
              .limit(1);
          if (linked.isNotEmpty) {
            final sp = (linked.first['storage_path'] ?? '').toString().trim();
            final orig = (linked.first['original_file_name'] ?? '').toString().trim();
            if (orig.isNotEmpty) resolvedFileName ??= orig;
            resolvedPath = findStoredInvoicePath(
              orig.isNotEmpty ? orig : noteFileName,
              preferredStoragePath: sp,
            );
            if (resolvedPath == null &&
                storedInvoices.isEmpty &&
                sp.isNotEmpty &&
                !sp.startsWith('inline/')) {
              resolvedPath = sp;
            }
          }
        }
      } catch (_) {}

      if (resolvedPath == null && noteFileName.isNotEmpty) {
        try {
          final byName = await _db
              .from('purchase_bill_extractions')
              .select('storage_path, original_file_name')
              .eq('original_file_name', noteFileName)
              .order('created_at', ascending: false)
              .limit(1);
          if (byName.isNotEmpty) {
            final sp = (byName.first['storage_path'] ?? '').toString().trim();
            resolvedPath = findStoredInvoicePath(
              noteFileName,
              preferredStoragePath: sp,
            );
          }
        } catch (_) {}
      }

      resolvedPath ??= findStoredInvoicePath(resolvedFileName ?? noteFileName);

      if (resolvedPath != null && resolvedPath.isNotEmpty) {
        final foundUrl = _resolvePurchaseBillUrl(resolvedPath);
        p['billUrl'] = foundUrl;
        if (resolvedFileName != null && resolvedFileName.isNotEmpty) {
          p['billFileName'] = resolvedFileName;
        }
        if (purchaseId.isNotEmpty && foundUrl.isNotEmpty) {
          try {
            await _db
                .from('purchases')
                .update({'bill_media_url': foundUrl}).eq('id', purchaseId);
          } catch (_) {}
        }
      }
    }
  }

  Future<String> attachPurchaseBill({
    required String purchaseId,
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    final billUrl = await _uploadBillBytes(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );
    await _db
        .from('purchases')
        .update({'bill_media_url': billUrl}).eq('id', purchaseId);
    return billUrl;
  }

  Future<Map<String, dynamic>> updatePurchaseWithAudit({
    required String purchaseId,
    required Map<String, dynamic> beforePurchase,
    required Map<String, dynamic> updatedPurchase,
    String? editReason,
    String? userId,
    String? userName,
    String? userRole,
    String? branch,
    List<dynamic>? suppliers,
  }) async {
    try {
      String billUrl =
          (updatedPurchase['billUrl'] ?? updatedPurchase['billMediaUrl'] ?? '')
              .toString()
              .trim();
      if (updatedPurchase['billBytes'] is Uint8List) {
        final rawBytes = updatedPurchase['billBytes'] as Uint8List;
        if (rawBytes.isNotEmpty) {
          final fileName =
              (updatedPurchase['billFileName'] ?? 'invoice.pdf').toString().trim();
          final mime = (updatedPurchase['billMimeType'] ?? '').toString().trim();
          billUrl = await _uploadBillBytes(
            bytes: rawBytes,
            fileName: fileName.isNotEmpty ? fileName : 'invoice.pdf',
            mimeType: mime.isNotEmpty ? mime : null,
          );
          updatedPurchase['billUrl'] = billUrl;
        }
      }

      final rawItems = (updatedPurchase['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final int totalQty = rawItems.fold<int>(
        0,
        (sum, it) => sum + (int.tryParse((it['quantity'] ?? 0).toString()) ?? 0),
      );
      final double subTotal =
          (updatedPurchase['subTotal'] as num?)?.toDouble() ??
              rawItems.fold<double>(0.0, (sum, it) {
                final qty = int.tryParse((it['quantity'] ?? 0).toString()) ?? 0;
                final rate = double.tryParse(
                        (it['unit_price'] ?? it['unitPrice'] ?? it['rate'] ?? 0)
                            .toString()) ??
                    0.0;
                final disc = double.tryParse((it['discount'] ?? 0).toString()) ?? 0.0;
                final sub = double.tryParse((it['subtotal'] ?? '').toString()) ??
                    ((qty * rate) - disc);
                return sum + sub;
              });
      final double discount =
          (updatedPurchase['discount'] as num?)?.toDouble() ?? 0.0;
      final double additionalCharges =
          (updatedPurchase['additionalCharges'] as num?)?.toDouble() ?? 0.0;
      final double grandTotal =
          (updatedPurchase['grandTotal'] as num?)?.toDouble() ??
              (subTotal - discount + additionalCharges);

      final List<dynamic> paymentRows =
          (beforePurchase['payments'] as List?) ?? const [];
      final double paidAmount = paymentRows.isNotEmpty
          ? paymentRows.fold<double>(
              0.0,
              (sum, p) =>
                  sum + ((p is Map ? (p['amount'] as num?)?.toDouble() : null) ?? 0.0),
            )
          : ((beforePurchase['paidAmount'] as num?)?.toDouble() ?? 0.0);

      final String requestedPayStatus =
          (updatedPurchase['paymentStatus'] ??
                  beforePurchase['paymentStatus'] ??
                  'Unpaid')
              .toString();
      final String resolvedPayStatus =
          PurchaseEditAuditHelper.resolveUpdatedPaymentStatus(
        requestedPaymentStatus: requestedPayStatus,
        paidAmount: paidAmount,
        newGrandTotal: grandTotal,
        hasRecordedPayments: paymentRows.isNotEmpty,
      );
      updatedPurchase['paymentStatus'] = resolvedPayStatus;
      updatedPurchase['subTotal'] = subTotal;
      updatedPurchase['grandTotal'] = grandTotal;

      final changes = PurchaseEditAuditHelper.computeChanges(
        beforePurchase,
        updatedPurchase,
        suppliers: suppliers,
      );

      final String? supplierId =
          (updatedPurchase['supplierId'] ?? beforePurchase['supplierId'])
              ?.toString()
              .trim();
      final String invoiceNo =
          (updatedPurchase['purchaseNumber'] ??
                  updatedPurchase['invoiceNo'] ??
                  beforePurchase['purchaseNumber'] ??
                  '')
              .toString()
              .trim();
      final String paymentMethod =
          (updatedPurchase['paymentMethod'] ??
                  updatedPurchase['paymentMode'] ??
                  beforePurchase['paymentMethod'] ??
                  'Cash')
              .toString()
              .trim();
      final String purchaseDate =
          (updatedPurchase['date'] ??
                  beforePurchase['date'] ??
                  DateTime.now().toIso8601String())
              .toString();
      final String notes = (updatedPurchase['notes'] ?? '').toString().trim();

      final Map<String, dynamic> purchaseUpdate = {
        if (supplierId != null && supplierId.isNotEmpty) 'supplier_id': supplierId,
        'invoice_no': invoiceNo,
        'purchase_date': purchaseDate,
        'payment_mode': paymentMethod,
        'payment_status': resolvedPayStatus,
        'total_amount': subTotal,
        'discount': discount,
        'additional_charges': additionalCharges,
        'grand_total': grandTotal,
        'total_quantity': totalQty,
        'notes': notes,
        'bill_media_url': billUrl,
        'updated_at': DateTime.now().toIso8601String(),
      };

      while (true) {
        try {
          await _db.from('purchases').update(purchaseUpdate).eq('id', purchaseId);
          break;
        } catch (err) {
          final errStr = err.toString();
          final match = RegExp(r"Could not find the '([^']+)' column").firstMatch(errStr);
          if (match != null && purchaseUpdate.containsKey(match.group(1))) {
            purchaseUpdate.remove(match.group(1));
            continue;
          }
          rethrow;
        }
      }

      // Update/insert/delete purchase_items while keeping existing row IDs intact
      final oldItems = (beforePurchase['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final Set<String> oldIds = {
        for (final oi in oldItems)
          if ((oi['id'] ?? '').toString().trim().isNotEmpty)
            oi['id'].toString().trim(),
      };
      final Set<String> retainedIds = {};

      for (final ni in rawItems) {
        final existingId = (ni['id'] ?? '').toString().trim();
        final qty = int.tryParse((ni['quantity'] ?? 1).toString()) ?? 1;
        final rate = double.tryParse(
                (ni['unit_price'] ?? ni['unitPrice'] ?? ni['rate'] ?? 0).toString()) ??
            0.0;
        final disc = double.tryParse((ni['discount'] ?? 0).toString()) ?? 0.0;
        final subtotal =
            double.tryParse((ni['subtotal'] ?? '').toString()) ?? ((qty * rate) - disc);
        final itemSize = (ni['size'] ?? '').toString().trim();
        final itemColour = (ni['colour'] ?? ni['color'] ?? '').toString().trim();
        final itemPayload = <String, dynamic>{
          'purchase_id': purchaseId,
          if ((ni['item_id'] ?? ni['itemId']) != null)
            'item_id': (ni['item_id'] ?? ni['itemId']).toString(),
          'item_name': (ni['item_name'] ?? ni['itemName'] ?? 'Product').toString(),
          'size': itemSize.isEmpty ? 'Standard' : itemSize,
          'colour': itemColour.isEmpty ? 'Default' : itemColour,
          'quantity': qty,
          'unit_price': rate,
          'discount': disc,
          'subtotal': subtotal,
        };

        if (existingId.isNotEmpty && oldIds.contains(existingId)) {
          retainedIds.add(existingId);
          await _db
              .from('purchase_items')
              .update(itemPayload)
              .eq('id', existingId);
        } else {
          await _db.from('purchase_items').insert(itemPayload);
        }
      }

      for (final removedId in oldIds.difference(retainedIds)) {
        await _db.from('purchase_items').delete().eq('id', removedId);
      }

      // If Confirmed or Received, apply net stock quantity deltas to items_size & stock_movements
      final statusLower =
          (beforePurchase['status'] ?? '').toString().trim().toLowerCase();
      String? branchId;
      if (branch != null && branch.trim().isNotEmpty) {
        branchId = await _getBranchId(branch);
      }
      branchId ??= beforePurchase['branchId']?.toString();

      if (statusLower == 'confirmed' || statusLower == 'received') {
        final deltas = PurchaseEditAuditHelper.computeStockDeltas(oldItems, rawItems);
        if (deltas.isNotEmpty) {
          await _applyPurchaseEditStockDeltas(
            purchaseId: purchaseId,
            invoiceNo: invoiceNo,
            branchId: branchId,
            deltas: deltas,
            editReason: editReason,
            userId: userId,
            userName: userName,
          );
        }
      }

      // Persist audit entry (dedicated table + central activity_logs)
      final cleanReason = (editReason ?? '').trim();
      final changesJson = changes.map((c) => c.toJson()).toList();
      final resolvedActorName =
          (userName != null && userName.trim().isNotEmpty) ? userName.trim() : 'Staff';
      final resolvedActorRole = (userRole ?? '').trim();

      try {
        await _db.from('purchase_audit_logs').insert({
          'purchase_id': purchaseId,
          'branch_id': ?branchId,
          'edited_by': ?userId,
          'edited_by_name': resolvedActorName,
          'edited_by_role': resolvedActorRole,
          'edit_reason': cleanReason.isNotEmpty ? cleanReason : null,
          'changes': changesJson,
          'previous_snapshot': {
            'invoice_no': beforePurchase['purchaseNumber'],
            'supplier_id': beforePurchase['supplierId'],
            'grand_total': beforePurchase['grandTotal'],
            'items_count': oldItems.length,
          },
          'new_snapshot': {
            'invoice_no': invoiceNo,
            'supplier_id': supplierId,
            'grand_total': grandTotal,
            'items_count': rawItems.length,
          },
        });
      } catch (e) {
        debugPrint('[ApiService] purchase_audit_logs insert notice: $e');
      }

      try {
        final changeSummary = changes.isEmpty
            ? 'Updated bill $invoiceNo'
            : changes
                .take(4)
                .map((c) => '${c.label}: ${c.oldValue} -> ${c.newValue}')
                .join('; ');
        await _db.from('activity_logs').insert({
          'user_id': ?userId,
          'user_name': resolvedActorName,
          'user_role': resolvedActorRole.isNotEmpty ? resolvedActorRole : 'staff',
          'branch_name': (branch ?? beforePurchase['branch'] ?? 'Main Store').toString(),
          'action_type': 'PURCHASE_EDITED',
          'description': cleanReason.isNotEmpty
              ? 'Edited Bill $invoiceNo ($cleanReason): $changeSummary'
              : 'Edited Bill $invoiceNo: $changeSummary',
          'metadata': {
            'purchase_id': purchaseId,
            'invoice_no': invoiceNo,
            'edit_reason': cleanReason,
            'changes': changesJson,
          },
        });
      } catch (e) {
        debugPrint('[ApiService] activity_logs purchase edit insert notice: $e');
      }

      final freshDetails = await getPurchaseDetails(purchaseId);
      return {
        'purchase': freshDetails ?? updatedPurchase,
        'changesCount': changes.length,
      };
    } catch (e) {
      throw Exception('Failed to update purchase bill: $e');
    }
  }

  Future<void> _applyPurchaseEditStockDeltas({
    required String purchaseId,
    required String invoiceNo,
    String? branchId,
    required List<StockDeltaEntry> deltas,
    String? editReason,
    String? userId,
    String? userName,
  }) async {
    for (final delta in deltas) {
      final rows = await _db
          .from('items_size')
          .select('id, size, variant_name, stock, cost_price')
          .eq('item_id', delta.itemId)
          .order('created_at', ascending: true);
      final sizeRows = rows
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      final targetSz = delta.size.trim().toLowerCase();
      final targetCol = delta.colour.trim().toLowerCase();

      Map<String, dynamic>? matchedRow;
      for (final r in sizeRows) {
        final rSz = ((r['size'] ?? '').toString().trim().isEmpty
                ? 'standard'
                : r['size'].toString().trim().toLowerCase());
        final rCol = ((r['variant_name'] ?? '').toString().trim().isEmpty
                ? 'default'
                : r['variant_name'].toString().trim().toLowerCase());
        if (rSz == targetSz && rCol == targetCol) {
          matchedRow = r;
          break;
        }
      }
      if (matchedRow == null) {
        for (final r in sizeRows) {
          final rSz = ((r['size'] ?? '').toString().trim().isEmpty
                  ? 'standard'
                  : r['size'].toString().trim().toLowerCase());
          if (rSz == targetSz) {
            matchedRow = r;
            break;
          }
        }
      }
      if (matchedRow == null && sizeRows.isNotEmpty) {
        matchedRow = sizeRows.first;
      }

      String? skuId = matchedRow?['id']?.toString();
      int skuPrevStock = 0;
      int skuNextStock = delta.quantityDelta.clamp(0, 10000000);
      if (skuId != null) {
        skuPrevStock = int.tryParse((matchedRow!['stock'] ?? 0).toString()) ?? 0;
        skuNextStock = (skuPrevStock + delta.quantityDelta).clamp(0, 10000000);
        await _db.from('items_size').update({
          'stock': skuNextStock,
          if (delta.unitPrice > 0) 'last_purchase_rate': delta.unitPrice,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', skuId);
      } else if (delta.quantityDelta > 0) {
        final inserted = await _db
            .from('items_size')
            .insert({
              'item_id': delta.itemId,
              'variant_id': delta.itemId,
              'item_name': delta.itemName,
              'variant_name': delta.colour.toLowerCase() == 'default' ? null : delta.colour,
              'size': delta.size,
              'stock': delta.quantityDelta,
              'cost_price': delta.unitPrice,
              'last_purchase_rate': delta.unitPrice,
              'avg_purchase_cost': delta.unitPrice,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .select('id')
            .maybeSingle();
        skuId = inserted?['id']?.toString();
      }

      try {
        await _db.from('items').update({
          'stock_updated_at': DateTime.now().toIso8601String(),
        }).eq('id', delta.itemId);
      } catch (_) {}

      try {
        await _db.from('stock_movements').insert({
          'branch_id': ?branchId,
          'reference_id': purchaseId,
          'reference_type': 'purchase_edit',
          'item_id': delta.itemId,
          'item_size_id': ?skuId,
          'item_name': delta.itemName,
          'size': delta.size,
          'colour': delta.colour,
          'movement_type': 'Purchase Edit',
          'previous_stock': skuPrevStock,
          'quantity_in': delta.quantityDelta > 0 ? delta.quantityDelta : 0,
          'quantity_out': delta.quantityDelta < 0 ? -delta.quantityDelta : 0,
          'updated_stock': skuNextStock,
          'purchase_rate': delta.unitPrice,
          'user_id': ?userId,
          'user_name': userName,
          'remarks': (editReason ?? '').trim().isNotEmpty
              ? 'Bill $invoiceNo edited: ${editReason!.trim()}'
              : 'Bill $invoiceNo edited',
        });
      } catch (e) {
        debugPrint('[ApiService] stock_movements purchase edit notice: $e');
      }
    }
  }

  Future<dynamic> createPurchase(
    Map<String, dynamic> purchase, {
    String? branch,
    XFile? billFile,
    String? userId,
    String? userName,
  }) async {
    try {
      String billUrl =
          (purchase['billUrl'] ?? purchase['billMediaUrl'] ?? '').toString().trim();
      if (billFile != null) {
        billUrl = await _uploadBill(billFile);
      } else if (billUrl.isEmpty && purchase['billBytes'] is Uint8List) {
        final rawBytes = purchase['billBytes'] as Uint8List;
        if (rawBytes.isNotEmpty) {
          final fileName =
              (purchase['billFileName'] ?? 'invoice.pdf').toString().trim();
          final mime = (purchase['billMimeType'] ?? '').toString().trim();
          try {
            billUrl = await _uploadBillBytes(
              bytes: rawBytes,
              fileName: fileName.isNotEmpty ? fileName : 'invoice.pdf',
              mimeType: mime.isNotEmpty ? mime : null,
            );
          } catch (uploadErr) {
            debugPrint('[ApiService] Bill attachment upload skipped: $uploadErr');
          }
        }
      }

      final branchId = await _getBranchId(branch ?? 'Main Store');
      final items = purchase['items'] as List? ?? [];

      final itemsForRpc = items.map((item) {
        final qty = int.tryParse(item['quantity']?.toString() ?? '1') ?? 1;
        final unitPrice = double.tryParse(item['unitPrice']?.toString() ?? item['rate']?.toString() ?? '0') ?? 0;
        final disc = double.tryParse(item['discount']?.toString() ?? '0') ?? 0;
        final subtotal = double.tryParse(item['subtotal']?.toString() ?? item['totalAmount']?.toString() ?? '0') ??
            ((qty * unitPrice) - disc);

        return {
          'item_id': item['itemId'] ?? item['id'],
          'item_name': item['itemName'] ?? item['name'] ?? 'Product',
          'size': item['size'] ?? '',
          'colour': item['colour'] ?? item['color'] ?? '',
          'quantity': qty,
          'unit_price': unitPrice,
          'discount': disc,
          'subtotal': subtotal,
        };
      }).toList();

      final totalQty = itemsForRpc.fold<int>(0, (sum, it) => sum + (it['quantity'] as int));
      final subtotalSum = itemsForRpc.fold<double>(0.0, (sum, it) => sum + (it['subtotal'] as double));
      final discount = double.tryParse(purchase['discount']?.toString() ?? '0') ?? 0;
      final addCharges = double.tryParse(purchase['additionalCharges']?.toString() ?? '0') ?? 0;
      final grandTotal = double.tryParse(purchase['grandTotal']?.toString() ?? '0') ??
          (subtotalSum - discount + addCharges);

      final purchaseStatus = purchase['status'] ?? 'Confirmed'; // 'Draft' or 'Confirmed'
      final rawPaymentStatus =
          (purchase['paymentStatus'] ?? 'Unpaid').toString();
      final rawPaid =
          double.tryParse((purchase['paidAmount'] ?? '').toString()) ?? 0.0;
      final double initialPaid = rawPaymentStatus.toLowerCase() == 'paid'
          ? grandTotal
          : (rawPaymentStatus.toLowerCase() == 'partial'
              ? rawPaid.clamp(0.0, grandTotal)
              : 0.0);
      final String effectivePaymentStatus =
          (grandTotal > 0 && initialPaid >= grandTotal - 0.009)
              ? 'Paid'
              : rawPaymentStatus;
      final purchaseDateIso =
          (purchase['date'] ?? DateTime.now().toIso8601String()).toString();
      final paymentMode = (purchase['paymentMethod'] ?? 'Cash').toString();

      final response = await _db.rpc('create_purchase_with_items', params: {
        'p_branch_id': branchId,
        'p_supplier_id': purchase['supplierId'],
        'p_user_id': userId,
        'p_user_name': userName ?? 'Staff',
        'p_invoice_no': purchase['invoiceNo'] ?? purchase['purchaseNumber'] ?? 'PO-${DateTime.now().millisecondsSinceEpoch}',
        'p_total_amount': subtotalSum,
        'p_discount': discount,
        'p_additional_charges': addCharges,
        'p_grand_total': grandTotal,
        'p_total_quantity': totalQty,
        'p_payment_mode': paymentMode,
        'p_payment_status': effectivePaymentStatus,
        'p_payment_details': purchase['paymentDetails'] ?? '',
        'p_status': purchaseStatus,
        'p_purchase_type': purchase['purchaseType'] ?? 'manual',
        'p_purchase_date': purchaseDateIso,
        'p_bill_media_url': billUrl,
        'p_notes': purchase['notes'] ?? '',
        'p_items': itemsForRpc,
      });

      final newPurchaseId = response?.toString() ?? '';
      if (newPurchaseId.isNotEmpty && initialPaid > 0.009) {
        final paymentDateIso =
            (purchase['paymentDate'] ?? purchaseDateIso).toString();
        final paymentRef =
            (purchase['paymentReferenceNo'] ?? '').toString().trim();
        final paymentRemarks =
            (purchase['paymentRemarks'] ?? '').toString().trim();
        final effectiveRemarks = paymentRemarks.isNotEmpty
            ? paymentRemarks
            : 'Initial payment with order';
        final attachBytes = purchase['paymentAttachmentBytes'] as Uint8List?;
        final attachName =
            (purchase['paymentAttachmentName'] ?? '').toString().trim();
        final attachMime =
            (purchase['paymentAttachmentMime'] ?? '').toString().trim();

        String attachmentUrl = '';
        if (attachBytes != null &&
            attachBytes.isNotEmpty &&
            attachName.isNotEmpty) {
          attachmentUrl = await uploadPurchasePaymentProof(
            purchaseId: newPurchaseId,
            bytes: attachBytes,
            fileName: attachName,
            mimeType: attachMime.isNotEmpty ? attachMime : null,
          );
        }

        try {
          await _db.from('purchase_payments').insert({
            'purchase_id': newPurchaseId,
            'branch_id': ?branchId,
            'amount': initialPaid,
            'payment_date': paymentDateIso,
            'payment_mode': paymentMode,
            if (paymentRef.isNotEmpty) 'reference_no': paymentRef,
            'remarks': effectiveRemarks,
            if (attachmentUrl.isNotEmpty) 'attachment_url': attachmentUrl,
            if (attachName.isNotEmpty) 'attachment_name': attachName,
            if (attachMime.isNotEmpty) 'attachment_mime': attachMime,
            if (userId != null && _isValidUuid(userId)) 'user_id': userId,
            if (userName != null && userName.isNotEmpty) 'user_name': userName,
          });
        } catch (e) {
          debugPrint('[ApiService] Initial purchase_payments insert skipped: $e');
        }

        final detailsJson = jsonEncode({
          'paidAmount': initialPaid,
          'payments': [
            {
              'id': '',
              'amount': initialPaid,
              'paymentDate': paymentDateIso,
              'createdAt': DateTime.now().toUtc().toIso8601String(),
              'paymentMode': paymentMode,
              'referenceNo': paymentRef,
              'remarks': effectiveRemarks,
              'attachmentUrl': attachmentUrl,
              'attachmentName': attachName,
              'attachmentMime': attachMime,
            },
          ],
        });
        final patchPayload = <String, dynamic>{
          'paid_amount': initialPaid,
          'payment_status': effectivePaymentStatus,
          'payment_mode': paymentMode,
          'payment_details': detailsJson,
        };
        try {
          await _db.from('purchases').update(patchPayload).eq('id', newPurchaseId);
        } catch (e) {
          final errStr = e.toString();
          if (errStr.contains('paid_amount') ||
              errStr.contains('42703') ||
              errStr.contains('PGRST204')) {
            patchPayload.remove('paid_amount');
            await _db.from('purchases').update(patchPayload).eq('id', newPurchaseId);
          }
        }
      }

      return {
        'id': response,
        'purchaseNumber': purchase['invoiceNo'] ?? purchase['purchaseNumber'],
        'grandTotal': grandTotal,
        'paidAmount': initialPaid,
        'remainingAmount': (grandTotal - initialPaid).clamp(0.0, grandTotal),
        'paymentStatus': effectivePaymentStatus,
        'status': purchaseStatus,
        'createdAt': DateTime.now().toIso8601String(),
      };
    } catch (e) {
      throw Exception('Failed to create purchase: $e');
    }
  }

  Future<bool> confirmPurchase(
    String purchaseId, {
    String? userId,
    String? userName,
  }) async {
    try {
      final res = await _db.rpc('confirm_purchase', params: {
        'p_purchase_id': purchaseId,
        'p_user_id': userId,
        'p_user_name': userName,
      });
      return res == true;
    } catch (e) {
      throw Exception('Failed to confirm purchase: $e');
    }
  }

  Future<String> uploadPurchasePaymentProof({
    required String purchaseId,
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    final safeName = fileName.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ext = safeName.contains('.') ? safeName.split('.').last.toLowerCase() : 'png';
    final resolvedMime = (mimeType != null && mimeType.isNotEmpty)
        ? mimeType
        : (ext == 'pdf' ? 'application/pdf' : 'image/${ext == 'jpg' ? 'jpeg' : ext}');
    final storagePath =
        'payments/${purchaseId}_${DateTime.now().millisecondsSinceEpoch}_$safeName';

    await _db.storage.from('purchase-bills').uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: resolvedMime, upsert: true),
        );
    return _db.storage.from('purchase-bills').getPublicUrl(storagePath);
  }

  Future<Map<String, dynamic>> recordPurchasePayment({
    required String purchaseId,
    required double amount,
    required DateTime paymentDate,
    required String paymentMode,
    String? referenceNo,
    String? remarks,
    Uint8List? attachmentBytes,
    String? attachmentName,
    String? attachmentMime,
    String? branch,
    String? userId,
    String? userName,
  }) async {
    if (amount <= 0) {
      throw Exception('Payment amount must be greater than zero.');
    }

    final existingDetails = await getPurchaseDetails(purchaseId);
    if (existingDetails == null) {
      throw Exception('Purchase order not found.');
    }

    final grandTotal = (existingDetails['grandTotal'] as num?)?.toDouble() ?? 0.0;
    final previousPaid = (existingDetails['paidAmount'] as num?)?.toDouble() ?? 0.0;
    final existingPayments = List<Map<String, dynamic>>.from(
      (existingDetails['payments'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );

    final double newPaidAmount =
        (previousPaid + amount).clamp(0.0, grandTotal > 0 ? grandTotal : double.infinity);
    final String newPaymentStatus =
        (grandTotal > 0 && newPaidAmount >= grandTotal - 0.009)
            ? 'Paid'
            : 'Partial';

    String attachmentUrl = '';
    if (attachmentBytes != null &&
        attachmentName != null &&
        attachmentName.trim().isNotEmpty) {
      attachmentUrl = await uploadPurchasePaymentProof(
        purchaseId: purchaseId,
        bytes: attachmentBytes,
        fileName: attachmentName,
        mimeType: attachmentMime,
      );
    }

    final paymentIso = paymentDate.toUtc().toIso8601String();
    final paymentRecord = {
      'purchase_id': purchaseId,
      if (existingDetails['branchId'] != null)
        'branch_id': existingDetails['branchId'],
      'amount': amount,
      'payment_date': paymentIso,
      'payment_mode': paymentMode,
      if (referenceNo != null && referenceNo.trim().isNotEmpty)
        'reference_no': referenceNo.trim(),
      if (remarks != null && remarks.trim().isNotEmpty)
        'remarks': remarks.trim(),
      if (attachmentUrl.isNotEmpty) 'attachment_url': attachmentUrl,
      if (attachmentName != null && attachmentName.trim().isNotEmpty)
        'attachment_name': attachmentName.trim(),
      if (attachmentMime != null && attachmentMime.trim().isNotEmpty)
        'attachment_mime': attachmentMime.trim(),
      if (userId != null && _isValidUuid(userId)) 'user_id': userId,
      if (userName != null && userName.trim().isNotEmpty)
        'user_name': userName.trim(),
    };

    try {
      await _db.from('purchase_payments').insert(paymentRecord);
    } catch (e) {
      debugPrint('[ApiService] purchase_payments insert skipped/fallback: $e');
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final normalizedNewEntry = {
      'id': '',
      'amount': amount,
      'paymentDate': paymentIso,
      'createdAt': nowIso,
      'paymentMode': paymentMode,
      'referenceNo': (referenceNo ?? '').trim(),
      'remarks': (remarks ?? '').trim(),
      'attachmentUrl': attachmentUrl,
      'attachmentName': (attachmentName ?? '').trim(),
      'attachmentMime': (attachmentMime ?? '').trim(),
    };

    final combinedPayments = [...existingPayments, normalizedNewEntry];
    final paymentDetailsPayload = jsonEncode({
      'paidAmount': newPaidAmount,
      'payments': combinedPayments,
    });

    final updatePayload = <String, dynamic>{
      'paid_amount': newPaidAmount,
      'payment_status': newPaymentStatus,
      'payment_mode': paymentMode,
      'payment_details': paymentDetailsPayload,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    try {
      await _db.from('purchases').update(updatePayload).eq('id', purchaseId);
    } catch (e) {
      final errStr = e.toString();
      if (errStr.contains('paid_amount') || errStr.contains('42703') || errStr.contains('PGRST204')) {
        final fallbackPayload = Map<String, dynamic>.from(updatePayload)
          ..remove('paid_amount');
        await _db.from('purchases').update(fallbackPayload).eq('id', purchaseId);
      } else {
        rethrow;
      }
    }

    DataRepository().invalidatePurchases(branch);
    return {
      'purchaseId': purchaseId,
      'paidAmount': newPaidAmount,
      'remainingAmount': (grandTotal - newPaidAmount).clamp(0.0, grandTotal),
      'paymentStatus': newPaymentStatus,
    };
  }

  // ─── STOCK ADJUSTMENTS & MOVEMENTS ─────────────────────────────────

  Future<String> createStockAdjustment({
    required String itemId,
    String? itemSizeId,
    required String adjustmentType, // 'stock_in' | 'stock_out'
    required int quantity,
    double? purchaseRate,
    String? supplierId,
    required String reason,
    String? remarks,
    String? branch,
    String? userId,
    String? userName,
    String? idempotencyKey,
  }) async {
    try {
      final branchId = await _getBranchId(branch ?? 'Main Store');
      final res = await _db.rpc('create_stock_adjustment', params: {
        'p_branch_id': branchId,
        'p_item_id': itemId,
        'p_item_size_id': itemSizeId,
        'p_adjustment_type': adjustmentType,
        'p_quantity': quantity,
        'p_purchase_rate': purchaseRate,
        'p_supplier_id': supplierId,
        'p_reason': reason,
        'p_remarks': remarks,
        'p_user_id': userId,
        'p_user_name': userName,
        'p_idempotency_key': idempotencyKey,
      });
      DataRepository().invalidateCache('inventory');
      DataRepository().invalidateCache('stock_movements');
      DataRepository().getInventory(branch: branch, forceRefresh: true);
      return res.toString();
    } catch (e) {
      debugPrint('[ApiService] RPC create_stock_adjustment failed ($e). Executing direct database transaction...');
      try {
        return await _fallbackCreateStockAdjustment(
          itemId: itemId,
          itemSizeId: itemSizeId,
          adjustmentType: adjustmentType,
          quantity: quantity,
          purchaseRate: purchaseRate,
          supplierId: supplierId,
          reason: reason,
          remarks: remarks,
          branch: branch,
          userId: userId,
          userName: userName,
          idempotencyKey: idempotencyKey,
        );
      } catch (fallbackErr) {
        throw Exception('Failed to create stock adjustment: $fallbackErr');
      }
    }
  }

  Future<String> _fallbackCreateStockAdjustment({
    required String itemId,
    String? itemSizeId,
    required String adjustmentType,
    required int quantity,
    double? purchaseRate,
    String? supplierId,
    required String reason,
    String? remarks,
    String? branch,
    String? userId,
    String? userName,
    String? idempotencyKey,
  }) async {
    final rawBranchId = await _getBranchId(branch ?? 'Main Store');
    final String? branchId = (rawBranchId != null && _isValidUuid(rawBranchId)) ? rawBranchId : null;
    final String? validSupplierId = (supplierId != null && _isValidUuid(supplierId)) ? supplierId : null;
    final String? validUserId = (userId != null && _isValidUuid(userId)) ? userId : null;
    final String? validSizeId = (itemSizeId != null && _isValidUuid(itemSizeId)) ? itemSizeId : null;

    // Idempotency check
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      try {
        final existing = await _db
            .from('stock_adjustments')
            .select('id')
            .eq('idempotency_key', idempotencyKey)
            .maybeSingle();
        if (existing != null && existing['id'] != null) {
          return existing['id'].toString();
        }
      } catch (_) {}
    }

    // 1. Fetch item from items table
    final itemRow = await _db
        .from('items')
        .select('*')
        .eq('id', itemId)
        .maybeSingle();

    if (itemRow == null) {
      throw Exception('Item not found in inventory: $itemId');
    }

    final String itemName = (itemRow['item_name'] ?? itemRow['name'] ?? 'Item').toString();
    String sku = (itemRow['barcode'] ?? itemRow['sku'] ?? '').toString();
    int prevStock = int.tryParse(itemRow['stock']?.toString() ?? '0') ?? 0;
    String? sizeName;
    String? colorName = itemRow['color']?.toString();

    // 2. If variant specified, fetch variant details and stock from items_size
    if (validSizeId != null) {
      final sizeRow = await _db
          .from('items_size')
          .select('*')
          .eq('id', validSizeId)
          .maybeSingle();

      if (sizeRow != null) {
        sizeName = sizeRow['size']?.toString();
        prevStock = int.tryParse(sizeRow['stock']?.toString() ?? '0') ?? 0;
        if (sizeRow['barcode'] != null && sizeRow['barcode'].toString().isNotEmpty) {
          sku = sizeRow['barcode'].toString();
        }
        if (sizeRow['variant_name'] != null && sizeRow['variant_name'].toString().isNotEmpty) {
          colorName = sizeRow['variant_name'].toString();
        }
      }
    }

    // 3. Calculate updated stock
    final isStockIn = adjustmentType == 'stock_in';
    final int updatedStock = isStockIn ? (prevStock + quantity) : (prevStock - quantity);
    if (!isStockIn && updatedStock < 0 && reason != 'Stock Correction') {
      throw Exception('Stock Out quantity exceeds current stock ($prevStock pcs)');
    }
    final String mvtType = isStockIn ? 'Manual Stock In' : 'Manual Stock Out';

    // 4. Update stock in DB
    if (validSizeId != null) {
      // Update items_size
      await _db.from('items_size').update({
        'stock': updatedStock,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', validSizeId);

      // Sync aggregate parent item stock
      try {
        final allSizes = await _db.from('items_size').select('stock').eq('item_id', itemId);
        int sumStock = 0;
        for (var s in (allSizes as List)) {
          sumStock += (int.tryParse(s['stock']?.toString() ?? '0') ?? 0);
        }
        await _db.from('items').update({
          'stock': sumStock,
          'stock_updated_at': DateTime.now().toIso8601String(),
        }).eq('id', itemId);
      } catch (syncErr) {
        debugPrint('[ApiService] Aggregate stock sync warning: $syncErr');
      }
    } else {
      await _db.from('items').update({
        'stock': updatedStock,
        'stock_updated_at': DateTime.now().toIso8601String(),
      }).eq('id', itemId);
    }

    // 5. Insert adjustment record
    String newAdjId = '';
    try {
      final adjPayload = <String, dynamic>{
        'branch_id': ?branchId,
        'item_id': itemId,
        'item_size_id': ?validSizeId,
        'adjustment_type': adjustmentType,
        'quantity': quantity,
        'purchase_rate': ?purchaseRate,
        'supplier_id': ?validSupplierId,
        'reason': reason,
        if (remarks != null && remarks.isNotEmpty) 'remarks': remarks,
        'previous_stock': prevStock,
        'updated_stock': updatedStock,
        'user_id': ?validUserId,
        'user_name': ?userName,
        'idempotency_key': ?idempotencyKey,
      };

      final adjRes = await _db.from('stock_adjustments').insert(adjPayload).select('id').maybeSingle();
      newAdjId = adjRes?['id']?.toString() ?? '';
    } catch (adjErr) {
      debugPrint('[ApiService] stock_adjustments insert warning: $adjErr');
    }

    // 6. Insert stock movement record
    try {
      final mvtPayload = <String, dynamic>{
        'branch_id': ?branchId,
        if (newAdjId.isNotEmpty && _isValidUuid(newAdjId)) 'reference_id': newAdjId,
        'reference_type': 'manual_adjustment',
        'item_id': itemId,
        'item_size_id': ?validSizeId,
        'item_name': itemName,
        'sku': sku,
        'size': ?sizeName,
        'colour': ?colorName,
        'movement_type': mvtType,
        'previous_stock': prevStock,
        'quantity_in': isStockIn ? quantity : 0,
        'quantity_out': isStockIn ? 0 : quantity,
        'updated_stock': updatedStock,
        'purchase_rate': ?purchaseRate,
        'user_id': ?validUserId,
        'user_name': ?userName,
        'remarks': (remarks != null && remarks.isNotEmpty) ? remarks : reason,
      };
      await _db.from('stock_movements').insert(mvtPayload);
    } catch (mvtErr) {
      debugPrint('[ApiService] stock_movements insert warning: $mvtErr');
    }

    DataRepository().invalidateCache('inventory');
    DataRepository().invalidateCache('stock_movements');
    return newAdjId.isNotEmpty ? newAdjId : 'adj-${DateTime.now().millisecondsSinceEpoch}';
  }

  // ─── BRANCH STOCK TRANSFERS ──────────────────────────────────────────

  Future<String> transferStockBetweenBranches({
    required String fromBranch,
    required String toBranch,
    required List<Map<String, dynamic>> items,
    String? notes,
    String? userId,
    String? userName,
    String? idempotencyKey,
  }) async {
    try {
      final fromBranchId = await _getBranchId(fromBranch);
      final toBranchId = await _getBranchId(toBranch);
      if (fromBranchId == null || toBranchId == null) {
        throw Exception('Invalid source or destination branch specified.');
      }
      if (fromBranchId == toBranchId) {
        throw Exception('Source and destination branches cannot be the same.');
      }

      final res = await _db.rpc('transfer_stock_between_branches', params: {
        'p_from_branch_id': fromBranchId,
        'p_to_branch_id': toBranchId,
        'p_items': items,
        'p_notes': notes,
        'p_user_id': userId,
        'p_user_name': userName,
        'p_idempotency_key': idempotencyKey,
      });

      DataRepository().invalidateCache('inventory');
      DataRepository().invalidateCache('stock_movements');
      DataRepository().getInventory(branch: fromBranch, forceRefresh: true);
      DataRepository().getInventory(branch: toBranch, forceRefresh: true);
      return res.toString();
    } catch (e) {
      debugPrint('[ApiService] RPC transfer_stock_between_branches failed ($e). Executing direct database transaction fallback...');
      try {
        return await _fallbackTransferStockBetweenBranches(
          fromBranch: fromBranch,
          toBranch: toBranch,
          items: items,
          notes: notes,
          userId: userId,
          userName: userName,
          idempotencyKey: idempotencyKey,
        );
      } catch (fallbackErr) {
        throw Exception('Failed to transfer stock: $fallbackErr');
      }
    }
  }

  Future<String> _fallbackTransferStockBetweenBranches({
    required String fromBranch,
    required String toBranch,
    required List<Map<String, dynamic>> items,
    String? notes,
    String? userId,
    String? userName,
    String? idempotencyKey,
  }) async {
    final fromBranchId = await _getBranchId(fromBranch);
    final toBranchId = await _getBranchId(toBranch);
    if (fromBranchId == null || toBranchId == null) {
      throw Exception('Branch not found');
    }
    if (fromBranchId == toBranchId) {
      throw Exception('Source and destination branches cannot be the same.');
    }

    final validUserId = (userId != null && _isValidUuid(userId)) ? userId : null;

    // Idempotency check
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      try {
        final existing = await _db
            .from('stock_transfers')
            .select('id')
            .eq('idempotency_key', idempotencyKey)
            .maybeSingle();
        if (existing != null && existing['id'] != null) {
          return existing['id'].toString();
        }
      } catch (_) {}
    }

    // 1. Create stock_transfers header
    String newTransferId = '';
    try {
      final transferPayload = <String, dynamic>{
        'from_branch_id': fromBranchId,
        'to_branch_id': toBranchId,
        'status': 'completed',
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        'user_id': ?validUserId,
        'user_name': ?userName,
        'idempotency_key': ?idempotencyKey,
      };
      final tRes = await _db.from('stock_transfers').insert(transferPayload).select('id').maybeSingle();
      newTransferId = tRes?['id']?.toString() ?? '';
    } catch (tErr) {
      debugPrint('[ApiService] stock_transfers insert warning: $tErr');
      newTransferId = 'tr-${DateTime.now().millisecondsSinceEpoch}';
    }

    int totalItems = 0;
    int totalQty = 0;

    for (var it in items) {
      final itemId = it['item_id']?.toString() ?? it['itemId']?.toString() ?? '';
      final rawSizeId = it['item_size_id']?.toString() ?? it['itemSizeId']?.toString();
      final itemSizeId = (rawSizeId != null && _isValidUuid(rawSizeId)) ? rawSizeId : null;
      final quantity = int.tryParse(it['quantity']?.toString() ?? '1') ?? 1;
      if (itemId.isEmpty || quantity <= 0) continue;

      // Fetch source item metadata
      final srcItem = await _db.from('items').select('*').eq('id', itemId).maybeSingle();
      if (srcItem == null) continue;

      final itemName = (srcItem['item_name'] ?? srcItem['name'] ?? 'Item').toString();

      // Resolve size & stock from items_size table
      Map<String, dynamic>? srcSize;
      if (itemSizeId != null) {
        srcSize = await _db.from('items_size').select('*').eq('id', itemSizeId).maybeSingle();
      }
      if (srcSize == null) {
        final querySize = (it['size'] ?? '').toString().trim();
        final queryColor = (it['color'] ?? it['variant_name'] ?? '').toString().trim();
        if (querySize.isNotEmpty && queryColor.isNotEmpty) {
          try {
            srcSize = await _db
                .from('items_size')
                .select('*')
                .eq('item_id', itemId)
                .eq('size', querySize)
                .eq('variant_name', queryColor)
                .maybeSingle();
          } catch (_) {}
        }
        if (srcSize == null && querySize.isNotEmpty) {
          try {
            srcSize = await _db
                .from('items_size')
                .select('*')
                .eq('item_id', itemId)
                .eq('size', querySize)
                .maybeSingle();
          } catch (_) {}
        }
        if (srcSize == null) {
          try {
            srcSize = await _db
                .from('items_size')
                .select('*')
                .eq('item_id', itemId)
                .gt('stock', 0)
                .limit(1)
                .maybeSingle();
          } catch (_) {}
        }
      }
      srcSize ??= await _db.from('items_size').select('*').eq('item_id', itemId).limit(1).maybeSingle();

      final effectiveSizeId = srcSize?['id']?.toString() ?? itemSizeId;
      final sizeVal = srcSize?['size']?.toString() ?? it['size']?.toString() ?? 'Standard';
      final colorVal = (srcSize?['variant_name'] ?? srcSize?['colour'] ?? srcItem['color'] ?? it['color'])?.toString();
      final sku = (srcSize?['barcode'] ?? srcItem['barcode'] ?? srcItem['sku'] ?? it['barcode'] ?? '').toString();
      final fromStock = int.tryParse(srcSize?['stock']?.toString() ?? '0') ?? 0;

      final resolvedCost = double.tryParse((srcSize?['cost_price'] ?? it['cost_price'] ?? it['costPrice'] ?? srcItem['price'] ?? srcItem['cost_price'] ?? '0').toString()) ?? 0.0;
      final resolvedRetail = double.tryParse((srcSize?['retail_price'] ?? it['retail_price'] ?? it['retailPrice'] ?? srcItem['retail_price'] ?? '0').toString()) ?? 0.0;

      if (fromStock < quantity) {
        throw Exception('Insufficient stock for $itemName (Available: $fromStock, Requested: $quantity)');
      }

      // 1. Deduct from source branch items_size
      if (effectiveSizeId != null && _isValidUuid(effectiveSizeId)) {
        final newSizeStock = (fromStock - quantity) < 0 ? 0 : (fromStock - quantity);
        await _db.from('items_size').update({
          'stock': newSizeStock,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', effectiveSizeId);
      }

      // Touch stock_updated_at on source item
      try {
        await _db.from('items').update({
          'stock_updated_at': DateTime.now().toIso8601String(),
        }).eq('id', itemId);
      } catch (_) {}

      // 2. Find or create item in target branch
      String? targetItemId;

      try {
        final matched = await _db
            .from('items')
            .select('id')
            .eq('branch_id', toBranchId)
            .eq('item_name', itemName)
            .maybeSingle();
        targetItemId = matched?['id']?.toString();
      } catch (_) {
        try {
          final matched = await _db
              .from('items')
              .select('id')
              .eq('branch_id', toBranchId)
              .eq('name', itemName)
              .maybeSingle();
          targetItemId = matched?['id']?.toString();
        } catch (_) {}
      }

      if (targetItemId == null) {
        final itemInsertPayload = <String, dynamic>{
          'branch_id': toBranchId,
          'item_name': itemName,
          if (srcItem['category_id'] != null) 'category_id': srcItem['category_id'],
          if (srcItem['category_name'] != null) 'category_name': srcItem['category_name'],
          if (colorVal != null && colorVal.isNotEmpty) 'color': colorVal,
          if (srcItem['image_url'] != null) 'image_url': srcItem['image_url'],
          'price': resolvedCost,
          'retail_price': resolvedRetail,
          'stock': quantity,
          'has_variants': true,
          'variants_count': srcItem['variants_count'] ?? 1,
          'stock_updated_at': DateTime.now().toIso8601String(),
        };

        while (true) {
          try {
            final newItemRes = await _db.from('items').insert(itemInsertPayload).select('id').maybeSingle();
            targetItemId = newItemRes?['id']?.toString();
            break;
          } catch (err) {
            final errStr = err.toString();
            if (errStr.contains('PGRST204') || errStr.contains('Could not find') || errStr.contains('42703')) {
              final match = RegExp(r"Could not find the '([^']+)' column|column ([^ ]+) does not exist").firstMatch(errStr);
              final missingCol = match?.group(1) ?? match?.group(2);
              if (missingCol != null && itemInsertPayload.containsKey(missingCol)) {
                itemInsertPayload.remove(missingCol);
                continue;
              }
            }
            try {
              final minRes = await _db.from('items').insert({
                'branch_id': toBranchId,
                'item_name': itemName,
              }).select('id').maybeSingle();
              targetItemId = minRes?['id']?.toString();
            } catch (_) {}
            break;
          }
        }
      }

      // 3. Find or create variant row in items_size for target branch
      String? targetSizeId;
      int targetStock = 0;

      if (targetItemId != null) {
        try {
          var sQuery = _db
              .from('items_size')
              .select('id, stock, variant_name, cost_price, retail_price')
              .eq('item_id', targetItemId);

          if (sizeVal.isNotEmpty) {
            sQuery = sQuery.eq('size', sizeVal);
          }

          final existingSizes = await sQuery;
          Map<String, dynamic>? matchedSize;
          if (existingSizes.isNotEmpty) {
            if (colorVal != null && colorVal.isNotEmpty) {
              matchedSize = (existingSizes as List).firstWhere(
                (s) => (s['variant_name'] ?? '').toString().toLowerCase() == colorVal.toLowerCase(),
                orElse: () => existingSizes.first,
              );
            } else {
              matchedSize = existingSizes.first;
            }
          }

          if (matchedSize != null) {
            targetSizeId = matchedSize['id']?.toString();
            targetStock = int.tryParse(matchedSize['stock']?.toString() ?? '0') ?? 0;
            final updatedTargetStock = targetStock + quantity;
            final Map<String, dynamic> updateFields = {
              'stock': updatedTargetStock,
              'updated_at': DateTime.now().toIso8601String(),
            };
            final existingCost = double.tryParse(matchedSize['cost_price']?.toString() ?? '0') ?? 0.0;
            final existingRetail = double.tryParse(matchedSize['retail_price']?.toString() ?? '0') ?? 0.0;
            if (existingCost == 0 && resolvedCost > 0) {
              updateFields['cost_price'] = resolvedCost;
            }
            if (existingRetail == 0 && resolvedRetail > 0) {
              updateFields['retail_price'] = resolvedRetail;
            }
            await _db.from('items_size').update(updateFields).eq('id', targetSizeId!);
          } else {
            // Build a clean payload using only confirmed items_size columns:
            // id, item_id, variant_id, item_name, size, stock, cost_price,
            // retail_price, barcode, variant_name, image_url, last_purchase_rate,
            // avg_purchase_cost, created_at, updated_at
            // NOTE: 'color' column does NOT exist in items_size — use variant_name only.
            final newSizePayload = <String, dynamic>{
              'item_id': targetItemId,
              'variant_id': targetItemId, // required FK — same as item_id for top-level variants
              'item_name': itemName,
              'size': sizeVal.isNotEmpty ? sizeVal : 'Standard',
              'stock': quantity,
              'cost_price': resolvedCost,
              'retail_price': resolvedRetail,
              if (sku.isNotEmpty) 'barcode': sku,
              if (colorVal != null && colorVal.isNotEmpty) 'variant_name': colorVal,
              if (srcSize?['image_url'] != null) 'image_url': srcSize!['image_url'],
            };

            String? newSizeErr;
            try {
              final newSizeRes = await _db.from('items_size').insert(newSizePayload).select('id').maybeSingle();
              targetSizeId = newSizeRes?['id']?.toString();
            } catch (szErr) {
              newSizeErr = szErr.toString();
              debugPrint('[ApiService] items_size insert attempt 1 failed: $szErr');
              // Strip unrecognised columns and retry
              final retryPayload = Map<String, dynamic>.from(newSizePayload)
                ..remove('image_url');
              try {
                final retryRes = await _db.from('items_size').insert(retryPayload).select('id').maybeSingle();
                targetSizeId = retryRes?['id']?.toString();
                newSizeErr = null; // cleared — retry succeeded
              } catch (szErr2) {
                newSizeErr = szErr2.toString();
                debugPrint('[ApiService] items_size insert attempt 2 failed: $szErr2');
              }
            }

            if (targetSizeId == null) {
              throw Exception(
                'Failed to create variant row in destination branch for "$itemName" '
                'size=$sizeVal color=$colorVal. DB error: $newSizeErr',
              );
            }
            targetStock = 0;
          }

          try {
            await _db.from('items').update({
              'stock_updated_at': DateTime.now().toIso8601String(),
            }).eq('id', targetItemId);
          } catch (_) {}
        } catch (targetErr) {
          debugPrint('[ApiService] Target variant update warning: $targetErr');
        }
      }

      // 4. Insert stock_transfer_items
      if (_isValidUuid(newTransferId)) {
        try {
          await _db.from('stock_transfer_items').insert({
            'transfer_id': newTransferId,
            'item_id': itemId,
            if (effectiveSizeId != null && _isValidUuid(effectiveSizeId)) 'item_size_id': effectiveSizeId,
            'item_name': itemName,
            'size': sizeVal,
            'colour': colorVal,
            'quantity': quantity,
            'previous_stock_from': fromStock,
            'previous_stock_to': targetStock,
          });
        } catch (_) {}
      }

      // 5. Insert stock_movements for Transfer Out (source)
      try {
        await _db.from('stock_movements').insert({
          'branch_id': fromBranchId,
          if (_isValidUuid(newTransferId)) 'reference_id': newTransferId,
          'reference_type': 'stock_transfer',
          'item_id': itemId,
          if (effectiveSizeId != null && _isValidUuid(effectiveSizeId)) 'item_size_id': effectiveSizeId,
          'item_name': itemName,
          'sku': sku,
          'size': sizeVal,
          'colour': colorVal,
          'movement_type': 'Transfer Out',
          'previous_stock': fromStock,
          'quantity_in': 0,
          'quantity_out': quantity,
          'updated_stock': fromStock - quantity,
          'user_id': ?validUserId,
          'user_name': userName,
          'remarks': 'Transferred to $toBranch${notes != null && notes.isNotEmpty ? ": $notes" : ""}',
        });
      } catch (mvtErr) {
        debugPrint('[ApiService] stock_movements Transfer Out warning: $mvtErr');
      }

      // 6. Insert stock_movements for Transfer In (destination)
      if (targetItemId != null) {
        try {
          await _db.from('stock_movements').insert({
            'branch_id': toBranchId,
            if (_isValidUuid(newTransferId)) 'reference_id': newTransferId,
            'reference_type': 'stock_transfer',
            'item_id': targetItemId,
            if (targetSizeId != null && _isValidUuid(targetSizeId)) 'item_size_id': targetSizeId,
            'item_name': itemName,
            'sku': sku,
            'size': sizeVal,
            'colour': colorVal,
            'movement_type': 'Transfer In',
            'previous_stock': targetStock,
            'quantity_in': quantity,
            'quantity_out': 0,
            'updated_stock': targetStock + quantity,
            'user_id': ?validUserId,
            'user_name': userName,
            'remarks': 'Transferred from $fromBranch${notes != null && notes.isNotEmpty ? ": $notes" : ""}',
          });
        } catch (mvtErr) {
          debugPrint('[ApiService] stock_movements Transfer In warning: $mvtErr');
        }
      }

      totalItems++;
      totalQty += quantity;
    }

    if (_isValidUuid(newTransferId)) {
      try {
        await _db.from('stock_transfers').update({
          'total_items': totalItems,
          'total_quantity': totalQty,
        }).eq('id', newTransferId);
      } catch (_) {}
    }

    DataRepository().invalidateCache('inventory');
    DataRepository().invalidateCache('stock_movements');
    return newTransferId;
  }

  Future<List<Map<String, dynamic>>> getStockMovements({
    String? itemId,
    String? movementType,
    String? branch,
    DateTime? fromDate,
    DateTime? toDate,
    int limit = 100,
    int offset = 0,
  }) async {
    try {
      var query = _db.from('stock_movements').select('*');

      if (itemId != null && itemId.isNotEmpty) {
        query = query.eq('item_id', itemId);
      }
      if (movementType != null && movementType.isNotEmpty && movementType != 'All') {
        query = query.eq('movement_type', movementType);
      }
      if (fromDate != null) {
        query = query.gte('created_at', fromDate.toIso8601String());
      }
      if (toDate != null) {
        query = query.lte('created_at', toDate.toIso8601String());
      }

      final rows = await query
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      final movements =
          rows.whereType<Map>().map((r) => Map<String, dynamic>.from(r)).toList();
      await _hydrateStockMovementReferences(movements);
      return movements;
    } catch (e) {
      throw Exception('Failed to fetch stock movements: $e');
    }
  }

  Future<void> _hydrateStockMovementReferences(
    List<Map<String, dynamic>> movements,
  ) async {
    if (movements.isEmpty) return;

    final purchaseIds = <String>{};
    final returnIds = <String>{};
    final saleIds = <String>{};
    final transferIds = <String>{};
    final itemIds = <String>{};

    for (final m in movements) {
      final itemId = (m['item_id'] ?? '').toString().trim();
      if (itemId.isNotEmpty) itemIds.add(itemId);
      final refId = (m['reference_id'] ?? '').toString().trim();
      if (refId.isEmpty) continue;
      final refType = (m['reference_type'] ?? '').toString().trim().toLowerCase();
      if (refType == 'purchase' || refType == 'purchase_edit') {
        purchaseIds.add(refId);
      } else if (refType == 'purchase_return') {
        returnIds.add(refId);
      } else if (refType == 'sale' || refType == 'sales') {
        saleIds.add(refId);
      } else if (refType == 'stock_transfer') {
        transferIds.add(refId);
      }
    }

    final itemCategoryMap = <String, String>{};
    if (itemIds.isNotEmpty) {
      try {
        final rows = await _db
            .from('items')
            .select('id, categories(name)')
            .inFilter('id', itemIds.toList());
        for (final r in rows) {
          final id = (r['id'] ?? '').toString();
          final catMap = r['categories'];
          final catName = catMap is Map
              ? (catMap['name'] ?? '').toString().trim()
              : (r['category'] ?? r['category_name'] ?? '').toString().trim();
          if (id.isNotEmpty && catName.isNotEmpty) {
            itemCategoryMap[id] = catName;
          }
        }
      } catch (_) {}
    }

    final purchaseNoMap = <String, String>{};
    if (purchaseIds.isNotEmpty) {
      try {
        final rows = await _db
            .from('purchases')
            .select('id, invoice_no')
            .inFilter('id', purchaseIds.toList());
        for (final r in rows) {
          final id = (r['id'] ?? '').toString();
          final inv = (r['invoice_no'] ?? '').toString().trim();
          if (id.isNotEmpty && inv.isNotEmpty) purchaseNoMap[id] = inv;
        }
      } catch (_) {}
    }

    final returnNoMap = <String, String>{};
    if (returnIds.isNotEmpty) {
      try {
        final rows = await _db
            .from('purchase_returns')
            .select('id, purchase_id, return_number, created_at, purchases(invoice_no)')
            .order('created_at', ascending: true);
        final normalized = normalizePurchaseReturnNumbers(
          rows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
        );
        for (final r in normalized) {
          final id = (r['id'] ?? '').toString();
          final rn = (r['return_number'] ?? '').toString().trim();
          if (id.isNotEmpty && rn.isNotEmpty) returnNoMap[id] = rn;
        }
      } catch (_) {}
    }

    final saleNoMap = <String, String>{};
    if (saleIds.isNotEmpty) {
      try {
        final rows = await _db
            .from('sales')
            .select('id, invoice_number')
            .inFilter('id', saleIds.toList());
        for (final r in rows) {
          final id = (r['id'] ?? '').toString();
          final inv = (r['invoice_number'] ?? '').toString().trim();
          if (id.isNotEmpty && inv.isNotEmpty) saleNoMap[id] = inv;
        }
      } catch (_) {}
    }

    final transferNoMap = <String, String>{};
    if (transferIds.isNotEmpty) {
      try {
        final rows = await _db
            .from('stock_transfers')
            .select('id, transfer_number')
            .inFilter('id', transferIds.toList());
        for (final r in rows) {
          final id = (r['id'] ?? '').toString();
          final trNo = (r['transfer_number'] ?? '').toString().trim();
          if (id.isNotEmpty && trNo.isNotEmpty) transferNoMap[id] = trNo;
        }
      } catch (_) {}
    }

    final legacyPrRegex = RegExp(r'PR-\d{10,}');
    for (final m in movements) {
      final refId = (m['reference_id'] ?? '').toString().trim();
      final refType = (m['reference_type'] ?? '').toString().trim().toLowerCase();
      String resolvedNo = '';
      if (refType == 'purchase' || refType == 'purchase_edit') {
        resolvedNo = purchaseNoMap[refId] ?? '';
      } else if (refType == 'purchase_return') {
        resolvedNo = returnNoMap[refId] ?? '';
        if (resolvedNo.isNotEmpty) {
          final remarks = (m['remarks'] ?? '').toString();
          if (legacyPrRegex.hasMatch(remarks)) {
            m['remarks'] = remarks.replaceAll(legacyPrRegex, resolvedNo);
          }
        }
      } else if (refType == 'sale' || refType == 'sales') {
        resolvedNo = saleNoMap[refId] ?? '';
      } else if (refType == 'stock_transfer') {
        resolvedNo = transferNoMap[refId] ?? '';
      }

      if (resolvedNo.isNotEmpty) {
        m['reference_number'] = resolvedNo;
      }

      final itemId = (m['item_id'] ?? '').toString().trim();
      final hydratedCat = itemCategoryMap[itemId];
      if (hydratedCat != null && hydratedCat.isNotEmpty) {
        m['category_name'] = hydratedCat;
      }
    }
  }

  // ─── PURCHASE RETURNS ──────────────────────────────────────────────

  static String formatPurchaseReturnNumber({
    required String invoiceNo,
    required int serial,
  }) {
    final cleanInv = invoiceNo.trim().isNotEmpty ? invoiceNo.trim() : 'INV';
    final cleanSerial = serial < 1 ? 1 : serial;
    return 'PR-$cleanInv-${cleanSerial.toString().padLeft(3, '0')}';
  }

  static List<Map<String, dynamic>> normalizePurchaseReturnNumbers(
    List<Map<String, dynamic>> rows,
  ) {
    final legacyPattern = RegExp(r'^PR-\d{10,}$');
    final copied = rows.map((r) => Map<String, dynamic>.from(r)).toList();
    final chronological = List<Map<String, dynamic>>.from(copied)
      ..sort((a, b) {
        final dA = DateTime.tryParse((a['created_at'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final dB = DateTime.tryParse((b['created_at'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return dA.compareTo(dB);
      });

    int nextSerial = 1;
    for (final row in chronological) {
      final rawNo = (row['return_number'] ?? '').toString().trim();
      final invNo = (row['purchases']?['invoice_no'] ?? '').toString().trim();
      if ((rawNo.isEmpty || legacyPattern.hasMatch(rawNo)) &&
          invNo.isNotEmpty) {
        row['return_number'] =
            formatPurchaseReturnNumber(invoiceNo: invNo, serial: nextSerial);
      } else if (!legacyPattern.hasMatch(rawNo)) {
        final m = RegExp(r'-(\d{1,6})$').firstMatch(rawNo);
        final parsed = int.tryParse(m?.group(1) ?? '');
        if (parsed != null && parsed >= nextSerial) {
          nextSerial = parsed;
        }
      }
      nextSerial++;
    }
    return copied;
  }

  Future<String> createPurchaseReturn({
    required String purchaseId,
    String? supplierId,
    required String returnNumber,
    required List<Map<String, dynamic>> items,
    String? remarks,
    String? branch,
    String? userId,
    String? userName,
  }) async {
    try {
      final branchId = await _getBranchId(branch ?? 'Main Store');
      final totalQty = items.fold<int>(0, (sum, it) => sum + (int.tryParse(it['quantity']?.toString() ?? '1') ?? 1));
      final totalAmount = items.fold<double>(
        0.0,
        (sum, it) => sum + (double.tryParse(it['subtotal']?.toString() ?? '0') ?? 0),
      );

      // Compute clean PR-<InvoiceNo>-<001> serial number
      String resolvedReturnNumber = returnNumber.trim();
      try {
        final purRow = await _db
            .from('purchases')
            .select('invoice_no')
            .eq('id', purchaseId)
            .maybeSingle();
        final invoiceNo = (purRow?['invoice_no'] ?? '').toString().trim();
        final existingReturns = await _db
            .from('purchase_returns')
            .select('return_number');
        int maxSerial = existingReturns.length;
        final legacyPattern = RegExp(r'^PR-\d{10,}$');
        for (final er in existingReturns) {
          final rn = (er['return_number'] ?? '').toString().trim();
          if (legacyPattern.hasMatch(rn)) continue;
          final m = RegExp(r'-(\d{1,6})$').firstMatch(rn);
          final parsed = int.tryParse(m?.group(1) ?? '');
          if (parsed != null && parsed > maxSerial) {
            maxSerial = parsed;
          }
        }
        final nextSerial = maxSerial + 1;
        if (invoiceNo.isNotEmpty) {
          resolvedReturnNumber = formatPurchaseReturnNumber(
            invoiceNo: invoiceNo,
            serial: nextSerial,
          );
        } else if (resolvedReturnNumber.isEmpty ||
            RegExp(r'^PR-\d{10,}$').hasMatch(resolvedReturnNumber)) {
          resolvedReturnNumber = formatPurchaseReturnNumber(
            invoiceNo: purchaseId.substring(0, purchaseId.length > 6 ? 6 : purchaseId.length),
            serial: nextSerial,
          );
        }
      } catch (_) {}

      final itemsForRpc = items.map((it) {
        return {
          'purchase_item_id': it['purchaseItemId'],
          'item_id': it['itemId'],
          'item_name': it['itemName'],
          'size': it['size'] ?? '',
          'colour': it['colour'] ?? '',
          'quantity': int.tryParse(it['quantity']?.toString() ?? '1') ?? 1,
          'unit_price': double.tryParse(it['unitPrice']?.toString() ?? '0') ?? 0,
          'subtotal': double.tryParse(it['subtotal']?.toString() ?? '0') ?? 0,
          'reason': it['reason'] ?? 'Damaged Goods',
          'remarks': it['remarks'] ?? '',
        };
      }).toList();

      final res = await _db.rpc('create_purchase_return', params: {
        'p_branch_id': branchId,
        'p_purchase_id': purchaseId,
        'p_supplier_id': supplierId,
        'p_return_number': resolvedReturnNumber,
        'p_total_quantity': totalQty,
        'p_total_amount': totalAmount,
        'p_remarks': remarks,
        'p_user_id': userId,
        'p_user_name': userName,
        'p_items': itemsForRpc,
      });

      return res.toString();
    } catch (e) {
      throw Exception('Failed to create purchase return: $e');
    }
  }

  Future<bool> approvePurchaseReturn(
    String returnId, {
    String? userId,
    String? userName,
  }) async {
    try {
      final res = await _db.rpc('approve_purchase_return', params: {
        'p_return_id': returnId,
        'p_user_id': userId,
        'p_user_name': userName,
      });
      return res == true;
    } catch (e) {
      throw Exception('Failed to approve purchase return: $e');
    }
  }

  Future<bool> rejectPurchaseReturn(
    String returnId, {
    required String remarks,
    String? userId,
    String? userName,
  }) async {
    final cleanRemarks = remarks.trim();
    if (cleanRemarks.isEmpty) {
      throw Exception('Rejection remarks are required.');
    }
    try {
      final existing = await _db
          .from('purchase_returns')
          .select('status, remarks')
          .eq('id', returnId)
          .maybeSingle();
      if (existing == null) {
        throw Exception('Purchase return not found.');
      }
      final currentStatus =
          (existing['status'] ?? '').toString().trim().toLowerCase();
      if (currentStatus == 'approved') {
        throw Exception('Approved purchase returns cannot be rejected.');
      }
      if (currentStatus == 'rejected') {
        return true;
      }

      final prevRemarks = (existing['remarks'] ?? '').toString().trim();
      final actor = (userName ?? '').trim();
      final rejectEntry = actor.isNotEmpty
          ? 'Rejected ($actor): $cleanRemarks'
          : 'Rejected: $cleanRemarks';
      final combinedRemarks =
          prevRemarks.isNotEmpty ? '$prevRemarks\n$rejectEntry' : rejectEntry;

      await _db.from('purchase_returns').update({
        'status': 'Rejected',
        'remarks': combinedRemarks,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', returnId);
      return true;
    } catch (e) {
      throw Exception('Failed to reject purchase return: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getPurchaseReturns({
    String? branch,
    String? status,
  }) async {
    Future<List<dynamic>> runSelect(String selectClause) async {
      var query = _db.from('purchase_returns').select(selectClause);
      if (status != null && status.isNotEmpty && status != 'All') {
        query = query.eq('status', status);
      }
      return await query.order('created_at', ascending: false);
    }

    try {
      List<dynamic> rows;
      try {
        rows = await runSelect(
          '*, suppliers(name, business_name, phone, gstin), purchases(invoice_no, grand_total, purchase_date), purchase_return_items(*)',
        );
      } catch (_) {
        rows = await runSelect(
          '*, suppliers(name), purchases(invoice_no, grand_total), purchase_return_items(*)',
        );
      }
      return normalizePurchaseReturnNumbers(
        rows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      );
    } catch (e) {
      throw Exception('Failed to fetch purchase returns: $e');
    }
  }

  Future<Map<String, dynamic>> getPurchaseDashboardStats({String? branch}) async {
    try {
      final purchases = await getPurchases(branch: branch);
      final returns = await getPurchaseReturns(branch: branch);
      return computePurchaseDashboardStats(
        purchases,
        returnsCount: returns.length,
      );
    } catch (e) {
      debugPrint('[ApiService] getPurchaseDashboardStats error: $e');
      return {
        'totalPurchases': 0.0,
        'todayPurchases': 0.0,
        'monthlyPurchases': 0.0,
        'pendingBills': 0,
        'totalQuantity': 0,
        'totalReturns': 0,
      };
    }
  }

  /// Aggregates purchase dashboard metrics while excluding Cancelled and Draft
  /// orders because neither credits inventory stock.
  static Map<String, dynamic> computePurchaseDashboardStats(
    List<dynamic> purchases, {
    int returnsCount = 0,
    DateTime? referenceDate,
  }) {
    double totalPurchaseAmount = 0.0;
    double todayPurchaseAmount = 0.0;
    double monthlyPurchaseAmount = 0.0;
    int pendingBills = 0;
    int totalQuantity = 0;

    final now = referenceDate ?? DateTime.now();

    for (final p in purchases) {
      if (p is! Map) continue;
      final amount = (p['grandTotal'] as num?)?.toDouble() ?? 0.0;
      final qty = (p['totalQuantity'] as num?)?.toInt() ?? 0;
      final status = (p['status']?.toString() ?? '').toLowerCase();
      final paymentStatus =
          (p['paymentStatus']?.toString() ?? '').toLowerCase();
      final dateStr = p['date']?.toString() ?? '';

      if (status == 'cancelled' || status == 'draft') continue;

      totalPurchaseAmount += amount;
      totalQuantity += qty;

      final pDate = DateTime.tryParse(dateStr)?.toLocal();
      if (pDate != null) {
        if (pDate.year == now.year &&
            pDate.month == now.month &&
            pDate.day == now.day) {
          todayPurchaseAmount += amount;
        }
        if (pDate.year == now.year && pDate.month == now.month) {
          monthlyPurchaseAmount += amount;
        }
      }

      if (paymentStatus == 'unpaid' || paymentStatus == 'partial') {
        pendingBills++;
      }
    }

    return {
      'totalPurchases': totalPurchaseAmount,
      'todayPurchases': todayPurchaseAmount,
      'monthlyPurchases': monthlyPurchaseAmount,
      'pendingBills': pendingBills,
      'totalQuantity': totalQuantity,
      'totalReturns': returnsCount,
    };
  }

  Future<void> uploadManualStock(
    List<Map<String, dynamic>> items, {
    String? branch,
    String? note,
  }) async {
    try {
      await Future.wait(items.map((item) async {
        final itemId = item['itemId']?.toString() ?? '';
        final qty = int.tryParse(item['quantity'].toString()) ?? 0;
        if (itemId.isEmpty || qty <= 0) return;

        final row = await _db.from('items').select('stock').eq('id', itemId).maybeSingle();
        if (row != null) {
          final newStock = (row['stock'] as num).toInt() + qty;
          final updates = <String, dynamic>{
            'stock': newStock,
            'stock_updated_at': DateTime.now().toIso8601String(),
          };

          final costPrice = item['costPrice'];
          if (costPrice != null) {
            final price = double.tryParse(costPrice.toString());
            if (price != null && price > 0) updates['price'] = price;
          }
          await _db.from('items').update(updates).eq('id', itemId);
        }
      }));
      DataRepository().invalidateInventory();
    } catch (e) {
      throw Exception('Failed to upload manual stock: $e');
    }
  }


  Future<List<dynamic>> getCategories() async {
    try {
      final rows = await _db.from('categories').select().order('created_at', ascending: true);
      // Flat list to hierarchical for UI
      final parentCats = rows.where((r) => r['parent_id'] == null).toList();
      return parentCats.map((p) {
        final level2Rows = rows.where((r) => r['parent_id'] == p['id']).toList();
        final subcategories = level2Rows.map((s) {
          final level3Names = rows
              .where((r) => r['parent_id'] == s['id'])
              .map((t) => t['name']?.toString() ?? '')
              .toList();
          return {
            'id': s['id'],
            'name': s['name'],
            'subcategories': level3Names,
          };
        }).toList();

        return {
          'id': p['id'],
          'name': p['name'],
          'subcategories': subcategories,
        };
      }).toList();
    } catch (e) {
      throw Exception('Connection refused');
    }
  }

  Future<dynamic> createCategory(Map<String, dynamic> cat) async {
    try {
      final row = await _db.from('categories').insert({
        'name': cat['name'] ?? '',
      }).select().single();
      
      // If there are subcategories (array of strings), create them linked to parent
      final subs = cat['subcategories'] as List? ?? [];
      for (var sub in subs) {
        if (sub is String && sub.isNotEmpty) {
          await _db.from('categories').insert({'name': sub, 'parent_id': row['id']});
        }
      }
      return {
        'id': row['id'],
        'name': row['name'],
        'subcategories': subs,
      };
    } catch (e) {
      throw Exception('Error: $e');
    }
  }

  Future<dynamic> updateCategory(String id, Map<String, dynamic> cat) async {
    try {
      // 1. Update the parent name
      final parentRow = await _db.from('categories').update({'name': cat['name']}).eq('id', id).select().single();
      
      // 2. Fetch existing subcategories in the database for this parent
      final existingSubs = await _db.from('categories').select().eq('parent_id', id);
      
      final List<dynamic> updatedSubs = cat['subcategories'] ?? [];
      final List<String> updatedSubNames = [];
      
      // We will sync Level 2 subcategories
      for (var sub in updatedSubs) {
        final subName = sub is Map ? sub['name']?.toString() ?? '' : sub.toString();
        if (subName.isEmpty) continue;
        updatedSubNames.add(subName);
        
        // Check if this Level 2 subcategory already exists
        final subRow = existingSubs.where(
          (r) => r['name']?.toString().toLowerCase() == subName.toLowerCase(),
        ).firstOrNull;
        
        String subId;
        if (subRow == null) {
          // Insert new Level 2 subcategory
          final inserted = await _db.from('categories').insert({
            'name': subName,
            'parent_id': id,
          }).select().single();
          subId = inserted['id'].toString();
        } else {
          subId = subRow['id'].toString();
        }
        
        // Now sync Level 3 sub-subcategories under this Level 2 subcategory
        final existingSubSubs = await _db.from('categories').select().eq('parent_id', subId);
        final List<dynamic> updatedSubSubs = (sub is Map && sub['subcategories'] != null)
            ? sub['subcategories'] as List
            : [];
        final List<String> updatedSubSubNames = [];
        
        for (var subSub in updatedSubSubs) {
          final subSubName = subSub.toString().trim();
          if (subSubName.isEmpty) continue;
          updatedSubSubNames.add(subSubName);
          
          final subSubRow = existingSubSubs.where(
            (r) => r['name']?.toString().toLowerCase() == subSubName.toLowerCase(),
          ).firstOrNull;
          
          if (subSubRow == null) {
            // Insert new Level 3 subcategory
            await _db.from('categories').insert({
              'name': subSubName,
              'parent_id': subId,
            });
          }
        }
        
        // Delete any Level 3 subcategories that are no longer in the list
        for (var row in existingSubSubs) {
          final name = row['name']?.toString() ?? '';
          if (!updatedSubSubNames.any((n) => n.toLowerCase() == name.toLowerCase())) {
            await _db.from('categories').delete().eq('id', row['id']);
          }
        }
      }
      
      // Delete any Level 2 subcategories that are no longer in the list
      for (var row in existingSubs) {
        final name = row['name']?.toString() ?? '';
        if (!updatedSubNames.any((n) => n.toLowerCase() == name.toLowerCase())) {
          await _db.from('categories').delete().eq('id', row['id']);
        }
      }
      
      return {
        'id': parentRow['id'],
        'name': parentRow['name'],
        'subcategories': updatedSubs,
      };
    } catch (e) {
      throw Exception('Error: $e');
    }
  }

  Future<void> deleteCategory(String id) async {
    try {
      await _db.from('categories').delete().eq('id', id); // Cascade will delete subs
    } catch (e) {
      throw Exception('Error: $e');
    }
  }

  // ─── PRIVATE HELPERS ─────────────────────────────────────────────

  /// Public upload image helper for products and variants
  Future<String> uploadImage(XFile file) => _uploadImage(file);

  Future<String> _uploadImage(XFile file) async {
    try {
      String ext = file.name.split('.').last.toLowerCase();
      if (ext.isEmpty || ext.length > 5 || ext == file.name.toLowerCase()) {
        ext = 'png';
      }
      final path = '${DateTime.now().millisecondsSinceEpoch}.$ext';
      final bytes = await file.readAsBytes();

      await _db.storage.from('product-images').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: 'image/$ext', upsert: true),
          );
      return imageUrl(path);
    } catch (e) {
      debugPrint('[ApiService] Storage upload error: $e. Using base64 fallback.');
      try {
        final bytes = await file.readAsBytes();
        final base64Str = base64Encode(bytes);
        return 'data:image/png;base64,$base64Str';
      } catch (dataErr) {
        debugPrint('[ApiService] Base64 fallback error: $dataErr');
        return '';
      }
    }
  }

  Future<String> _uploadBillBytes({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    final safeName = fileName.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final ext = safeName.contains('.') ? safeName.split('.').last.toLowerCase() : 'png';
    final resolvedMime = (mimeType != null && mimeType.isNotEmpty)
        ? mimeType
        : (ext == 'pdf' ? 'application/pdf' : 'image/${ext == 'jpg' ? 'jpeg' : ext}');
    final storagePath = 'bills/${DateTime.now().millisecondsSinceEpoch}_$safeName';

    await _db.storage.from('purchase-bills').uploadBinary(
          storagePath,
          bytes,
          fileOptions: FileOptions(contentType: resolvedMime, upsert: true),
        );
    return _db.storage.from('purchase-bills').getPublicUrl(storagePath);
  }

  Future<String> _uploadBill(XFile file) async {
    final bytes = await file.readAsBytes();
    final name = file.name.trim().isNotEmpty ? file.name : 'bill.jpg';
    return _uploadBillBytes(
      bytes: bytes,
      fileName: name,
      mimeType: file.mimeType,
    );
  }

  String _extractStoragePath(String url) {
    final marker = '/product-images/';
    final idx = url.indexOf(marker);
    if (idx == -1) return '';
    return url.substring(idx + marker.length);
  }

  Future<void> _insertItemsSizeRows(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    try {
      await _db.from('items_size').insert(rows);
    } catch (e) {
      final errStr = e.toString();
      if (errStr.contains('image_url') || errStr.contains('42703')) {
        final fallback = rows.map((m) => Map<String, dynamic>.from(m)..remove('image_url')).toList();
        await _db.from('items_size').insert(fallback);
      } else {
        rethrow;
      }
    }
  }

  Future<void> _updateItemsSizeRow(String id, Map<String, dynamic> payload) async {
    try {
      await _db.from('items_size').update(payload).eq('id', id);
    } catch (e) {
      final errStr = e.toString();
      if (errStr.contains('image_url') || errStr.contains('42703')) {
        final fallback = Map<String, dynamic>.from(payload)..remove('image_url');
        await _db.from('items_size').update(fallback).eq('id', id);
      } else {
        rethrow;
      }
    }
  }

  Future<void> _deleteStaleItemsSizeRow(String staleId) async {
    try {
      await _db.from('items_size').delete().eq('id', staleId);
      return;
    } catch (e) {
      debugPrint('[ApiService] Direct delete items_size($staleId) failed ($e), unlinking references...');
    }
    for (final table in const [
      'sale_items',
      'stock_movements',
      'stock_adjustments',
      'stock_transfer_items',
    ]) {
      try {
        await _db.from(table).update({'item_size_id': null}).eq('item_size_id', staleId);
      } catch (_) {}
    }
    try {
      await _db.from('items_size').delete().eq('id', staleId);
    } catch (e) {
      debugPrint('[ApiService] Retry delete items_size($staleId) failed: $e');
    }
  }

  // Sync relational tables: items_size & legacy variant tables
  Future<void> _syncRelationalVariants(String itemId, List<dynamic> variants, {String? itemName}) async {
    try {
      List<Map<String, dynamic>> existingSizeRows = [];
      try {
        final rows = await _db
            .from('items_size')
            .select('id, size, variant_name')
            .eq('item_id', itemId);
        existingSizeRows = rows
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      } catch (_) {}

      try {
        await _db.from('item_variants').delete().eq('item_id', itemId);
      } catch (_) {}

      final List<({String? szId, String matchKey, Map<String, dynamic> payload})> desiredRows = [];
      for (var v in variants) {
        final Map<String, dynamic> varMap = Map<String, dynamic>.from(v as Map);
        String? variantId;
        try {
          final varInsert = await _db.from('item_variants').insert({
            'item_id': itemId,
            'color': varMap['color'] ?? varMap['variant_name'] ?? varMap['name'] ?? 'Default',
            'image_url': varMap['image_url'] ?? varMap['imageUrl'] ?? '',
          }).select('id').single();
          variantId = varInsert['id']?.toString();
        } catch (_) {}

        final sizes = (varMap['sizes'] as List?) ?? [];
        if (sizes.isEmpty) continue;
        final String varImg = (varMap['image_url'] ?? varMap['imageUrl'] ?? '').toString().trim();
        final varColor = (varMap['color'] ?? varMap['name'] ?? varMap['variant_name'] ?? 'Default').toString().trim();
        final String? normalizedVarName =
            (varColor.isNotEmpty && varColor.toLowerCase() != 'default') ? varColor : null;

        for (final sz in sizes) {
          final Map<String, dynamic> szMap = Map<String, dynamic>.from(sz as Map);
          final normSz = (szMap['size'] ?? '').toString().trim();
          final payload = <String, dynamic>{
            'item_id': itemId,
            'variant_id': (variantId?.isNotEmpty == true) ? variantId : itemId,
            'item_name': itemName ?? 'Item',
            'variant_name': normalizedVarName,
            'size': normSz,
            'stock': int.tryParse(szMap['stock']?.toString() ?? '0') ?? 0,
            'cost_price': double.tryParse((szMap['cost_price'] ?? szMap['costPrice'] ?? '0').toString()) ?? 0.0,
            'retail_price': double.tryParse((szMap['retail_price'] ?? szMap['retailPrice'] ?? '0').toString()) ?? 0.0,
            'barcode': szMap['barcode']?.toString() ?? '',
            if (varImg.isNotEmpty) 'image_url': varImg,
          };
          final matchKey =
              '${(normalizedVarName ?? 'default').toLowerCase()}||${normSz.toLowerCase()}';
          desiredRows.add((
            szId: szMap['id']?.toString(),
            matchKey: matchKey,
            payload: payload,
          ));
        }

        if (variantId != null) {
          final legacyInserts = sizes.map((sz) {
            final Map<String, dynamic> szMap = Map<String, dynamic>.from(sz as Map);
            final rawSz = (szMap['size'] ?? '').toString().trim();
            return {
              'variant_id': variantId,
              'size': rawSz,
              'stock': int.tryParse(szMap['stock']?.toString() ?? '0') ?? 0,
              'cost_price': double.tryParse((szMap['cost_price'] ?? szMap['costPrice'] ?? '0').toString()) ?? 0.0,
              'retail_price': double.tryParse((szMap['retail_price'] ?? szMap['retailPrice'] ?? '0').toString()) ?? 0.0,
              'barcode': szMap['barcode']?.toString() ?? '',
            };
          }).toList();
          try {
            await _db.from('item_variant_sizes').insert(legacyInserts);
          } catch (_) {}
        }
      }

      // Match desired rows against existing items_size rows in-place
      final Map<String, Map<String, dynamic>> existingById = {
        for (final r in existingSizeRows)
          if (r['id'] != null) r['id'].toString(): r,
      };
      final Set<String> claimedIds = {};
      final List<Map<String, dynamic>> toInsert = [];

      // Map desired indices -> matched existing row id
      final List<String?> matchedIds = List<String?>.filled(desiredRows.length, null);

      // Pass 1: exact UUID match
      for (int i = 0; i < desiredRows.length; i++) {
        final candidateId = desiredRows[i].szId;
        if (candidateId != null &&
            existingById.containsKey(candidateId) &&
            !claimedIds.contains(candidateId)) {
          matchedIds[i] = candidateId;
          claimedIds.add(candidateId);
        }
      }

      // Pass 2: normalized (variant_name, size) match
      for (int i = 0; i < desiredRows.length; i++) {
        if (matchedIds[i] != null) continue;
        final desiredKey = desiredRows[i].matchKey;
        for (final r in existingSizeRows) {
          final rId = r['id']?.toString();
          if (rId == null || claimedIds.contains(rId)) continue;
          final rVar = (r['variant_name'] ?? '').toString().trim();
          final rVarNorm = (rVar.isEmpty || rVar.toLowerCase() == 'default')
              ? 'default'
              : rVar.toLowerCase();
          final rSz = (r['size'] ?? '').toString().trim();
          final rSzNorm = rSz.toLowerCase();
          if ('$rVarNorm||$rSzNorm' == desiredKey) {
            matchedIds[i] = rId;
            claimedIds.add(rId);
            break;
          }
        }
      }

      // Pass 3: single-row replacement (e.g. Standard -> M)
      if (desiredRows.length == 1 &&
          matchedIds[0] == null &&
          existingSizeRows.length == 1 &&
          !claimedIds.contains(existingSizeRows.first['id']?.toString())) {
        final singleId = existingSizeRows.first['id']?.toString();
        if (singleId != null) {
          matchedIds[0] = singleId;
          claimedIds.add(singleId);
        }
      }

      for (int i = 0; i < desiredRows.length; i++) {
        final matchedId = matchedIds[i];
        if (matchedId != null) {
          await _updateItemsSizeRow(matchedId, desiredRows[i].payload);
        } else {
          toInsert.add(desiredRows[i].payload);
        }
      }

      await _insertItemsSizeRows(toInsert);

      // Remove any stale rows (such as deleted Standard size)
      for (final r in existingSizeRows) {
        final rId = r['id']?.toString();
        if (rId != null && !claimedIds.contains(rId)) {
          await _deleteStaleItemsSizeRow(rId);
        }
      }
    } catch (e) {
      debugPrint('[ApiService] Relational variant sync warning: $e');
    }
  }

  static List<Map<String, dynamic>> _normalizeAndDedupeSizes(List<dynamic> rawSizes) {
    final Map<String, Map<String, dynamic>> byKey = {};
    for (final raw in rawSizes) {
      if (raw is! Map) continue;
      final sz = Map<String, dynamic>.from(raw);
      final rawSize = (sz['size'] ?? '').toString().trim();
      final stock = int.tryParse(sz['stock']?.toString() ?? '0') ?? 0;
      final cost = double.tryParse((sz['cost_price'] ?? sz['costPrice'] ?? '0').toString()) ?? 0.0;
      final retail = double.tryParse((sz['retail_price'] ?? sz['retailPrice'] ?? '0').toString()) ?? 0.0;
      final barcode = (sz['barcode'] ?? '').toString().trim();
      final key = rawSize.toLowerCase();

      if (!byKey.containsKey(key)) {
        byKey[key] = {
          'id': sz['id'],
          'size': rawSize,
          'stock': stock,
          'cost_price': cost,
          'retail_price': retail,
          'barcode': barcode,
        };
      } else {
        final existing = byKey[key]!;
        existing['stock'] = (existing['stock'] as int) + stock;
        if ((existing['cost_price'] as double) == 0 && cost > 0) {
          existing['cost_price'] = cost;
        }
        if ((existing['retail_price'] as double) == 0 && retail > 0) {
          existing['retail_price'] = retail;
        }
        if ((existing['barcode'] as String).isEmpty && barcode.isNotEmpty) {
          existing['barcode'] = barcode;
        }
      }
    }
    final result = byKey.values.toList();
    result.sort((a, b) {
      return ItemVariant.compareSizes(
        (a['size'] ?? '').toString(),
        (b['size'] ?? '').toString(),
      );
    });
    return result;
  }

  // Normalize DB to UI models
  @visibleForTesting
  static Map<String, dynamic> normalizeItemRowForTest(Map<String, dynamic> r) =>
      _normalizeItemRow(r);

  static Map<String, dynamic> _normalizeItemRow(Map<String, dynamic> r) {
    List<dynamic> variants = [];
    if (r['items_size'] is List && (r['items_size'] as List).isNotEmpty) {
      final relSizes = r['items_size'] as List;
      final Map<String, List<dynamic>> colorMap = {};
      for (var sz in relSizes) {
        final rawKey = (sz['variant_name'] ?? sz['color'] ?? sz['name'] ?? r['color'] ?? 'Default').toString().trim();
        final colorKey = rawKey.isNotEmpty ? rawKey : 'Default';
        colorMap.putIfAbsent(colorKey, () => []).add(sz);
      }

      final Map<String, String> variantImages = {};
      if (r['item_variants'] is List && (r['item_variants'] as List).isNotEmpty) {
        for (var iv in r['item_variants']) {
          if (iv is Map) {
            final colorKey = (iv['color'] ?? iv['name'] ?? iv['variant_name'] ?? '').toString().trim();
            final idKey = iv['id']?.toString() ?? '';
            final img = (iv['image_url'] ?? iv['imageUrl'] ?? '').toString().trim();
            if (img.isNotEmpty) {
              if (colorKey.isNotEmpty) variantImages[colorKey] = img;
              if (idKey.isNotEmpty) variantImages[idKey] = img;
            }
          }
        }
      }

      variants = colorMap.entries.map((e) {
        final sortedList = List<dynamic>.from(e.value);
        sortedList.sort((a, b) {
          final sA = (a['size'] ?? '').toString();
          final sB = (b['size'] ?? '').toString();
          return ItemVariant.compareSizes(sA, sB);
        });
        final varId = sortedList.first['variant_id']?.toString() ?? sortedList.first['id']?.toString();
        // Check items_size rows for image_url if present
        String dbImg = '';
        for (var sz in sortedList) {
          if (sz is Map && sz['image_url'] != null && sz['image_url'].toString().trim().isNotEmpty) {
            dbImg = sz['image_url'].toString().trim();
            break;
          }
        }
        final cachedImg = DataRepository().getVariantImage(
              r['id']?.toString(),
              r['name']?.toString() ?? r['item_name']?.toString(),
              e.key,
            ) ??
            '';
        final matchedImg = variantImages[e.key] ?? (varId != null ? variantImages[varId] : null);
        final finalImg = dbImg.isNotEmpty
            ? dbImg
            : (matchedImg != null && matchedImg.isNotEmpty
                ? matchedImg
                : (cachedImg.isNotEmpty ? cachedImg : (r['image_url'] ?? '')));

        return {
          'id': varId ?? sortedList.first['id'],
          'color': e.key,
          'image_url': finalImg,
          'sizes': _normalizeAndDedupeSizes(sortedList),
        };
      }).toList();
    } else if (r['variants'] is List && (r['variants'] as List).isNotEmpty) {
      variants = (r['variants'] as List).map((v) {
        if (v is Map) {
          final vMap = Map<String, dynamic>.from(v);
          if (vMap['sizes'] is List) {
            vMap['sizes'] = _normalizeAndDedupeSizes(vMap['sizes'] as List);
          }
          return vMap;
        }
        return v;
      }).toList();
    } else if (r['item_variants'] is List && (r['item_variants'] as List).isNotEmpty) {
      final relVars = r['item_variants'] as List;
      variants = relVars.map((v) {
        final relSizes = v['item_variant_sizes'] is List ? List<dynamic>.from(v['item_variant_sizes']) : [];
        return {
          'id': v['id'],
          'color': v['color'] ?? 'Default',
          'image_url': v['image_url'] ?? '',
          'sizes': _normalizeAndDedupeSizes(relSizes),
        };
      }).toList();
    }

    final bool hasMatrixVariants = variants.length > 1 ||
        (variants.length == 1 &&
            variants.first is Map &&
            ((variants.first['sizes'] as List?)?.length ?? 0) > 1);
    final bool hasVars = r['has_variants'] == true || hasMatrixVariants;

    int totalStock = int.tryParse(r['stock']?.toString() ?? '') ?? 0;
    double priceVal = double.tryParse(r['price']?.toString() ?? '') ?? 0.0;
    double retailPriceVal = double.tryParse(r['retail_price']?.toString() ?? '') ?? 0.0;
    String sizeVal = r['size']?.toString() ?? '';
    String barcodeVal = r['barcode']?.toString() ?? '';

    if (variants.isNotEmpty) {
      int aggregatedStock = 0;
      double firstCost = 0.0;
      double firstRetail = 0.0;
      String firstSz = '';
      String firstBc = '';

      for (var v in variants) {
        if (v is Map && v['sizes'] is List) {
          for (var sz in (v['sizes'] as List)) {
            if (sz is Map) {
              final sCount = int.tryParse(sz['stock']?.toString() ?? '0') ?? 0;
              aggregatedStock += sCount;

              final cost = double.tryParse((sz['cost_price'] ?? sz['costPrice'] ?? '0').toString()) ?? 0.0;
              final retail = double.tryParse((sz['retail_price'] ?? sz['retailPrice'] ?? '0').toString()) ?? 0.0;
              final sizeName = sz['size']?.toString() ?? '';
              final bc = sz['barcode']?.toString() ?? '';

              if (firstCost == 0 && cost > 0) firstCost = cost;
              if (firstRetail == 0 && retail > 0) firstRetail = retail;
              if (firstSz.isEmpty && sizeName.isNotEmpty) firstSz = sizeName;
              if (firstBc.isEmpty && bc.isNotEmpty) firstBc = bc;
            }
          }
        }
      }

      totalStock = aggregatedStock;
      if (priceVal == 0) priceVal = firstCost;
      if (retailPriceVal == 0) retailPriceVal = firstRetail;
      if (sizeVal.isEmpty) sizeVal = firstSz;
      if (barcodeVal.isEmpty) barcodeVal = firstBc;
    }

    return {
      'id': r['id'],
      'name': r['item_name'] ?? r['name'] ?? '',
      'category': r['categories']?['name'] ?? r['category_name'] ?? r['category'] ?? '',
      'primeCategory': r['categories']?['name'] ?? r['category_name'] ?? r['category'] ?? '',
      'supplier': r['suppliers']?['name'] ?? r['supplier_name'] ?? r['supplier'] ?? '',
      'supplierId': r['supplier_id']?.toString() ?? '',
      'purchaseDate': r['purchase_date'] ?? r['created_at'],
      'stockUpdatedAt': r['stock_updated_at'] ?? r['updated_at'] ?? r['created_at'],
      'price': priceVal,
      'retailPrice': retailPriceVal,
      'stock': totalStock,
      'image': imageUrl(r['image_url']),
      'image_url': r['image_url'] ?? '',
      'color': r['color'] ?? '',
      'size': sizeVal
          .replaceAll(RegExp(r'\s*Inches|\s*inches', caseSensitive: false), '')
          .trim(),
      'barcode': barcodeVal,
      'createdAt': r['created_at'],
      'branch': r['branches']?['name'] ?? '',
      'hasVariants': hasVars,
      'variantsCount': r['variants_count'] ?? (variants.isEmpty ? 1 : variants.length),
      'variants': variants,
      if (r['low_stock_threshold'] != null || r['min_stock_threshold'] != null)
        'lowStockThreshold': r['low_stock_threshold'] ?? r['min_stock_threshold'],
    };
  }

  static Map<String, dynamic> _normalizeSaleRow(Map<String, dynamic> r) {
    final List<dynamic> saleItemsList = r['sale_items'] ?? [];
    final List<dynamic> normalizedItems = saleItemsList.map((item) {
      final itemDetails = item['items'] ?? {};
      final categoryDetails = itemDetails['categories'] ?? {};
      final qty = item['quantity'] ?? 0;
      final unitPrice = double.tryParse(item['unit_price']?.toString() ?? '0') ?? 0.0;
      final subtotal = double.tryParse(item['subtotal']?.toString() ?? '0') ??
          (unitPrice * (qty is int ? qty : int.tryParse(qty.toString()) ?? 1));
      final costPrice = double.tryParse(
              (item['unit_cost'] ?? item['cost_price'] ?? item['costPrice'] ?? itemDetails['cost_price'] ?? itemDetails['costPrice'] ?? itemDetails['price'] ?? '0')
                  .toString()) ??
          0.0;

      final String resolvedName = (itemDetails['name'] ??
              itemDetails['item_name'] ??
              item['item_name'] ??
              item['name'] ??
              item['description'] ??
              'Sale Item')
          .toString()
          .trim();
      final String finalName = (resolvedName.isEmpty || resolvedName.toLowerCase() == 'unknown')
          ? 'Sale Item'
          : resolvedName;

      return {
        'id': item['id'],
        'itemId': itemDetails['id']?.toString() ?? item['item_id']?.toString() ?? item['id']?.toString(),
        if (item['item_size_id'] != null) 'itemSizeId': item['item_size_id'].toString(),
        'quantity': qty,
        'pricePerPiece': unitPrice,
        'costPrice': costPrice,
        'unitCost': costPrice,
        'price': unitPrice,
        'totalPrice': subtotal,
        'amount': subtotal,
        'name': finalName,
        'color': itemDetails['color'] ?? item['color'] ?? '',
        'size': itemDetails['size']?.toString() ?? item['size']?.toString() ?? '',
        'category': categoryDetails['name'] ?? '',
      };
    }).toList();

    String rawInv = (r['invoice_number'] ?? r['invoiceNumber'] ?? '').toString();
    if (rawInv.isEmpty || (rawInv.length >= 36 && rawInv.contains('-'))) {
      final idStr = (r['id'] ?? '').toString();
      final shortHash = idStr.contains('-') ? idStr.split('-').first : idStr;
      rawInv = shortHash.isNotEmpty ? 'INV-${shortHash.toUpperCase()}' : 'INV-00000000';
    }

    final String uId = r['user_id']?.toString() ?? r['userId']?.toString() ?? '';
    final String uName = r['user_name']?.toString() ?? r['userName']?.toString() ?? r['profiles']?['full_name'] ?? r['profiles']?['email'] ?? '';

    final double dbTotalAmt = double.tryParse(r['total_amount']?.toString() ?? '0') ?? 0.0;
    final double dbFinalAmt = double.tryParse(r['final_amount']?.toString() ?? '0') ?? dbTotalAmt;
    final double dbDisc = double.tryParse(r['discount']?.toString() ?? '0') ?? 0.0;

    final double itemsSubtotal = normalizedItems.fold<double>(
      0.0,
      (sum, it) => sum + (double.tryParse(it['totalPrice']?.toString() ?? '0') ?? 0.0),
    );

    final double effectiveSubTotal = dbTotalAmt > 0 && dbTotalAmt != dbFinalAmt
        ? dbTotalAmt
        : (itemsSubtotal > 0 ? itemsSubtotal : dbFinalAmt);

    return {
      'id': r['id'],
      'invoiceNumber': rawInv,
      'invoice_number': rawInv,
      'userId': uId,
      'user_id': uId,
      'userName': uName,
      'user_name': uName,
      'date': r['sale_date'] ?? r['created_at'],
      'createdAt': r['created_at'],
      'customerName': r['customer_name'] ?? '',
      'customerPhone': r['customer_phone'] ?? '',
      'customerAddress': r['customer_address'] ?? '',
      'customer_address': r['customer_address'] ?? '',
      'items': normalizedItems,
      'subTotal': effectiveSubTotal,
      'discount': dbDisc,
      'grandTotal': dbFinalAmt,
      'totalAmount': dbFinalAmt,
      'taxDetails': r['tax_details'] ?? r['taxDetails'],
      'paymentMethod': r['payment_method'] ?? 'Cash',
      'paymentStatus': r['payment_status'] ?? r['paymentStatus'] ?? 'PAID',
      'branch': r['branches']?['name'] ?? '',
    };
  }

  static Map<String, dynamic> _normalizeSupplierRow(Map<String, dynamic> r) {
    return {
      'id': r['id'],
      'name': r['name'] ?? '',
      'businessName': r['business_name'] ?? '',
      'contactPerson': r['contact_person'] ?? '',
      'phone': r['phone'] ?? '',
      'email': r['email'] ?? '',
      'gstin': r['gstin'] ?? '',
      'address': r['address'] ?? '',
      'state': r['state'] ?? '',
      'stateCode': r['state_code'] ?? r['stateCode'] ?? '',
      'openingBalance': (r['opening_balance'] is num) ? (r['opening_balance'] as num).toDouble() : 0.0,
      'paymentTerms': r['payment_terms'] ?? '',
      'notes': r['notes'] ?? '',
      'createdAt': r['created_at'],
    };
  }

  static Map<String, dynamic> _normalizePurchaseRow(Map<String, dynamic> r) {
    final supplierMap = r['suppliers'] is Map
        ? Map<String, dynamic>.from(r['suppliers'] as Map)
        : null;
    final subTotalVal = double.tryParse((r['total_amount'] ?? '0').toString()) ?? 0.0;
    final discountVal = double.tryParse((r['discount'] ?? '0').toString()) ?? 0.0;
    final addChargesVal = double.tryParse((r['additional_charges'] ?? '0').toString()) ?? 0.0;
    final grandTotalVal = r['grand_total'] != null
        ? (double.tryParse(r['grand_total'].toString()) ?? subTotalVal)
        : subTotalVal;
    final paymentStatusStr = (r['payment_status'] ?? 'Unpaid').toString();

    final List<Map<String, dynamic>> normalizedPayments = [];
    final rawPayments = r['purchase_payments'];
    if (rawPayments is List && rawPayments.isNotEmpty) {
      for (final p in rawPayments) {
        if (p is Map) {
          normalizedPayments.add({
            'id': p['id']?.toString() ?? '',
            'amount': (p['amount'] is num)
                ? (p['amount'] as num).toDouble()
                : (double.tryParse((p['amount'] ?? '0').toString()) ?? 0.0),
            'paymentDate': (p['payment_date'] ?? p['created_at'] ?? '').toString(),
            'createdAt': (p['created_at'] ?? '').toString(),
            'paymentMode': (p['payment_mode'] ?? 'Cash').toString(),
            'referenceNo': (p['reference_no'] ?? '').toString(),
            'remarks': (p['remarks'] ?? '').toString(),
            'attachmentUrl': (p['attachment_url'] ?? '').toString(),
            'attachmentName': (p['attachment_name'] ?? '').toString(),
            'attachmentMime': (p['attachment_mime'] ?? '').toString(),
          });
        }
      }
    } else {
      final detailsRaw = (r['payment_details'] ?? '').toString().trim();
      if (detailsRaw.startsWith('{')) {
        try {
          final decoded = jsonDecode(detailsRaw);
          if (decoded is Map && decoded['payments'] is List) {
            for (final p in (decoded['payments'] as List)) {
              if (p is Map) {
                normalizedPayments.add({
                  'id': p['id']?.toString() ?? '',
                  'amount': (p['amount'] is num)
                      ? (p['amount'] as num).toDouble()
                      : (double.tryParse((p['amount'] ?? '0').toString()) ?? 0.0),
                  'paymentDate': (p['paymentDate'] ?? p['payment_date'] ?? '').toString(),
                  'createdAt': (p['createdAt'] ?? p['created_at'] ?? '').toString(),
                  'paymentMode': (p['paymentMode'] ?? p['payment_mode'] ?? 'Cash').toString(),
                  'referenceNo': (p['referenceNo'] ?? p['reference_no'] ?? '').toString(),
                  'remarks': (p['remarks'] ?? '').toString(),
                  'attachmentUrl': (p['attachmentUrl'] ?? p['attachment_url'] ?? '').toString(),
                  'attachmentName': (p['attachmentName'] ?? p['attachment_name'] ?? '').toString(),
                  'attachmentMime': (p['attachmentMime'] ?? p['attachment_mime'] ?? '').toString(),
                });
              }
            }
          }
        } catch (_) {}
      }
    }

    normalizedPayments.sort((a, b) {
      final pA = DateTime.tryParse(
        (a['paymentDate'] ?? '').toString(),
      )?.toLocal();
      final pB = DateTime.tryParse(
        (b['paymentDate'] ?? '').toString(),
      )?.toLocal();

      if (pA != null && pB != null) {
        final dayA = DateTime(pA.year, pA.month, pA.day);
        final dayB = DateTime(pB.year, pB.month, pB.day);
        final dayCmp = dayA.compareTo(dayB);
        if (dayCmp != 0) return dayCmp;
      }

      final cA = DateTime.tryParse((a['createdAt'] ?? '').toString())?.toLocal();
      final cB = DateTime.tryParse((b['createdAt'] ?? '').toString())?.toLocal();
      final tA = cA ?? pA;
      final tB = cB ?? pB;
      if (tA == null && tB == null) return 0;
      if (tA == null) return 1;
      if (tB == null) return -1;
      final timeCmp = tA.compareTo(tB);
      if (timeCmp != 0) return timeCmp;
      if (pA != null && pB != null) return pA.compareTo(pB);
      return 0;
    });

    double paidAmountVal =
        double.tryParse((r['paid_amount'] ?? '').toString()) ?? 0.0;
    if (paidAmountVal <= 0 && normalizedPayments.isNotEmpty) {
      paidAmountVal = normalizedPayments.fold<double>(
        0.0,
        (sum, p) => sum + ((p['amount'] as num?)?.toDouble() ?? 0.0),
      );
    } else if (paidAmountVal <= 0 && paymentStatusStr.toLowerCase() == 'paid') {
      paidAmountVal = grandTotalVal;
    }
    final remainingAmountVal = paymentStatusStr.toLowerCase() == 'paid'
        ? 0.0
        : (grandTotalVal - paidAmountVal).clamp(0.0, grandTotalVal);

    String rawBillUrl =
        (r['bill_media_url'] ?? r['bill_url'] ?? r['billMediaUrl'] ?? '')
            .toString()
            .trim();
    String billFileName = '';
    final rawExtractions = r['purchase_bill_extractions'];
    final List<dynamic> extList = rawExtractions is List
        ? rawExtractions
        : (rawExtractions is Map ? [rawExtractions] : const []);
    for (final ext in extList) {
      if (ext is Map) {
        final orig = (ext['original_file_name'] ?? '').toString().trim();
        if (orig.isNotEmpty && billFileName.isEmpty) {
          billFileName = orig;
        }
        final sp = (ext['storage_path'] ?? '').toString().trim();
        if (rawBillUrl.isEmpty && sp.isNotEmpty && !sp.startsWith('inline/')) {
          rawBillUrl = sp;
          break;
        }
      }
    }
    if (billFileName.isEmpty) {
      billFileName = extractOcrFileNameFromNotes((r['notes'] ?? '').toString());
    }

    return {
      'id': r['id'],
      'branchId': r['branch_id'],
      'purchaseNumber': r['invoice_no'] ?? r['id'],
      'supplierId': r['supplier_id'],
      'supplierName': supplierMap?['name'] ??
          (r['supplier_id'] == null ? 'No Supplier' : 'Unknown Supplier'),
      'supplierBusinessName': supplierMap?['business_name'] ?? '',
      'suppliers': ?supplierMap,
      'date': r['purchase_date'] ?? r['created_at'],
      'items': r['purchase_items'] ?? [],
      'subTotal': subTotalVal,
      'discount': discountVal,
      'additionalCharges': addChargesVal,
      'grandTotal': grandTotalVal,
      'paidAmount': paidAmountVal,
      'remainingAmount': remainingAmountVal,
      'payments': normalizedPayments,
      'totalQuantity': int.tryParse((r['total_quantity'] ?? '0').toString()) ?? 0,
      'paymentMethod': r['payment_mode'] ?? 'Cash',
      'paymentStatus': paymentStatusStr,
      'paymentDetails': r['payment_details'] ?? '',
      'status': r['status'] ?? 'Confirmed',
      'purchaseType': r['purchase_type'] ?? 'manual',
      'notes': r['notes'] ?? '',
      'branch': r['branches']?['name'] ?? '',
      'billUrl': _resolvePurchaseBillUrl(rawBillUrl),
      if (billFileName.isNotEmpty) 'billFileName': billFileName,
      'createdAt': r['created_at'],
    };
  }

  static String _resolvePurchaseBillUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('blob:')) {
      return trimmed;
    }
    try {
      return Supabase.instance.client.storage
          .from('purchase-bills')
          .getPublicUrl(trimmed);
    } catch (_) {
      return trimmed;
    }
  }

  // ─── STORE SETTINGS & PAYMENT SETTINGS ─────────────────────────────
  static const Set<String> _paymentSettingKeys = {
    'business_email',
    'merchant_upi_id',
    'upi_display_name',
    'default_payment_method',
    'gateway_status',
    'account_holder_name',
    'bank_name',
    'account_number',
    'ifsc_code',
    'account_type',
    'settlement_status',
  };

  Future<Map<String, dynamic>?> getStoreSettings() async {
    try {
      final rows = await _db.from('store_settings').select('*').limit(1);
      Map<String, dynamic>? merged;
      String? branchId;
      if (rows.isNotEmpty) {
        merged = Map<String, dynamic>.from(rows.first);
        _cachedStoreSettingsId = merged['id']?.toString();
        branchId = merged['branch_id']?.toString();
      }

      try {
        final payQuery = (branchId != null && branchId.isNotEmpty)
            ? _db.from('store_payment_settings').select('*').eq('branch_id', branchId).limit(1)
            : _db.from('store_payment_settings').select('*').limit(1);
        final payRows = await payQuery;
        if (payRows.isNotEmpty) {
          final payData = Map<String, dynamic>.from(payRows.first);
          merged ??= <String, dynamic>{};
          for (final key in _paymentSettingKeys) {
            if (payData.containsKey(key)) {
              merged[key] = payData[key];
            }
          }
        }
      } catch (payErr) {
        debugPrint('[ApiService] store_payment_settings read warning: $payErr');
      }

      return merged;
    } catch (e) {
      debugPrint('[ApiService] getStoreSettings warning: $e');
    }
    return null;
  }

  Future<void> saveStoreSettings(Map<String, dynamic> settingsData) async {
    final storePayload = <String, dynamic>{};
    final paymentPayload = <String, dynamic>{};
    settingsData.forEach((key, value) {
      if (_paymentSettingKeys.contains(key)) {
        paymentPayload[key] = value;
      } else {
        storePayload[key] = value;
      }
    });

    Future<void> persistStore(Map<String, dynamic> payload) async {
      if (_cachedStoreSettingsId != null && _cachedStoreSettingsId!.isNotEmpty) {
        await _db.from('store_settings').update(payload).eq('id', _cachedStoreSettingsId!);
        return;
      }
      final existing = await _db.from('store_settings').select('id').limit(1);
      if (existing.isNotEmpty && existing.first['id'] != null) {
        _cachedStoreSettingsId = existing.first['id'].toString();
        await _db.from('store_settings').update(payload).eq('id', _cachedStoreSettingsId!);
      } else {
        final inserted = await _db.from('store_settings').insert(payload).select('id').maybeSingle();
        if (inserted != null && inserted['id'] != null) {
          _cachedStoreSettingsId = inserted['id'].toString();
        }
      }
    }

    if (storePayload.isNotEmpty) {
      try {
        await persistStore(storePayload);
      } catch (e) {
        final msg = e.toString();
        var removedAny = false;
        if (msg.contains('owner_name')) {
          storePayload.remove('owner_name');
          removedAny = true;
        }
        if (msg.contains('is_setup_completed')) {
          storePayload.remove('is_setup_completed');
          removedAny = true;
        }
        if (!removedAny && msg.contains('PGRST204')) {
          storePayload.remove('owner_name');
          storePayload.remove('is_setup_completed');
          removedAny = true;
        }
        if (removedAny) {
          try {
            await persistStore(storePayload);
          } catch (retryErr) {
            debugPrint('[ApiService] saveStoreSettings retry warning: $retryErr');
          }
        } else {
          debugPrint('[ApiService] saveStoreSettings warning: $e');
        }
      }
    }

    if (paymentPayload.isNotEmpty) {
      try {
        String? branchId = settingsData['branch_id']?.toString();
        if (branchId == null || branchId.isEmpty) {
          final storeRows = await _db.from('store_settings').select('branch_id').limit(1);
          if (storeRows.isNotEmpty && storeRows.first['branch_id'] != null) {
            branchId = storeRows.first['branch_id'].toString();
          }
        }

        final existingQuery = (branchId != null && branchId.isNotEmpty)
            ? _db.from('store_payment_settings').select('id').eq('branch_id', branchId).limit(1)
            : _db.from('store_payment_settings').select('id').limit(1);
        final existingPay = await existingQuery;

        if (existingPay.isNotEmpty && existingPay.first['id'] != null) {
          await _db
              .from('store_payment_settings')
              .update(paymentPayload)
              .eq('id', existingPay.first['id'].toString());
        } else {
          await _db.from('store_payment_settings').insert({
            if (branchId != null && branchId.isNotEmpty) 'branch_id': branchId,
            ...paymentPayload,
          });
        }
      } catch (payErr) {
        debugPrint('[ApiService] store_payment_settings save warning: $payErr');
      }
    }
  }

  // ─── PAYMENT TRANSACTIONS ──────────────────────────────────────────
  Future<void> recordPaymentTransaction(Map<String, dynamic> txnData) async {
    try {
      final payload = Map<String, dynamic>.from(txnData);
      // Remove local client UUID if table auto-generates it
      if (payload['id'] != null && payload['id'].toString().startsWith('PAY-')) {
        payload.remove('id');
      }
      await _db.from('payment_transactions').insert(payload);
    } catch (e) {
      debugPrint('[ApiService] recordPaymentTransaction info (safe fallback): $e');
    }
  }

  Future<void> updatePaymentTransactionStatus({
    required String transactionRefId,
    required String status,
    String? gatewayTxnId,
    DateTime? verifiedAt,
  }) async {
    try {
      final payload = <String, dynamic>{
        'payment_status': status,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (gatewayTxnId != null) {
        payload['gateway_txn_id'] = gatewayTxnId;
      }
      if (verifiedAt != null) {
        payload['verified_at'] = verifiedAt.toIso8601String();
      }
      await _db.from('payment_transactions')
          .update(payload)
          .eq('transaction_ref_id', transactionRefId);
    } catch (e) {
      debugPrint('[ApiService] updatePaymentTransactionStatus info: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getPaymentTransactions(String invoiceNumber) async {
    try {
      final rows = await _db.from('payment_transactions')
          .select('*')
          .eq('invoice_number', invoiceNumber)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('[ApiService] getPaymentTransactions warning: $e');
      return [];
    }
  }

  // ─── SALES ANALYTICS RPCs ──────────────────────────────────────────

  Map<String, dynamic> _analyticsBaseParams(AnalyticsFilter filter) {
    final validBranchId = (filter.branchId != null && _isValidUuid(filter.branchId!))
        ? filter.branchId
        : null;
    final validCatId = (filter.categoryId != null && _isValidUuid(filter.categoryId!))
        ? filter.categoryId
        : null;
    final validStaffId = (filter.staffId != null && _isValidUuid(filter.staffId!))
        ? filter.staffId
        : null;
    return {
      'p_start_date': formatSqlDate(filter.startDate),
      'p_end_date': formatSqlDate(filter.endDate),
      'p_branch_id': validBranchId,
      'p_category_id': validCatId,
      'p_payment_method':
          (filter.paymentMethod != null && filter.paymentMethod!.trim().isNotEmpty)
              ? filter.paymentMethod!.trim()
              : null,
      'p_staff_id': validStaffId,
    };
  }

  Future<AnalyticsDashboardData> getAnalyticsDashboard(AnalyticsFilter filter) async {
    final params = {
      ..._analyticsBaseParams(filter),
      'p_granularity': filter.granularity.name,
    };
    final res = await _db.rpc('get_analytics_dashboard', params: params);
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    return AnalyticsDashboardData.fromJson(map);
  }

  Future<AnalyticsRankingsData> getAnalyticsRankings(
    AnalyticsFilter filter, {
    AnalyticsRankingLevel level = AnalyticsRankingLevel.item,
    AnalyticsRankingSort sortBy = AnalyticsRankingSort.units,
    int limit = 50,
  }) async {
    final params = {
      ..._analyticsBaseParams(filter),
      'p_level': level.name,
      'p_sort_by': sortBy.name,
      'p_limit': limit,
    };
    final res = await _db.rpc('get_analytics_rankings', params: params);
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    return AnalyticsRankingsData.fromJson(map);
  }

  Future<ItemDrilldownData> getItemAnalyticsDrilldown(
    String itemId,
    AnalyticsFilter filter,
  ) async {
    final base = _analyticsBaseParams(filter);
    final params = {
      'p_item_id': itemId,
      'p_start_date': base['p_start_date'],
      'p_end_date': base['p_end_date'],
      'p_branch_id': base['p_branch_id'],
      'p_payment_method': base['p_payment_method'],
      'p_staff_id': base['p_staff_id'],
    };
    final res = await _db.rpc('get_item_analytics_drilldown', params: params);
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    return ItemDrilldownData.fromJson(map);
  }

  Future<AnalyticsExtraViewsData> getAnalyticsExtraViews(AnalyticsFilter filter) async {
    final res = await _db.rpc(
      'get_analytics_extra_views',
      params: _analyticsBaseParams(filter),
    );
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
    return AnalyticsExtraViewsData.fromJson(map);
  }

  Future<List<Map<String, dynamic>>> getStaffDirectoryForFilter() async {
    try {
      List<dynamic> rows;
      try {
        rows = await _db
            .from('users')
            .select('id, name, full_name, email, role, is_active')
            .eq('is_active', true)
            .or('is_deleted.is.null,is_deleted.eq.false')
            .order('full_name', ascending: true);
      } catch (_) {
        rows = await _db
            .from('users')
            .select('id, name, full_name, email, role, is_active')
            .eq('is_active', true)
            .order('full_name', ascending: true);
      }
      return List<Map<String, dynamic>>.from(rows).map((r) {
        final display = (r['full_name'] ?? r['name'] ?? r['email'] ?? 'Staff').toString().trim();
        return {
          'id': r['id']?.toString() ?? '',
          'name': display.isNotEmpty ? display : 'Staff',
          'role': r['role']?.toString() ?? 'staff',
        };
      }).toList();
    } catch (e) {
      debugPrint('[ApiService] getStaffDirectoryForFilter warning: $e');
      return [];
    }
  }
}


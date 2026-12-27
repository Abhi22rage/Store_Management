import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/analytics_models.dart';
import 'api_service.dart';

class DataRepository extends ChangeNotifier {
  static final DataRepository _instance = DataRepository._internal();
  factory DataRepository() => _instance;
  DataRepository._internal();

  final ApiService _apiService = ApiService();
  RealtimeChannel? _realtimeChannel;

  // In-Memory Caches
  final Map<String, List<dynamic>> _inventoryCache = {};
  final Map<String, List<dynamic>> _salesCache = {};
  final Map<String, List<dynamic>> _purchasesCache = {};
  List<dynamic>? _categoriesCache;
  List<dynamic>? _suppliersCache;
  List<Map<String, dynamic>>? _stockMovementsCache;
  List<Map<String, dynamic>>? _purchaseReturnsCache;
  final Map<String, AnalyticsDashboardData> _analyticsDashboardCache = {};
  final Map<String, AnalyticsRankingsData> _analyticsRankingsCache = {};
  final Map<String, ItemDrilldownData> _analyticsDrilldownCache = {};
  final Map<String, AnalyticsExtraViewsData> _analyticsExtraViewsCache = {};
  List<Map<String, dynamic>>? _staffDirectoryCache;
  final ValueNotifier<int> analyticsVersion = ValueNotifier<int>(0);

  // Cache Timestamps & Invalidation Epochs
  final Map<String, DateTime> _inventoryTimestamps = {};
  int _globalInventoryInvalidateEpoch = 0;
  final Map<String, int> _branchInventoryInvalidateEpoch = {};
  final Map<String, int> _inventoryRefreshEpoch = {};
  final Map<String, DateTime> _salesTimestamps = {};
  final Map<String, DateTime> _purchasesTimestamps = {};
  DateTime? _categoriesTimestamp;
  DateTime? _suppliersTimestamp;
  DateTime? _stockMovementsTimestamp;
  DateTime? _purchaseReturnsTimestamp;
  final Map<String, DateTime> _analyticsDashboardTimestamps = {};
  final Map<String, DateTime> _analyticsRankingsTimestamps = {};
  final Map<String, DateTime> _analyticsDrilldownTimestamps = {};
  final Map<String, DateTime> _analyticsExtraViewsTimestamps = {};
  DateTime? _staffDirectoryTimestamp;

  static const Duration _cacheDuration = Duration(minutes: 3);

  final Map<String, String> _savedItemBarcodes = {};
  final Map<String, String> _savedVariantImages = {};

  /// Initializes disk persistence, warms up ApiService UUID mappings, and connects Realtime listeners
  Future<void> init() async {
    await _apiService.warmupCaches();
    await _loadDiskCaches();
    _setupRealtimeListeners();
  }

  void _setupRealtimeListeners() {
    try {
      final client = Supabase.instance.client;
      _realtimeChannel = client.channel('public_realtime_sync');
      _realtimeChannel!
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'items',
            callback: (payload) {
              getInventory(forceRefresh: true);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'items_size',
            callback: (payload) {
              invalidateInventory();
              getInventory(forceRefresh: true);
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'sales',
            callback: (payload) {
              _clearAnalyticsCachesOnly();
              getSales(forceRefresh: true);
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Realtime setup error: $e');
    }
  }

  Future<void> _loadDiskCaches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final catJson = prefs.getString('cached_categories');
      if (catJson != null && catJson.isNotEmpty) {
        _categoriesCache = jsonDecode(catJson) as List<dynamic>;
      }
      final suppJson = prefs.getString('cached_suppliers');
      if (suppJson != null && suppJson.isNotEmpty) {
        _suppliersCache = jsonDecode(suppJson) as List<dynamic>;
      }
      final bcJson = prefs.getString('saved_item_barcodes');
      if (bcJson != null && bcJson.isNotEmpty) {
        final Map<String, dynamic> decoded = jsonDecode(bcJson);
        decoded.forEach((k, v) {
          if (v != null) _savedItemBarcodes[k] = v.toString();
        });
      }
      final viJson = prefs.getString('saved_variant_images');
      if (viJson != null && viJson.isNotEmpty) {
        final Map<String, dynamic> decoded = jsonDecode(viJson);
        decoded.forEach((k, v) {
          if (v != null) _savedVariantImages[k] = v.toString();
        });
      }
    } catch (e) {
      debugPrint('Error loading disk cache: $e');
    }
  }

  /// Persistently saves an item's barcode in local storage so it persists across refreshes
  Future<void> saveItemBarcode(String? itemId, String? itemName, String barcode) async {
    if (barcode.trim().isEmpty) return;
    final bc = barcode.trim();
    final idKey = itemId?.trim().toLowerCase() ?? '';
    final nameKey = itemName?.trim().toLowerCase() ?? '';

    if (idKey.isNotEmpty) _savedItemBarcodes[idKey] = bc;
    if (nameKey.isNotEmpty) _savedItemBarcodes[nameKey] = bc;

    // Immediately update any in-memory inventory items across branches
    _inventoryCache.forEach((_, list) {
      for (var item in list) {
        if (item is Map<String, dynamic>) {
          final iId = item['id']?.toString().toLowerCase() ?? '';
          final iName = item['name']?.toString().toLowerCase() ?? '';
          if ((idKey.isNotEmpty && iId == idKey) || (nameKey.isNotEmpty && iName == nameKey)) {
            item['barcode'] = bc;
          }
        }
      }
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_item_barcodes', jsonEncode(_savedItemBarcodes));
    } catch (e) {
      debugPrint('Error saving barcode cache: $e');
    }
    notifyListeners();
  }

  void _enrichBarcodes(List<dynamic> items) {
    for (var item in items) {
      if (item is Map<String, dynamic>) {
        final itemId = item['id']?.toString().toLowerCase() ?? '';
        final itemName = item['name']?.toString().toLowerCase() ?? '';

        final savedBc = (itemId.isNotEmpty ? _savedItemBarcodes[itemId] : null) ??
                        (itemName.isNotEmpty ? _savedItemBarcodes[itemName] : null);

        if (savedBc != null && savedBc.isNotEmpty) {
          item['barcode'] = savedBc;
        } else {
          final existingBarcode = item['barcode']?.toString() ?? '';
          if (existingBarcode.isNotEmpty) {
            if (itemId.isNotEmpty) _savedItemBarcodes[itemId] = existingBarcode;
            if (itemName.isNotEmpty) _savedItemBarcodes[itemName] = existingBarcode;
          }
        }
      }
    }
  }

  /// Persistently saves variant images in local storage so they persist across refreshes
  Future<void> saveVariantImages(String? itemId, String? itemName, List<dynamic> variants) async {
    final idKey = itemId?.trim().toLowerCase() ?? '';
    final nameKey = itemName?.trim().toLowerCase() ?? '';

    for (var v in variants) {
      String color = '';
      String imgUrl = '';
      String vId = '';

      if (v is Map) {
        color = (v['color'] ?? v['variant_name'] ?? v['name'] ?? '').toString().trim().toLowerCase();
        imgUrl = (v['image_url'] ?? v['imageUrl'] ?? '').toString().trim();
        vId = (v['id'] ?? '').toString().trim().toLowerCase();
      } else {
        try {
          color = (v.color as String? ?? '').trim().toLowerCase();
          imgUrl = (v.imageUrl as String? ?? '').trim();
          vId = (v.id as String? ?? '').trim().toLowerCase();
        } catch (_) {}
      }

      if (imgUrl.isNotEmpty) {
        if (idKey.isNotEmpty && color.isNotEmpty) _savedVariantImages['${idKey}_$color'] = imgUrl;
        if (nameKey.isNotEmpty && color.isNotEmpty) _savedVariantImages['${nameKey}_$color'] = imgUrl;
        if (vId.isNotEmpty) _savedVariantImages[vId] = imgUrl;
      }
    }

    // Immediately update in-memory cache
    _inventoryCache.forEach((_, list) {
      _enrichVariantImages(list);
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_variant_images', jsonEncode(_savedVariantImages));
    } catch (e) {
      debugPrint('Error saving variant images cache: $e');
    }
    notifyListeners();
  }

  String? getVariantImage(String? itemId, String? itemName, String? variantColor) {
    final idKey = itemId?.trim().toLowerCase() ?? '';
    final nameKey = itemName?.trim().toLowerCase() ?? '';
    final color = variantColor?.trim().toLowerCase() ?? '';

    return (idKey.isNotEmpty && color.isNotEmpty ? _savedVariantImages['${idKey}_$color'] : null) ??
           (nameKey.isNotEmpty && color.isNotEmpty ? _savedVariantImages['${nameKey}_$color'] : null);
  }

  void _enrichVariantImages(List<dynamic> items) {
    for (var item in items) {
      if (item is Map<String, dynamic>) {
        final itemId = item['id']?.toString().toLowerCase() ?? '';
        final itemName = item['name']?.toString().toLowerCase() ?? '';
        final rawVars = item['variants'];
        if (rawVars is List) {
          for (var v in rawVars) {
            if (v is Map<String, dynamic>) {
              final color = (v['color'] ?? v['variant_name'] ?? v['name'] ?? '').toString().trim().toLowerCase();
              final vId = (v['id'] ?? '').toString().trim().toLowerCase();
              final existingImg = (v['image_url'] ?? v['imageUrl'] ?? '').toString().trim();

              if (existingImg.isEmpty) {
                final cachedImg = (itemId.isNotEmpty && color.isNotEmpty ? _savedVariantImages['${itemId}_$color'] : null) ??
                                  (itemName.isNotEmpty && color.isNotEmpty ? _savedVariantImages['${itemName}_$color'] : null) ??
                                  (vId.isNotEmpty ? _savedVariantImages[vId] : null);
                if (cachedImg != null && cachedImg.isNotEmpty) {
                  v['image_url'] = cachedImg;
                }
              } else {
                if (itemId.isNotEmpty && color.isNotEmpty) _savedVariantImages['${itemId}_$color'] = existingImg;
                if (vId.isNotEmpty) _savedVariantImages[vId] = existingImg;
              }
            } else {
              try {
                final color = (v.color as String? ?? '').trim().toLowerCase();
                final vId = (v.id as String? ?? '').trim().toLowerCase();
                final currentImg = (v.imageUrl as String? ?? '').trim();
                if (currentImg.isEmpty) {
                  final cachedImg = (itemId.isNotEmpty && color.isNotEmpty ? _savedVariantImages['${itemId}_$color'] : null) ??
                                    (itemName.isNotEmpty && color.isNotEmpty ? _savedVariantImages['${itemName}_$color'] : null) ??
                                    (vId.isNotEmpty ? _savedVariantImages[vId] : null);
                  if (cachedImg != null && cachedImg.isNotEmpty) {
                    v.imageUrl = cachedImg;
                  }
                }
              } catch (_) {}
            }
          }
        }
      }
    }
  }

  // ─── INVENTORY ───────────────────────────────────────────────────

  List<dynamic>? getCachedInventory(String? branch) {
    final key = branch ?? 'default';
    final items = _inventoryCache[key];
    if (items != null) {
      _enrichBarcodes(items);
      _enrichVariantImages(items);
    }
    return items;
  }

  final Map<String, Future<List<dynamic>>> _pendingInventoryRequests = {};
  final Map<String, Future<List<dynamic>>> _pendingSalesRequests = {};
  final Map<String, Future<List<dynamic>>> _pendingPurchasesRequests = {};

  Future<List<dynamic>> getInventory({
    String? branch,
    bool forceRefresh = false,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  }) async {
    final key = branch ?? 'default';
    final requiredEpoch = _requiredInventoryEpoch(key);
    final isInvalidated = (_inventoryRefreshEpoch[key] ?? 0) < requiredEpoch;
    final cached = isInvalidated ? null : _inventoryCache[key];
    final lastFetch = _inventoryTimestamps[key];
    final isStale = isInvalidated ||
        lastFetch == null ||
        DateTime.now().difference(lastFetch) > _cacheDuration;

    // Load from disk only if in-memory is empty AND cache wasn't explicitly invalidated
    if (cached == null && !forceRefresh && !isInvalidated) {
      final diskData = await _readDiskList('cached_inventory_$key');
      if (diskData != null) {
        _enrichBarcodes(diskData);
        _enrichVariantImages(diskData);
        _inventoryCache[key] = diskData;
      }
    }

    final availableCache = isInvalidated ? null : _inventoryCache[key];

    if (!forceRefresh && !isInvalidated && availableCache != null) {
      if (isStale) {
        // Trigger background refresh without blocking
        _refreshInventory(branch, key, onBackgroundRefreshed);
      }
      _enrichBarcodes(availableCache);
      _enrichVariantImages(availableCache);
      return availableCache;
    }

    return await _refreshInventory(branch, key, onBackgroundRefreshed);
  }

  int _requiredInventoryEpoch(String key) {
    final branchEpoch = _branchInventoryInvalidateEpoch[key] ?? 0;
    return branchEpoch > _globalInventoryInvalidateEpoch
        ? branchEpoch
        : _globalInventoryInvalidateEpoch;
  }

  Future<List<dynamic>> _refreshInventory(
    String? branch,
    String key,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    if (_pendingInventoryRequests.containsKey(key)) {
      return await _pendingInventoryRequests[key]!;
    }
    final future = _doRefreshInventory(branch, key, onBackgroundRefreshed);
    _pendingInventoryRequests[key] = future;
    try {
      return await future;
    } finally {
      _pendingInventoryRequests.remove(key);
    }
  }

  Future<List<dynamic>> _doRefreshInventory(
    String? branch,
    String key,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    try {
      final targetEpoch = _requiredInventoryEpoch(key);
      final fresh = await _apiService
          .getInventory(branch: branch)
          .timeout(const Duration(seconds: 8), onTimeout: () => _inventoryCache[key] ?? []);
      _enrichBarcodes(fresh);
      _enrichVariantImages(fresh);
      _inventoryCache[key] = fresh;
      _inventoryTimestamps[key] = DateTime.now();
      final prevEpoch = _inventoryRefreshEpoch[key] ?? 0;
      if (targetEpoch > prevEpoch) {
        _inventoryRefreshEpoch[key] = targetEpoch;
      }
      _saveDiskList('cached_inventory_$key', fresh);
      notifyListeners();
      onBackgroundRefreshed?.call(fresh);
      return fresh;
    } catch (e) {
      if (_inventoryCache.containsKey(key)) return _inventoryCache[key]!;
      rethrow;
    }
  }

  void deductItemStockLocally(String itemId, {String? color, String? size, int quantity = 1}) {
    _inventoryCache.forEach((branchKey, items) {
      for (var item in items) {
        if (item is Map<String, dynamic> && item['id']?.toString() == itemId) {
          final soldColor = (color ?? '').trim().toLowerCase();
          final soldSize = (size ?? '').trim().toLowerCase();
          bool sizeDeducted = false;

          if (item['variants'] is List && (item['variants'] as List).isNotEmpty) {
            for (var v in (item['variants'] as List)) {
              if (v is Map) {
                final vColor = (v['color'] ?? v['variant_name'] ?? '').toString().trim().toLowerCase();
                final bool colorMatch = soldColor.isEmpty || vColor == soldColor || vColor == 'default';
                if (colorMatch && v['sizes'] is List) {
                  for (var sz in (v['sizes'] as List)) {
                    if (sz is Map) {
                      final szName = (sz['size'] ?? '').toString().trim().toLowerCase();
                      if (soldSize.isEmpty || szName == soldSize) {
                        final cur = int.tryParse(sz['stock']?.toString() ?? '0') ?? 0;
                        sz['stock'] = (cur - quantity).clamp(0, 999999);
                        sizeDeducted = true;
                        break;
                      }
                    }
                  }
                }
              }
              if (sizeDeducted) break;
            }

            // Fallback: match size across any variant
            if (!sizeDeducted && soldSize.isNotEmpty) {
              for (var v in (item['variants'] as List)) {
                if (v is Map && v['sizes'] is List) {
                  for (var sz in (v['sizes'] as List)) {
                    if (sz is Map) {
                      final szName = (sz['size'] ?? '').toString().trim().toLowerCase();
                      if (szName == soldSize) {
                        final cur = int.tryParse(sz['stock']?.toString() ?? '0') ?? 0;
                        sz['stock'] = (cur - quantity).clamp(0, 999999);
                        sizeDeducted = true;
                        break;
                      }
                    }
                  }
                }
                if (sizeDeducted) break;
              }
            }

            // Recalculate total item stock
            int newTotal = 0;
            for (var v in (item['variants'] as List)) {
              if (v is Map && v['sizes'] is List) {
                for (var sz in (v['sizes'] as List)) {
                  if (sz is Map) {
                    newTotal += (int.tryParse(sz['stock']?.toString() ?? '0') ?? 0);
                  }
                }
              }
            }
            item['stock'] = newTotal;
          } else {
            final cur = int.tryParse(item['stock']?.toString() ?? '0') ?? 0;
            item['stock'] = (cur - quantity).clamp(0, 999999);
          }
          item['stockUpdatedAt'] = DateTime.now().toIso8601String();
        }
      }
      _saveDiskList('cached_inventory_$branchKey', items);
    });
    notifyListeners();
  }

  void updateLocalItemStock(String itemId, Map<String, dynamic> updateData) {
    _inventoryCache.forEach((branchKey, items) {
      for (var item in items) {
        if (item is Map<String, dynamic> && item['id']?.toString() == itemId) {
          if (updateData.containsKey('stock')) {
            item['stock'] = updateData['stock'];
          }
          if (updateData.containsKey('variants') && updateData['variants'] is List) {
            item['variants'] = updateData['variants'];
            if (item.containsKey('items_size') && item['items_size'] is List) {
              final newRelSizes = <Map<String, dynamic>>[];
              for (var v in (updateData['variants'] as List)) {
                if (v is Map && v['sizes'] is List) {
                  for (var sz in (v['sizes'] as List)) {
                    if (sz is Map) {
                      newRelSizes.add({
                        'variant_id': v['id'],
                        'variant_name': v['color'],
                        'size': sz['size'],
                        'stock': sz['stock'],
                        'cost_price': sz['cost_price'] ?? sz['costPrice'] ?? 0.0,
                        'retail_price': sz['retail_price'] ?? sz['retailPrice'] ?? 0.0,
                        'barcode': sz['barcode'] ?? '',
                      });
                    }
                  }
                }
              }
              item['items_size'] = newRelSizes;
            }
          }
          if (updateData.containsKey('stock_updated_at')) {
            item['stockUpdatedAt'] = updateData['stock_updated_at'];
          }
        }
      }
      _saveDiskList('cached_inventory_$branchKey', items);
    });
    notifyListeners();
  }

  void invalidateInventory([String? branch]) {
    if (branch != null) {
      final nextEpoch = _requiredInventoryEpoch(branch) + 1;
      _branchInventoryInvalidateEpoch[branch] = nextEpoch;
      _inventoryCache.remove(branch);
      _inventoryTimestamps.remove(branch);
      _clearDiskCache('cached_inventory_$branch');
    } else {
      _globalInventoryInvalidateEpoch++;
      _branchInventoryInvalidateEpoch.updateAll(
        (_, v) => v > _globalInventoryInvalidateEpoch ? v : _globalInventoryInvalidateEpoch,
      );
      _inventoryCache.clear();
      _inventoryTimestamps.clear();
      _clearAllDiskInventoryCaches();
    }
    _clearAnalyticsCachesOnly();
    notifyListeners();
  }

  @visibleForTesting
  bool isInventoryDirtyForTest(String? branch) {
    final key = branch ?? 'default';
    return (_inventoryRefreshEpoch[key] ?? 0) < _requiredInventoryEpoch(key);
  }

  Future<void> _clearDiskCache(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {}
  }

  Future<void> _clearAllDiskInventoryCaches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((k) => k.startsWith('cached_inventory_')).toList();
      for (var k in keys) {
        await prefs.remove(k);
      }
    } catch (_) {}
  }

  // ─── SALES ───────────────────────────────────────────────────────

  List<dynamic>? getCachedSales(String? branch) {
    final key = branch ?? 'default';
    return _salesCache[key];
  }

  Future<List<dynamic>> getSales({
    String? branch,
    bool forceRefresh = false,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  }) async {
    final key = branch ?? 'default';
    final cached = _salesCache[key];
    final lastFetch = _salesTimestamps[key];
    final isStale = lastFetch == null || DateTime.now().difference(lastFetch) > _cacheDuration;

    if (cached == null) {
      final diskData = await _readDiskList('cached_sales_$key');
      if (diskData != null) {
        _salesCache[key] = diskData;
      }
    }

    final availableCache = _salesCache[key];

    if (!forceRefresh && availableCache != null) {
      if (isStale) {
        _refreshSales(branch, key, onBackgroundRefreshed);
      }
      return availableCache;
    }

    return await _refreshSales(branch, key, onBackgroundRefreshed);
  }

  Future<List<dynamic>> _refreshSales(
    String? branch,
    String key,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    if (_pendingSalesRequests.containsKey(key)) {
      return await _pendingSalesRequests[key]!;
    }
    final future = _doRefreshSales(branch, key, onBackgroundRefreshed);
    _pendingSalesRequests[key] = future;
    try {
      return await future;
    } finally {
      _pendingSalesRequests.remove(key);
    }
  }

  Future<List<dynamic>> _doRefreshSales(
    String? branch,
    String key,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    try {
      final fresh = await _apiService
          .getSales(branch: branch)
          .timeout(const Duration(seconds: 8), onTimeout: () => _salesCache[key] ?? []);
      _salesCache[key] = fresh;
      _salesTimestamps[key] = DateTime.now();
      _saveDiskList('cached_sales_$key', fresh);
      notifyListeners();
      onBackgroundRefreshed?.call(fresh);
      return fresh;
    } catch (e) {
      if (_salesCache.containsKey(key)) return _salesCache[key]!;
      rethrow;
    }
  }

  void addLocalSale(Map<String, dynamic> saleRow, {String? branch}) {
    final key = branch ?? 'default';
    final list = _salesCache[key] ?? [];
    list.insert(0, saleRow);
    _salesCache[key] = list;
    _saveDiskList('cached_sales_$key', list);
    _clearAnalyticsCachesOnly();
    notifyListeners();
  }

  void invalidateSales([String? branch]) {
    if (branch != null) {
      _salesCache.remove(branch);
      _salesTimestamps.remove(branch);
    } else {
      _salesCache.clear();
      _salesTimestamps.clear();
    }
    _clearAnalyticsCachesOnly();
    notifyListeners();
  }

  // ─── CATEGORIES ──────────────────────────────────────────────────

  List<dynamic>? getCachedCategories() => _categoriesCache;

  Future<List<dynamic>> getCategories({
    bool forceRefresh = false,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  }) async {
    final isStale = _categoriesTimestamp == null ||
        DateTime.now().difference(_categoriesTimestamp!) > _cacheDuration;

    if (!forceRefresh && _categoriesCache != null && _categoriesCache!.isNotEmpty) {
      if (isStale) {
        _refreshCategories(onBackgroundRefreshed);
      }
      return _categoriesCache!;
    }

    return await _refreshCategories(onBackgroundRefreshed);
  }

  Future<List<dynamic>> _refreshCategories(
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    try {
      final fresh = await _apiService
          .getCategories()
          .timeout(const Duration(seconds: 8), onTimeout: () => _categoriesCache ?? []);
      _categoriesCache = fresh;
      _categoriesTimestamp = DateTime.now();
      _saveDiskList('cached_categories', fresh);
      notifyListeners();
      onBackgroundRefreshed?.call(fresh);
      return fresh;
    } catch (e) {
      if (_categoriesCache != null) return _categoriesCache!;
      rethrow;
    }
  }

  void invalidateCategories() {
    _categoriesCache = null;
    _categoriesTimestamp = null;
    notifyListeners();
  }

  // ─── PURCHASES ───────────────────────────────────────────────────

  Future<List<dynamic>> getPurchases({
    String? branch,
    bool forceRefresh = false,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  }) async {
    final key = branch ?? 'default';
    final cached = _purchasesCache[key];
    final lastFetch = _purchasesTimestamps[key];
    final isStale = lastFetch == null || DateTime.now().difference(lastFetch) > _cacheDuration;

    if (!forceRefresh && cached != null) {
      if (isStale) {
        _refreshPurchases(branch, key, onBackgroundRefreshed);
      }
      return cached;
    }

    return await _refreshPurchases(branch, key, onBackgroundRefreshed);
  }

  Future<List<dynamic>> _refreshPurchases(
    String? branch,
    String key,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    if (_pendingPurchasesRequests.containsKey(key)) {
      return await _pendingPurchasesRequests[key]!;
    }
    final future = _doRefreshPurchases(branch, key, onBackgroundRefreshed);
    _pendingPurchasesRequests[key] = future;
    try {
      return await future;
    } finally {
      _pendingPurchasesRequests.remove(key);
    }
  }

  Future<List<dynamic>> _doRefreshPurchases(
    String? branch,
    String key,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    try {
      final fresh = await _apiService
          .getPurchases(branch: branch)
          .timeout(const Duration(seconds: 8), onTimeout: () => _purchasesCache[key] ?? []);
      _purchasesCache[key] = fresh;
      _purchasesTimestamps[key] = DateTime.now();
      notifyListeners();
      onBackgroundRefreshed?.call(fresh);
      return fresh;
    } catch (e) {
      if (_purchasesCache.containsKey(key)) return _purchasesCache[key]!;
      rethrow;
    }
  }

  void invalidatePurchases([String? branch]) {
    if (branch != null) {
      _purchasesCache.remove(branch);
      _purchasesTimestamps.remove(branch);
    } else {
      _purchasesCache.clear();
      _purchasesTimestamps.clear();
    }
    notifyListeners();
  }

  // ─── SUPPLIERS ───────────────────────────────────────────────────

  Future<List<dynamic>> getSuppliers({
    bool forceRefresh = false,
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  }) async {
    final isStale = _suppliersTimestamp == null ||
        DateTime.now().difference(_suppliersTimestamp!) > _cacheDuration;

    if (!forceRefresh && _suppliersCache != null && _suppliersCache!.isNotEmpty) {
      if (isStale) {
        _refreshSuppliers(onBackgroundRefreshed);
      }
      return _suppliersCache!;
    }

    return await _refreshSuppliers(onBackgroundRefreshed);
  }

  Future<List<dynamic>> _refreshSuppliers(
    Function(List<dynamic> freshData)? onBackgroundRefreshed,
  ) async {
    try {
      final fresh = await _apiService.getSuppliers();
      _suppliersCache = fresh;
      _suppliersTimestamp = DateTime.now();
      _saveDiskList('cached_suppliers', fresh);
      notifyListeners();
      onBackgroundRefreshed?.call(fresh);
      return fresh;
    } catch (e) {
      if (_suppliersCache != null) return _suppliersCache!;
      rethrow;
    }
  }

  void invalidateSuppliers() {
    _suppliersCache = null;
    _suppliersTimestamp = null;
    notifyListeners();
  }

  // ─── STOCK MOVEMENTS ─────────────────────────────────────────────

  List<Map<String, dynamic>>? getCachedStockMovements() => _stockMovementsCache;

  Future<List<Map<String, dynamic>>> getStockMovements({
    bool forceRefresh = false,
    String? itemId,
    String? movementType,
    int limit = 100,
    int offset = 0,
  }) async {
    final isStale = _stockMovementsTimestamp == null ||
        DateTime.now().difference(_stockMovementsTimestamp!) > _cacheDuration;

    if (!forceRefresh && _stockMovementsCache != null && _stockMovementsCache!.isNotEmpty && !isStale) {
      return _stockMovementsCache!;
    }

    try {
      final fresh = await _apiService.getStockMovements(
        itemId: itemId,
        movementType: movementType,
        limit: limit,
        offset: offset,
      );
      _stockMovementsCache = fresh;
      _stockMovementsTimestamp = DateTime.now();
      notifyListeners();
      return fresh;
    } catch (e) {
      if (_stockMovementsCache != null) return _stockMovementsCache!;
      rethrow;
    }
  }

  void invalidateStockMovements() {
    _stockMovementsCache = null;
    _stockMovementsTimestamp = null;
    notifyListeners();
  }

  // ─── PURCHASE RETURNS ────────────────────────────────────────────

  List<Map<String, dynamic>>? getCachedPurchaseReturns() => _purchaseReturnsCache;

  Future<List<Map<String, dynamic>>> getPurchaseReturns({
    bool forceRefresh = false,
    String? branch,
    String? status,
  }) async {
    final isStale = _purchaseReturnsTimestamp == null ||
        DateTime.now().difference(_purchaseReturnsTimestamp!) > _cacheDuration;

    if (!forceRefresh && _purchaseReturnsCache != null && _purchaseReturnsCache!.isNotEmpty && !isStale) {
      return _purchaseReturnsCache!;
    }

    try {
      final fresh = await _apiService.getPurchaseReturns(
        branch: branch,
        status: status,
      );
      _purchaseReturnsCache = fresh;
      _purchaseReturnsTimestamp = DateTime.now();
      notifyListeners();
      return fresh;
    } catch (e) {
      if (_purchaseReturnsCache != null) return _purchaseReturnsCache!;
      rethrow;
    }
  }

  void invalidatePurchaseReturns() {
    _purchaseReturnsCache = null;
    _purchaseReturnsTimestamp = null;
    notifyListeners();
  }

  /// Generic invalidation helper by key
  void invalidateCache(String key) {
    switch (key.toLowerCase()) {
      case 'inventory':
        invalidateInventory();
        break;
      case 'purchases':
        invalidatePurchases();
        break;
      case 'suppliers':
        invalidateSuppliers();
        break;
      case 'stock_movements':
        invalidateStockMovements();
        break;
      case 'purchase_returns':
        invalidatePurchaseReturns();
        break;
      case 'sales':
        invalidateSales();
        break;
      case 'categories':
        invalidateCategories();
        break;
      default:
        notifyListeners();
        break;
    }
  }

  void invalidateAll() {
    _inventoryCache.clear();
    _salesCache.clear();
    _purchasesCache.clear();
    _categoriesCache = null;
    _suppliersCache = null;
    _stockMovementsCache = null;
    _purchaseReturnsCache = null;
    _inventoryTimestamps.clear();
    _salesTimestamps.clear();
    _purchasesTimestamps.clear();
    _categoriesTimestamp = null;
    _suppliersTimestamp = null;
    _stockMovementsTimestamp = null;
    _purchaseReturnsTimestamp = null;
    _clearAnalyticsCachesOnly();
    _staffDirectoryCache = null;
    _staffDirectoryTimestamp = null;
    notifyListeners();
  }

  // ─── SALES ANALYTICS (FILTER-KEYED CACHE) ────────────────────────

  void _clearAnalyticsCachesOnly() {
    _analyticsDashboardCache.clear();
    _analyticsDashboardTimestamps.clear();
    _analyticsRankingsCache.clear();
    _analyticsRankingsTimestamps.clear();
    _analyticsDrilldownCache.clear();
    _analyticsDrilldownTimestamps.clear();
    _analyticsExtraViewsCache.clear();
    _analyticsExtraViewsTimestamps.clear();
    analyticsVersion.value++;
  }

  void invalidateAnalytics() {
    _clearAnalyticsCachesOnly();
    notifyListeners();
  }

  bool _isFresh(DateTime? ts) =>
      ts != null && DateTime.now().difference(ts) <= _cacheDuration;

  Future<AnalyticsDashboardData> getAnalyticsDashboard(
    AnalyticsFilter filter, {
    bool forceRefresh = false,
  }) async {
    final key = filter.cacheKey;
    if (!forceRefresh &&
        _analyticsDashboardCache.containsKey(key) &&
        _isFresh(_analyticsDashboardTimestamps[key])) {
      return _analyticsDashboardCache[key]!;
    }
    final data = await _apiService.getAnalyticsDashboard(filter);
    _analyticsDashboardCache[key] = data;
    _analyticsDashboardTimestamps[key] = DateTime.now();
    return data;
  }

  Future<AnalyticsRankingsData> getAnalyticsRankings(
    AnalyticsFilter filter, {
    AnalyticsRankingLevel level = AnalyticsRankingLevel.item,
    AnalyticsRankingSort sortBy = AnalyticsRankingSort.units,
    int limit = 50,
    bool forceRefresh = false,
  }) async {
    final key = '${filter.cacheKey}|${level.name}|${sortBy.name}|$limit';
    if (!forceRefresh &&
        _analyticsRankingsCache.containsKey(key) &&
        _isFresh(_analyticsRankingsTimestamps[key])) {
      return _analyticsRankingsCache[key]!;
    }
    final data = await _apiService.getAnalyticsRankings(
      filter,
      level: level,
      sortBy: sortBy,
      limit: limit,
    );
    _analyticsRankingsCache[key] = data;
    _analyticsRankingsTimestamps[key] = DateTime.now();
    return data;
  }

  Future<ItemDrilldownData> getItemAnalyticsDrilldown(
    String itemId,
    AnalyticsFilter filter, {
    bool forceRefresh = false,
  }) async {
    final key = '$itemId|${filter.cacheKey}';
    if (!forceRefresh &&
        _analyticsDrilldownCache.containsKey(key) &&
        _isFresh(_analyticsDrilldownTimestamps[key])) {
      return _analyticsDrilldownCache[key]!;
    }
    final data = await _apiService.getItemAnalyticsDrilldown(itemId, filter);
    _analyticsDrilldownCache[key] = data;
    _analyticsDrilldownTimestamps[key] = DateTime.now();
    return data;
  }

  Future<AnalyticsExtraViewsData> getAnalyticsExtraViews(
    AnalyticsFilter filter, {
    bool forceRefresh = false,
  }) async {
    final key = filter.cacheKey;
    if (!forceRefresh &&
        _analyticsExtraViewsCache.containsKey(key) &&
        _isFresh(_analyticsExtraViewsTimestamps[key])) {
      return _analyticsExtraViewsCache[key]!;
    }
    final data = await _apiService.getAnalyticsExtraViews(filter);
    _analyticsExtraViewsCache[key] = data;
    _analyticsExtraViewsTimestamps[key] = DateTime.now();
    return data;
  }

  Future<List<Map<String, dynamic>>> getStaffDirectoryForFilter({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _staffDirectoryCache != null &&
        _isFresh(_staffDirectoryTimestamp)) {
      return _staffDirectoryCache!;
    }
    final fresh = await _apiService.getStaffDirectoryForFilter();
    _staffDirectoryCache = fresh;
    _staffDirectoryTimestamp = DateTime.now();
    return fresh;
  }

  /// Clears in-memory caches and removes cached persistent data from disk
  Future<void> clearAllDiskCaches() async {
    invalidateAll();
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys();
      for (final key in keys) {
        if (key.startsWith('cached_')) {
          await prefs.remove(key);
        }
      }
    } catch (e) {
      debugPrint('Error clearing disk caches: $e');
    }
  }

  /// Generates a JSON string representing backed up local data and store settings
  Future<String> exportBackupJson() async {
    final prefs = await SharedPreferences.getInstance();
    final backupData = <String, dynamic>{
      'export_timestamp': DateTime.now().toIso8601String(),
      'store_settings': {
        'store_name': prefs.getString('store_name') ?? 'Smart Counter',
        'store_address': prefs.getString('store_address') ?? '',
        'store_phone': prefs.getString('store_phone') ?? '',
        'store_gstin': prefs.getString('store_gstin') ?? '',
        'receipt_tagline': prefs.getString('receipt_tagline') ?? '',
        'currency_symbol': prefs.getString('currency_symbol') ?? '₹',
        'currency_position': prefs.getString('currency_position') ?? 'before',
        'date_format': prefs.getString('date_format') ?? 'DD/MM/YYYY',
        'low_stock_threshold': prefs.getDouble('low_stock_threshold') ?? 10.0,
        'sgst_percent': prefs.getDouble('sgst_percent') ?? 0.0,
        'cgst_percent': prefs.getDouble('cgst_percent') ?? 0.0,
        'igst_percent': prefs.getDouble('igst_percent') ?? 0.0,
        'printer_paper_size': prefs.getString('printer_paper_size') ?? '58mm',
        'auto_print_receipt': prefs.getBool('auto_print_receipt') ?? false,
      },
      'inventory': _inventoryCache,
      'categories': _categoriesCache ?? [],
      'suppliers': _suppliersCache ?? [],
    };

    return const JsonEncoder.withIndent('  ').convert(backupData);
  }

  // Helper Methods for SharedPreferences Persistence
  Future<void> _saveDiskList(String key, List<dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(data);
      await prefs.setString(key, jsonStr);
    } catch (e) {
      debugPrint('Error saving disk list for $key: $e');
    }
  }

  Future<List<dynamic>?> _readDiskList(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && jsonStr.isNotEmpty) {
        return jsonDecode(jsonStr) as List<dynamic>;
      }
    } catch (e) {
      debugPrint('Error reading disk list for $key: $e');
    }
    return null;
  }

  /// Returns the effective low-stock threshold & alert toggle, syncing from remote
  /// `store_settings` into SharedPreferences so fresh sessions/ports stay in sync.
  Future<({double threshold, bool alertEnabled})> getEffectiveLowStockConfig() async {
    final prefs = await SharedPreferences.getInstance();
    double threshold = prefs.getDouble('low_stock_threshold') ?? 10.0;
    bool alertEnabled = prefs.getBool('low_stock_alert_enabled') ?? true;

    try {
      final remote = await _apiService.getStoreSettings();
      if (remote != null) {
        final remoteThreshold = double.tryParse(
          remote['low_stock_threshold']?.toString() ?? '',
        );
        if (remoteThreshold != null) {
          threshold = remoteThreshold;
          await prefs.setDouble('low_stock_threshold', remoteThreshold);
        }
        final remoteEnabled = remote['low_stock_alert_enabled'];
        if (remoteEnabled is bool) {
          alertEnabled = remoteEnabled;
          await prefs.setBool('low_stock_alert_enabled', remoteEnabled);
        }
      }
    } catch (e) {
      debugPrint('[DataRepository] Sync store settings warning: $e');
    }

    return (threshold: threshold, alertEnabled: alertEnabled);
  }

  /// Fetches persistent store and tax settings
  Future<Map<String, dynamic>> getStoreSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'store_name': prefs.getString('store_name') ?? 'Smart Counter',
      'owner_name': prefs.getString('owner_name') ?? '',
      'store_address': prefs.getString('store_address') ?? '',
      'store_phone': prefs.getString('store_phone') ?? '',
      'store_gstin': prefs.getString('store_gstin') ?? '',
      'receipt_tagline': prefs.getString('receipt_tagline') ?? 'Thank you for shopping with us!',
      'low_stock_threshold': prefs.getDouble('low_stock_threshold') ?? 10.0,
      'low_stock_alert_enabled': prefs.getBool('low_stock_alert_enabled') ?? true,
      'sgst_percent': prefs.getDouble('sgst_percent') ?? 0.0,
      'cgst_percent': prefs.getDouble('cgst_percent') ?? 0.0,
      'igst_percent': prefs.getDouble('igst_percent') ?? 0.0,
      'tax_inclusive': prefs.getBool('tax_inclusive') ?? false,
      'currency_symbol': prefs.getString('currency_symbol') ?? '₹',
      'currency_position': prefs.getString('currency_position') ?? 'before',
      'date_format': prefs.getString('date_format') ?? 'DD/MM/YYYY',
    };
  }

  /// Permanently saves tax and inventory rules settings to SharedPreferences and notifies UI listeners
  Future<void> saveTaxAndInventorySettings({
    required double sgst,
    required double cgst,
    required double igst,
    required double lowStockThreshold,
    required bool taxInclusive,
    required bool lowStockAlertEnabled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('sgst_percent', sgst);
    await prefs.setDouble('cgst_percent', cgst);
    await prefs.setDouble('igst_percent', igst);
    await prefs.setDouble('low_stock_threshold', lowStockThreshold);
    await prefs.setBool('tax_inclusive', taxInclusive);
    await prefs.setBool('low_stock_alert_enabled', lowStockAlertEnabled);
    notifySettingsChanged();
  }

  /// Notifies all listeners that global store settings or thresholds have been updated
  void notifySettingsChanged() {
    notifyListeners();
  }
}


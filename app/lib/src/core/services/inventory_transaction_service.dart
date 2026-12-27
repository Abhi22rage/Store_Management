import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';
import 'data_repository.dart';

/// Centralized service for all stock-modifying transactions in Smart Counter.
/// Ensures that stock changes always produce corresponding audit records in
/// `stock_adjustments`, `stock_movements`, or `purchase_rate_history`.
class InventoryTransactionService {
  InventoryTransactionService._();
  static final InventoryTransactionService instance = InventoryTransactionService._();

  final ApiService _apiService = ApiService();
  final DataRepository _repository = DataRepository();

  SupabaseClient get _db => Supabase.instance.client;

  /// Performs an atomic manual stock adjustment (Stock In or Stock Out).
  ///
  /// Can adjust at parent item level or specific variant level [itemSizeId].
  /// Logs to `stock_adjustments` and `stock_movements`.
  Future<Map<String, dynamic>> adjustStock({
    required String itemId,
    String? itemSizeId,
    required String adjustmentType, // 'stock_in' | 'stock_out'
    required int quantity,
    double? purchaseRate,
    String? supplierId,
    required String reason,
    String? remarks,
    String? branch,
    String? idempotencyKey,
  }) async {
    if (quantity <= 0) {
      throw ArgumentError('Adjustment quantity must be greater than zero.');
    }

    final user = _db.auth.currentUser;
    final userName = user?.userMetadata?['name'] ?? user?.email ?? 'Staff';

    final adjustmentId = await _apiService.createStockAdjustment(
      itemId: itemId,
      itemSizeId: itemSizeId,
      adjustmentType: adjustmentType,
      quantity: quantity,
      purchaseRate: purchaseRate,
      supplierId: supplierId,
      reason: reason,
      remarks: remarks,
      branch: branch,
      userId: user?.id,
      userName: userName,
      idempotencyKey: idempotencyKey,
    );

    // Invalidate inventory caches so UI immediately reflects updated stock
    _repository.invalidateCache('inventory');
    _repository.invalidateCache('stock_movements');

    return {
      'id': adjustmentId,
      'adjustmentType': adjustmentType,
      'quantity': quantity,
      'reason': reason,
      'status': 'success',
    };
  }

  /// Confirms a Draft purchase, credits inventory, updates Weighted Average Cost,
  /// and writes to the stock movement ledger.
  Future<bool> confirmPurchase({
    required String purchaseId,
  }) async {
    final user = _db.auth.currentUser;
    final userName = user?.userMetadata?['name'] ?? user?.email ?? 'Staff';

    final success = await _apiService.confirmPurchase(
      purchaseId,
      userId: user?.id,
      userName: userName,
    );

    if (success) {
      _repository.invalidateCache('purchases');
      _repository.invalidateCache('inventory');
      _repository.invalidateCache('stock_movements');
    }

    return success;
  }

  /// Creates a purchase return in 'Pending' status.
  Future<String> createPurchaseReturn({
    required String purchaseId,
    String? supplierId,
    required String returnNumber,
    required List<Map<String, dynamic>> items,
    String? remarks,
    String? branch,
  }) async {
    final user = _db.auth.currentUser;
    final userName = user?.userMetadata?['name'] ?? user?.email ?? 'Staff';

    final returnId = await _apiService.createPurchaseReturn(
      purchaseId: purchaseId,
      supplierId: supplierId,
      returnNumber: returnNumber,
      items: items,
      remarks: remarks,
      branch: branch,
      userId: user?.id,
      userName: userName,
    );

    _repository.invalidateCache('purchase_returns');
    return returnId;
  }

  /// Approves a purchase return: deducts item stock and generates movement records.
  Future<bool> approvePurchaseReturn({
    required String returnId,
  }) async {
    final user = _db.auth.currentUser;
    final userName = user?.userMetadata?['name'] ?? user?.email ?? 'Staff';

    final success = await _apiService.approvePurchaseReturn(
      returnId,
      userId: user?.id,
      userName: userName,
    );

    if (success) {
      _repository.invalidateCache('purchase_returns');
      _repository.invalidateCache('inventory');
      _repository.invalidateCache('stock_movements');
    }

    return success;
  }

  /// Rejects a pending purchase return with mandatory remarks (no stock deduction).
  Future<bool> rejectPurchaseReturn({
    required String returnId,
    required String remarks,
  }) async {
    final user = _db.auth.currentUser;
    final userName = user?.userMetadata?['name'] ?? user?.email ?? 'Staff';

    final success = await _apiService.rejectPurchaseReturn(
      returnId,
      remarks: remarks,
      userId: user?.id,
      userName: userName,
    );

    if (success) {
      _repository.invalidateCache('purchase_returns');
    }

    return success;
  }

  /// Performs an inter-branch stock transfer.
  /// Deducts stock from [fromBranch] and credits stock to [toBranch],
  /// creating unified 'Transfer Out' and 'Transfer In' audit movements.
  Future<String> transferStock({
    required String fromBranch,
    required String toBranch,
    required List<Map<String, dynamic>> items,
    String? notes,
    String? idempotencyKey,
  }) async {
    final user = _db.auth.currentUser;
    final userName = user?.userMetadata?['name'] ?? user?.email ?? 'Staff';

    final transferId = await _apiService.transferStockBetweenBranches(
      fromBranch: fromBranch,
      toBranch: toBranch,
      items: items,
      notes: notes,
      userId: user?.id,
      userName: userName,
      idempotencyKey: idempotencyKey,
    );

    _repository.invalidateCache('inventory');
    _repository.invalidateCache('stock_movements');
    return transferId;
  }

  /// Calculates Weighted Average Cost (WAC):
  /// (current_stock * old_avg + incoming_qty * new_rate) / (current_stock + incoming_qty)
  static double calculateWeightedAverageCost({
    required int currentStock,
    required double currentAvgCost,
    required int incomingQuantity,
    required double incomingRate,
  }) {
    if (incomingQuantity <= 0) return currentAvgCost;
    final totalQty = currentStock + incomingQuantity;
    if (totalQty <= 0) return incomingRate;

    final totalValue = (currentStock * currentAvgCost) + (incomingQuantity * incomingRate);
    return double.parse((totalValue / totalQty).toStringAsFixed(2));
  }
}

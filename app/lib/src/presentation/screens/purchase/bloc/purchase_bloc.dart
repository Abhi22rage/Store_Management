import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/inventory_transaction_service.dart';
import 'purchase_event.dart';
import 'purchase_state.dart';

class PurchaseBloc extends Bloc<PurchaseEvent, PurchaseState> {
  final ApiService _apiService = ApiService();
  final DataRepository _repository = DataRepository();
  final InventoryTransactionService _txService = InventoryTransactionService.instance;

  PurchaseBloc() : super(const PurchaseState()) {
    on<FetchPurchases>(_onFetchPurchases);
    on<FetchPurchaseDetails>(_onFetchPurchaseDetails);
    on<FetchSuppliers>(_onFetchSuppliers);
    on<AddPurchaseOrder>(_onAddPurchase);
    on<ConfirmPurchaseOrder>(_onConfirmPurchase);
    on<AddSupplier>(_onAddSupplier);
    on<UpdateSupplierOrder>(_onUpdateSupplier);
    on<FetchStockMovementsEvent>(_onFetchStockMovements);
    on<CreateStockAdjustmentEvent>(_onCreateStockAdjustment);
    on<FetchPurchaseReturnsEvent>(_onFetchPurchaseReturns);
    on<CreatePurchaseReturnEvent>(_onCreatePurchaseReturn);
    on<ApprovePurchaseReturnEvent>(_onApprovePurchaseReturn);
    on<RejectPurchaseReturnEvent>(_onRejectPurchaseReturn);
    on<FetchPurchaseDashboardStatsEvent>(_onFetchDashboardStats);
    on<TransferStockEvent>(_onTransferStock);
    on<RecordPurchasePayment>(_onRecordPurchasePayment);
    on<AttachPurchaseBill>(_onAttachPurchaseBill);
    on<UpdatePurchaseOrder>(_onUpdatePurchaseOrder);

    BranchService().addListener(_onBranchChanged);
  }

  void _onBranchChanged() {
    final branch = BranchService().currentBranch;
    add(FetchPurchases(branch: branch));
    add(FetchPurchaseDashboardStatsEvent(branch: branch));
  }

  @override
  Future<void> close() {
    BranchService().removeListener(_onBranchChanged);
    return super.close();
  }

  Future<void> _onFetchPurchases(
    FetchPurchases event,
    Emitter<PurchaseState> emit,
  ) async {
    if (state.purchases.isEmpty && !event.forceRefresh) {
      emit(state.copyWith(status: PurchaseStatus.loading));
    }
    try {
      final purchases = await _repository.getPurchases(
        branch: event.branch,
        forceRefresh: event.forceRefresh,
      );
      emit(state.copyWith(
        status: PurchaseStatus.success,
        purchases: purchases,
        errorMessage: null,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: PurchaseStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onFetchPurchaseDetails(
    FetchPurchaseDetails event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true));
    try {
      final details = await _apiService.getPurchaseDetails(event.purchaseId);
      emit(state.copyWith(
        isSubmitting: false,
        selectedPurchase: details,
        errorMessage: null,
      ));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onFetchSuppliers(
    FetchSuppliers event,
    Emitter<PurchaseState> emit,
  ) async {
    try {
      final suppliers = await _repository.getSuppliers(forceRefresh: event.forceRefresh);
      emit(state.copyWith(suppliers: suppliers));
    } catch (e) {
      // Non-fatal
    }
  }

  Future<void> _onAddPurchase(
    AddPurchaseOrder event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null));
    try {
      await _apiService.createPurchase(
        event.purchase,
        branch: event.branch,
        billFile: event.billFile,
      );
      final resolvedBranch = (event.branch != null && event.branch!.isNotEmpty)
          ? event.branch!
          : BranchService().currentBranch;
      _repository.invalidatePurchases(resolvedBranch);
      _repository.invalidateInventory();
      try {
        await _repository.getInventory(branch: resolvedBranch, forceRefresh: true);
      } catch (_) {}
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Purchase record saved successfully',
      ));
      add(FetchPurchases(branch: resolvedBranch, forceRefresh: true));
      add(FetchPurchaseDashboardStatsEvent(branch: resolvedBranch));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onConfirmPurchase(
    ConfirmPurchaseOrder event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null));
    try {
      await _txService.confirmPurchase(purchaseId: event.purchaseId);
      final resolvedBranch = (event.branch != null && event.branch!.isNotEmpty)
          ? event.branch!
          : BranchService().currentBranch;
      _repository.invalidatePurchases(resolvedBranch);
      _repository.invalidateInventory();
      try {
        await _repository.getInventory(branch: resolvedBranch, forceRefresh: true);
      } catch (_) {}
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Purchase confirmed & stock updated',
      ));
      add(FetchPurchases(branch: resolvedBranch, forceRefresh: true));
      add(FetchPurchaseDetails(purchaseId: event.purchaseId));
      add(FetchPurchaseDashboardStatsEvent(branch: resolvedBranch));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onAddSupplier(
    AddSupplier event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null));
    try {
      await _apiService.createSupplier(event.supplier, branch: event.branch);
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Supplier added successfully',
      ));
      add(FetchSuppliers(branch: event.branch, forceRefresh: true));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onUpdateSupplier(
    UpdateSupplierOrder event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null));
    try {
      await _apiService.updateSupplier(event.id, event.supplier);
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Supplier updated successfully',
      ));
      add(FetchSuppliers(branch: event.branch, forceRefresh: true));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onFetchStockMovements(
    FetchStockMovementsEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    try {
      final movements = await _repository.getStockMovements(
        forceRefresh: event.forceRefresh,
        itemId: event.itemId,
        movementType: event.movementType,
      );
      emit(state.copyWith(stockMovements: movements));
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
    }
  }

  Future<void> _onCreateStockAdjustment(
    CreateStockAdjustmentEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null));
    try {
      await _txService.adjustStock(
        itemId: event.itemId,
        itemSizeId: event.itemSizeId,
        adjustmentType: event.adjustmentType,
        quantity: event.quantity,
        purchaseRate: event.purchaseRate,
        supplierId: event.supplierId,
        reason: event.reason,
        remarks: event.remarks,
        branch: event.branch,
        idempotencyKey: event.idempotencyKey,
      );
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Stock adjustment applied successfully',
      ));
      add(const FetchStockMovementsEvent(forceRefresh: true));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onTransferStock(
    TransferStockEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null, errorMessage: null));
    try {
      final transferId = await _txService.transferStock(
        fromBranch: event.fromBranch,
        toBranch: event.toBranch,
        items: event.items,
        notes: event.notes,
        idempotencyKey: event.idempotencyKey,
      );
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Stock transferred successfully (ID: $transferId)',
      ));
      add(const FetchStockMovementsEvent(forceRefresh: true));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      ));
    }
  }

  Future<void> _onFetchPurchaseReturns(
    FetchPurchaseReturnsEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    try {
      final returns = await _repository.getPurchaseReturns(
        branch: event.branch,
        status: event.status,
        forceRefresh: event.forceRefresh,
      );
      emit(state.copyWith(purchaseReturns: returns));
    } catch (e) {
      emit(state.copyWith(errorMessage: e.toString()));
    }
  }

  Future<void> _onCreatePurchaseReturn(
    CreatePurchaseReturnEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null));
    try {
      await _txService.createPurchaseReturn(
        purchaseId: event.purchaseId,
        supplierId: event.supplierId,
        returnNumber: event.returnNumber,
        items: event.items,
        remarks: event.remarks,
        branch: event.branch,
      );
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Purchase return created (Pending approval)',
      ));
      add(FetchPurchaseReturnsEvent(branch: event.branch, forceRefresh: true));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onApprovePurchaseReturn(
    ApprovePurchaseReturnEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null));
    try {
      await _txService.approvePurchaseReturn(returnId: event.returnId);
      final resolvedBranch = (event.branch != null && event.branch!.isNotEmpty)
          ? event.branch!
          : BranchService().currentBranch;
      _repository.invalidatePurchaseReturns();
      _repository.invalidatePurchases(resolvedBranch);
      _repository.invalidateInventory();
      try {
        await _repository.getInventory(branch: resolvedBranch, forceRefresh: true);
      } catch (_) {}
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Purchase return approved and inventory deducted',
      ));
      add(FetchPurchaseReturnsEvent(branch: resolvedBranch, forceRefresh: true));
      add(FetchPurchases(branch: resolvedBranch, forceRefresh: true));
      add(const FetchStockMovementsEvent(forceRefresh: true));
      add(FetchPurchaseDashboardStatsEvent(branch: resolvedBranch));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _onRejectPurchaseReturn(
    RejectPurchaseReturnEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null, errorMessage: null));
    try {
      await _txService.rejectPurchaseReturn(
        returnId: event.returnId,
        remarks: event.remarks,
      );
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Purchase return rejected',
      ));
      add(FetchPurchaseReturnsEvent(branch: event.branch, forceRefresh: true));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      ));
    }
  }

  Future<void> _onFetchDashboardStats(
    FetchPurchaseDashboardStatsEvent event,
    Emitter<PurchaseState> emit,
  ) async {
    try {
      final stats = await _apiService.getPurchaseDashboardStats(branch: event.branch);
      emit(state.copyWith(dashboardStats: stats));
    } catch (e) {
      // Non-fatal
    }
  }

  Future<void> _onRecordPurchasePayment(
    RecordPurchasePayment event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null, errorMessage: null));
    try {
      final result = await _apiService.recordPurchasePayment(
        purchaseId: event.purchaseId,
        amount: event.amount,
        paymentDate: event.paymentDate,
        paymentMode: event.paymentMode,
        referenceNo: event.referenceNo,
        remarks: event.remarks,
        attachmentBytes: event.attachmentBytes,
        attachmentName: event.attachmentName,
        attachmentMime: event.attachmentMime,
        branch: event.branch,
      );
      _repository.invalidatePurchases(event.branch);
      final newStatus = (result['paymentStatus'] ?? '').toString();
      final msg = newStatus.toLowerCase() == 'paid'
          ? 'Bill marked as Paid'
          : 'Partial payment of ₹${event.amount.toStringAsFixed(2)} recorded';
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: msg,
      ));
      add(FetchPurchases(branch: event.branch, forceRefresh: true));
      add(FetchPurchaseDetails(purchaseId: event.purchaseId));
      add(FetchPurchaseDashboardStatsEvent(branch: event.branch));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      ));
    }
  }

  Future<void> _onAttachPurchaseBill(
    AttachPurchaseBill event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null, errorMessage: null));
    try {
      await _apiService.attachPurchaseBill(
        purchaseId: event.purchaseId,
        bytes: event.bytes,
        fileName: event.fileName,
        mimeType: event.mimeType,
      );
      _repository.invalidatePurchases(event.branch);
      emit(state.copyWith(
        isSubmitting: false,
        actionSuccessMessage: 'Invoice bill attached successfully',
      ));
      add(FetchPurchases(branch: event.branch, forceRefresh: true));
      add(FetchPurchaseDetails(purchaseId: event.purchaseId));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      ));
    }
  }

  Future<void> _onUpdatePurchaseOrder(
    UpdatePurchaseOrder event,
    Emitter<PurchaseState> emit,
  ) async {
    emit(state.copyWith(isSubmitting: true, actionSuccessMessage: null, errorMessage: null));
    try {
      final currentUser = AuthService().currentUser;
      final actorName = (currentUser?.name ?? '').trim().isNotEmpty
          ? currentUser!.name!.trim()
          : (currentUser?.email ?? 'Staff');
      final resolvedBranch = (event.branch != null && event.branch!.isNotEmpty)
          ? event.branch!
          : BranchService().currentBranch;

      final result = await _apiService.updatePurchaseWithAudit(
        purchaseId: event.purchaseId,
        beforePurchase: event.beforePurchase,
        updatedPurchase: Map<String, dynamic>.from(event.updatedPurchase),
        editReason: event.editReason,
        userId: currentUser?.id,
        userName: actorName,
        userRole: currentUser?.role,
        branch: resolvedBranch,
        suppliers: event.suppliers ?? state.suppliers,
      );

      _repository.invalidatePurchases(resolvedBranch);
      _repository.invalidateInventory();
      try {
        await _repository.getInventory(branch: resolvedBranch, forceRefresh: true);
      } catch (_) {}

      final refreshedPurchase = result['purchase'] is Map<String, dynamic>
          ? result['purchase'] as Map<String, dynamic>
          : null;
      final count = (result['changesCount'] as int?) ?? 0;
      emit(state.copyWith(
        isSubmitting: false,
        selectedPurchase: refreshedPurchase ?? state.selectedPurchase,
        actionSuccessMessage: count > 0
            ? 'Bill updated ($count change${count == 1 ? '' : 's'} logged to audit)'
            : 'Bill updated & audit logged',
      ));
      add(FetchPurchases(branch: resolvedBranch, forceRefresh: true));
      add(FetchPurchaseDetails(purchaseId: event.purchaseId));
      add(const FetchStockMovementsEvent(forceRefresh: true));
      add(FetchPurchaseDashboardStatsEvent(branch: resolvedBranch));
    } catch (e) {
      emit(state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      ));
    }
  }
}

import 'dart:typed_data';
import 'package:equatable/equatable.dart';
import 'package:image_picker/image_picker.dart';

abstract class PurchaseEvent extends Equatable {
  const PurchaseEvent();

  @override
  List<Object?> get props => [];
}

class FetchPurchases extends PurchaseEvent {
  final String? branch;
  final String? status;
  final String? supplierId;
  final bool forceRefresh;

  const FetchPurchases({
    this.branch,
    this.status,
    this.supplierId,
    this.forceRefresh = false,
  });

  @override
  List<Object?> get props => [branch, status, supplierId, forceRefresh];
}

class FetchPurchaseDetails extends PurchaseEvent {
  final String purchaseId;
  const FetchPurchaseDetails({required this.purchaseId});

  @override
  List<Object?> get props => [purchaseId];
}

class FetchSuppliers extends PurchaseEvent {
  final String? branch;
  final bool forceRefresh;

  const FetchSuppliers({this.branch, this.forceRefresh = false});

  @override
  List<Object?> get props => [branch, forceRefresh];
}

class AddPurchaseOrder extends PurchaseEvent {
  final Map<String, dynamic> purchase;
  final String? branch;
  final XFile? billFile;

  const AddPurchaseOrder({required this.purchase, this.branch, this.billFile});

  @override
  List<Object?> get props => [purchase, branch, billFile];
}

class ConfirmPurchaseOrder extends PurchaseEvent {
  final String purchaseId;
  final String? branch;

  const ConfirmPurchaseOrder({required this.purchaseId, this.branch});

  @override
  List<Object?> get props => [purchaseId, branch];
}

class AddSupplier extends PurchaseEvent {
  final Map<String, dynamic> supplier;
  final String? branch;

  const AddSupplier({required this.supplier, this.branch});

  @override
  List<Object?> get props => [supplier, branch];
}

class UpdateSupplierOrder extends PurchaseEvent {
  final String id;
  final Map<String, dynamic> supplier;
  final String? branch;

  const UpdateSupplierOrder({
    required this.id,
    required this.supplier,
    this.branch,
  });

  @override
  List<Object?> get props => [id, supplier, branch];
}

class FetchStockMovementsEvent extends PurchaseEvent {
  final String? itemId;
  final String? movementType;
  final bool forceRefresh;

  const FetchStockMovementsEvent({
    this.itemId,
    this.movementType,
    this.forceRefresh = false,
  });

  @override
  List<Object?> get props => [itemId, movementType, forceRefresh];
}

class CreateStockAdjustmentEvent extends PurchaseEvent {
  final String itemId;
  final String? itemSizeId;
  final String adjustmentType; // 'stock_in' | 'stock_out'
  final int quantity;
  final double? purchaseRate;
  final String? supplierId;
  final String reason;
  final String? remarks;
  final String? branch;
  final String? idempotencyKey;

  const CreateStockAdjustmentEvent({
    required this.itemId,
    this.itemSizeId,
    required this.adjustmentType,
    required this.quantity,
    this.purchaseRate,
    this.supplierId,
    required this.reason,
    this.remarks,
    this.branch,
    this.idempotencyKey,
  });

  @override
  List<Object?> get props => [
        itemId,
        itemSizeId,
        adjustmentType,
        quantity,
        purchaseRate,
        supplierId,
        reason,
        remarks,
        branch,
        idempotencyKey,
      ];
}

class FetchPurchaseReturnsEvent extends PurchaseEvent {
  final String? branch;
  final String? status;
  final bool forceRefresh;

  const FetchPurchaseReturnsEvent({
    this.branch,
    this.status,
    this.forceRefresh = false,
  });

  @override
  List<Object?> get props => [branch, status, forceRefresh];
}

class CreatePurchaseReturnEvent extends PurchaseEvent {
  final String purchaseId;
  final String? supplierId;
  final String returnNumber;
  final List<Map<String, dynamic>> items;
  final String? remarks;
  final String? branch;

  const CreatePurchaseReturnEvent({
    required this.purchaseId,
    this.supplierId,
    required this.returnNumber,
    required this.items,
    this.remarks,
    this.branch,
  });

  @override
  List<Object?> get props => [purchaseId, supplierId, returnNumber, items, remarks, branch];
}

class ApprovePurchaseReturnEvent extends PurchaseEvent {
  final String returnId;
  final String? branch;

  const ApprovePurchaseReturnEvent({required this.returnId, this.branch});

  @override
  List<Object?> get props => [returnId, branch];
}

class RejectPurchaseReturnEvent extends PurchaseEvent {
  final String returnId;
  final String remarks;
  final String? branch;

  const RejectPurchaseReturnEvent({
    required this.returnId,
    required this.remarks,
    this.branch,
  });

  @override
  List<Object?> get props => [returnId, remarks, branch];
}

class FetchPurchaseDashboardStatsEvent extends PurchaseEvent {
  final String? branch;
  const FetchPurchaseDashboardStatsEvent({this.branch});

  @override
  List<Object?> get props => [branch];
}

class TransferStockEvent extends PurchaseEvent {
  final String fromBranch;
  final String toBranch;
  final List<Map<String, dynamic>> items;
  final String? notes;
  final String? idempotencyKey;

  const TransferStockEvent({
    required this.fromBranch,
    required this.toBranch,
    required this.items,
    this.notes,
    this.idempotencyKey,
  });

  @override
  List<Object?> get props => [fromBranch, toBranch, items, notes, idempotencyKey];
}

class RecordPurchasePayment extends PurchaseEvent {
  final String purchaseId;
  final double amount;
  final DateTime paymentDate;
  final String paymentMode;
  final String? referenceNo;
  final String? remarks;
  final Uint8List? attachmentBytes;
  final String? attachmentName;
  final String? attachmentMime;
  final bool isFullSettlement;
  final String? branch;

  const RecordPurchasePayment({
    required this.purchaseId,
    required this.amount,
    required this.paymentDate,
    required this.paymentMode,
    this.referenceNo,
    this.remarks,
    this.attachmentBytes,
    this.attachmentName,
    this.attachmentMime,
    this.isFullSettlement = false,
    this.branch,
  });

  @override
  List<Object?> get props => [
        purchaseId,
        amount,
        paymentDate,
        paymentMode,
        referenceNo,
        remarks,
        attachmentBytes,
        attachmentName,
        attachmentMime,
        isFullSettlement,
        branch,
      ];
}

class AttachPurchaseBill extends PurchaseEvent {
  final String purchaseId;
  final Uint8List bytes;
  final String fileName;
  final String? mimeType;
  final String? branch;

  const AttachPurchaseBill({
    required this.purchaseId,
    required this.bytes,
    required this.fileName,
    this.mimeType,
    this.branch,
  });

  @override
  List<Object?> get props => [purchaseId, bytes, fileName, mimeType, branch];
}

class UpdatePurchaseOrder extends PurchaseEvent {
  final String purchaseId;
  final Map<String, dynamic> beforePurchase;
  final Map<String, dynamic> updatedPurchase;
  final String? editReason;
  final String? branch;
  final List<dynamic>? suppliers;

  const UpdatePurchaseOrder({
    required this.purchaseId,
    required this.beforePurchase,
    required this.updatedPurchase,
    this.editReason,
    this.branch,
    this.suppliers,
  });

  @override
  List<Object?> get props => [
        purchaseId,
        beforePurchase,
        updatedPurchase,
        editReason,
        branch,
        suppliers,
      ];
}

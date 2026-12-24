import 'package:equatable/equatable.dart';

enum PurchaseStatus { initial, loading, success, failure }

class PurchaseState extends Equatable {
  final PurchaseStatus status;
  final List<dynamic> purchases;
  final List<dynamic> suppliers;
  final List<Map<String, dynamic>> stockMovements;
  final List<Map<String, dynamic>> purchaseReturns;
  final Map<String, dynamic>? selectedPurchase;
  final Map<String, dynamic> dashboardStats;
  final bool isSubmitting;
  final String? actionSuccessMessage;
  final String? errorMessage;

  const PurchaseState({
    this.status = PurchaseStatus.initial,
    this.purchases = const [],
    this.suppliers = const [],
    this.stockMovements = const [],
    this.purchaseReturns = const [],
    this.selectedPurchase,
    this.dashboardStats = const {},
    this.isSubmitting = false,
    this.actionSuccessMessage,
    this.errorMessage,
  });

  PurchaseState copyWith({
    PurchaseStatus? status,
    List<dynamic>? purchases,
    List<dynamic>? suppliers,
    List<Map<String, dynamic>>? stockMovements,
    List<Map<String, dynamic>>? purchaseReturns,
    Map<String, dynamic>? selectedPurchase,
    Map<String, dynamic>? dashboardStats,
    bool? isSubmitting,
    String? actionSuccessMessage,
    String? errorMessage,
    bool clearSelectedPurchase = false,
  }) {
    return PurchaseState(
      status: status ?? this.status,
      purchases: purchases ?? this.purchases,
      suppliers: suppliers ?? this.suppliers,
      stockMovements: stockMovements ?? this.stockMovements,
      purchaseReturns: purchaseReturns ?? this.purchaseReturns,
      selectedPurchase: clearSelectedPurchase ? null : (selectedPurchase ?? this.selectedPurchase),
      dashboardStats: dashboardStats ?? this.dashboardStats,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      actionSuccessMessage: actionSuccessMessage,
      errorMessage: errorMessage,
    );
  }

  @override
  List<Object?> get props => [
        status,
        purchases,
        suppliers,
        stockMovements,
        purchaseReturns,
        selectedPurchase,
        dashboardStats,
        isSubmitting,
        actionSuccessMessage,
        errorMessage,
      ];
}

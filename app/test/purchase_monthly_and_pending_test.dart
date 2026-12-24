import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/monthly_purchases_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/pending_bills_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_stat_card.dart';

class FakePurchaseBloc extends Bloc<PurchaseEvent, PurchaseState>
    implements PurchaseBloc {
  FakePurchaseBloc(super.initialState) {
    on<PurchaseEvent>((event, emit) {});
  }
}

void main() {
  final now = DateTime.now();
  final thisMonthDate = DateTime(now.year, now.month, 10).toUtc().toIso8601String();
  final prevMonth = DateTime(now.year, now.month - 1, 15);
  final prevMonthDate = prevMonth.toUtc().toIso8601String();
  final prevMonthLabel = DateFormat('MMMM').format(prevMonth);
  final nextYearDate = DateTime(now.year + 1, now.month, 10).toUtc().toIso8601String();

  final samplePurchases = [
    {
      'id': 'p1',
      'purchaseNumber': 'INV-101',
      'supplierName': 'S',
      'supplierBusinessName': 'S S Ltd.',
      'suppliers': {'name': 'S', 'business_name': 'S S Ltd.'},
      'date': thisMonthDate,
      'grandTotal': 2250.0,
      'paymentStatus': 'Paid',
      'status': 'Confirmed',
      'items': [],
    },
    {
      'id': 'p2',
      'purchaseNumber': 'INV-102',
      'supplierName': 'Ak',
      'supplierBusinessName': 'A K Company',
      'suppliers': {'name': 'Ak', 'business_name': 'A K Company'},
      'date': thisMonthDate,
      'grandTotal': 1500.0,
      'paymentStatus': 'Unpaid',
      'status': 'Confirmed',
      'items': [],
    },
    {
      'id': 'p3',
      'purchaseNumber': 'INV-099',
      'supplierName': 'Ak',
      'supplierBusinessName': 'A K Company',
      'suppliers': {'name': 'Ak', 'business_name': 'A K Company'},
      'date': prevMonthDate,
      'grandTotal': 800.0,
      'paymentStatus': 'Partial',
      'status': 'Confirmed',
      'items': [],
    },
    {
      'id': 'p4',
      'purchaseNumber': 'INV-000',
      'supplierName': 'Ak',
      'supplierBusinessName': 'A K Company',
      'suppliers': {'name': 'Ak', 'business_name': 'A K Company'},
      'date': thisMonthDate,
      'grandTotal': 999.0,
      'paymentStatus': 'Unpaid',
      'status': 'Cancelled',
      'items': [],
    },
    {
      'id': 'p5',
      'purchaseNumber': 'INV-DRF',
      'supplierName': 'Ak',
      'supplierBusinessName': 'A K Company',
      'suppliers': {'name': 'Ak', 'business_name': 'A K Company'},
      'date': thisMonthDate,
      'grandTotal': 1050.0,
      'totalQuantity': 3,
      'paymentStatus': 'Unpaid',
      'status': 'Draft',
      'items': [],
    },
    {
      'id': 'p6',
      'purchaseNumber': 'INV-2027',
      'supplierName': 'S',
      'supplierBusinessName': 'S S Ltd.',
      'suppliers': {'name': 'S', 'business_name': 'S S Ltd.'},
      'date': nextYearDate,
      'grandTotal': 3100.0,
      'paymentStatus': 'Paid',
      'status': 'Confirmed',
      'items': [],
    },
  ];

  testWidgets(
    'MonthlyPurchasesScreen filters by month & supplier and shows total purchased amount',
    (tester) async {
      final fakeBloc = FakePurchaseBloc(
        PurchaseState(
          status: PurchaseStatus.success,
          purchases: samplePurchases,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: const MonthlyPurchasesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Current month shows INV-101 and INV-102 (excludes prev month INV-099, Cancelled INV-000, Draft INV-DRF, next year INV-2027)
      expect(find.text('INV-101'), findsOneWidget);
      expect(find.text('INV-102'), findsOneWidget);
      expect(find.text('INV-099'), findsNothing);
      expect(find.text('INV-000'), findsNothing);
      expect(find.text('INV-DRF'), findsNothing);
      expect(find.text('INV-2027'), findsNothing);
      expect(find.text('₹3750.00'), findsOneWidget);

      // Verify Year filter starts at 2026
      expect(find.text('2026'), findsOneWidget);

      // Filter by Supplier: S S Ltd.
      await tester.tap(find.text('All Suppliers'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('S S Ltd.').last);
      await tester.pumpAndSettle();

      expect(find.text('INV-101'), findsOneWidget);
      expect(find.text('INV-102'), findsNothing);
      expect(find.text('₹2250.00'), findsWidgets);

      // Reset Supplier to All Suppliers and switch to previous month
      await tester.tap(find.text('S S Ltd.').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Suppliers').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text(DateFormat('MMMM').format(DateTime(now.year, now.month))));
      await tester.pumpAndSettle();
      await tester.tap(find.text(prevMonthLabel).last);
      await tester.pumpAndSettle();

      expect(find.text('INV-099'), findsOneWidget);
      expect(find.text('INV-101'), findsNothing);
      expect(find.text('₹800.00'), findsWidgets);

      // Switch back to current month & switch Year to 2027
      await tester.tap(find.text(prevMonthLabel).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(DateFormat('MMMM').format(DateTime(now.year, now.month))).last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('${now.year}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${now.year + 1}').last);
      await tester.pumpAndSettle();

      expect(find.text('INV-2027'), findsOneWidget);
      expect(find.text('INV-101'), findsNothing);
      expect(find.text('₹3100.00'), findsWidgets);
    },
  );

  testWidgets(
    'PendingBillsScreen shows only non-cancelled bills with pending payment',
    (tester) async {
      final fakeBloc = FakePurchaseBloc(
        PurchaseState(
          status: PurchaseStatus.success,
          purchases: samplePurchases,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<PurchaseBloc>.value(
            value: fakeBloc,
            child: const PendingBillsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Shows Unpaid INV-102 (1500) and Partial INV-099 (800), hides Paid INV-101, Cancelled INV-000 & Draft INV-DRF
      expect(find.text('INV-102'), findsOneWidget);
      expect(find.text('INV-099'), findsOneWidget);
      expect(find.text('INV-101'), findsNothing);
      expect(find.text('INV-000'), findsNothing);
      expect(find.text('INV-DRF'), findsNothing);
      expect(find.text('₹2300.00'), findsOneWidget);
    },
  );

  test(
    'computePurchaseDashboardStats excludes Draft and Cancelled purchases from all totals',
    () {
      final ref = DateTime(2026, 12, 12, 15, 0);
      final stats = ApiService.computePurchaseDashboardStats(
        [
          {
            'grandTotal': 1810.0,
            'totalQuantity': 8,
            'status': 'Confirmed',
            'paymentStatus': 'Paid',
            'date': DateTime(2026, 12, 12, 10, 0).toUtc().toIso8601String(),
          },
          {
            'grandTotal': 500.0,
            'totalQuantity': 2,
            'status': 'Received',
            'paymentStatus': 'Unpaid',
            'date': DateTime(2026, 12, 5, 9, 0).toUtc().toIso8601String(),
          },
          {
            'grandTotal': 1050.0,
            'totalQuantity': 3,
            'status': 'Draft',
            'paymentStatus': 'Unpaid',
            'date': DateTime(2026, 12, 12, 11, 0).toUtc().toIso8601String(),
          },
          {
            'grandTotal': 999.0,
            'totalQuantity': 5,
            'status': 'Cancelled',
            'paymentStatus': 'Partial',
            'date': DateTime(2026, 12, 12, 12, 0).toUtc().toIso8601String(),
          },
        ],
        returnsCount: 1,
        referenceDate: ref,
      );

      expect(stats['totalPurchases'], 2310.0);
      expect(stats['todayPurchases'], 1810.0);
      expect(stats['monthlyPurchases'], 2310.0);
      expect(stats['pendingBills'], 1);
      expect(stats['totalQuantity'], 10);
      expect(stats['totalReturns'], 1);
    },
  );

  testWidgets(
    'PurchaseStatCard shows clickable indicator & ripple only when onTap is set',
    (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const PurchaseStatCard(
                  title: 'Total Purchases',
                  value: '₹1000',
                  subtitle: 'All-time gross',
                  icon: Icons.payments_outlined,
                ),
                PurchaseStatCard(
                  title: 'Monthly Purchases',
                  value: '₹500',
                  subtitle: 'December 2026',
                  icon: Icons.calendar_month_outlined,
                  onTap: () => tapped = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only the clickable card shows the forward cue icon
      expect(find.byIcon(Icons.arrow_forward_ios_rounded), findsOneWidget);
      await tester.tap(find.text('MONTHLY PURCHASES'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    },
  );
}


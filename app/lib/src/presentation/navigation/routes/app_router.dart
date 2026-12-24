import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/store_profile_service.dart';
import 'package:smart_store/src/presentation/screens/auth/login_screen.dart';
import 'package:smart_store/src/presentation/screens/auth/signup_screen.dart';
import 'package:smart_store/src/presentation/screens/settings/store_setup_screen.dart';
import 'package:smart_store/src/presentation/screens/dashboard/dashboard_screen.dart';
import 'package:smart_store/src/presentation/screens/analytics/sales_analytics_screen.dart';
import 'package:smart_store/src/presentation/screens/analytics/category_drilldown_screen.dart';
import 'package:smart_store/src/presentation/screens/analytics/item_drilldown_screen.dart';
import 'package:smart_store/src/presentation/screens/analytics/stock_value_screen.dart';
import 'package:smart_store/src/presentation/screens/inventory/inventory_screen.dart';
import 'package:smart_store/src/presentation/screens/sales/sales_screen.dart';
import 'package:smart_store/src/presentation/screens/sales/manual_sale_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/add_purchase_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/manual_stock_entry_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_bill_upload_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_bill_verification_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_history_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/monthly_purchases_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/pending_bills_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_detail_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/purchase_returns_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/new_purchase_return_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/stock_movement_ledger_screen.dart';
import 'package:smart_store/src/presentation/screens/purchase/stock_transfer_screen.dart';
import 'package:smart_store/src/presentation/screens/supplier/supplier_screen.dart';
import 'package:smart_store/src/presentation/screens/settings/settings_screen.dart';
import 'package:smart_store/src/presentation/screens/settings/user_management_screen.dart';
import 'package:smart_store/src/presentation/screens/settings/user_profile_screen.dart';
import 'package:smart_store/src/presentation/screens/settings/branch_management_screen.dart';
import 'package:smart_store/src/presentation/screens/inventory/category_management_screen.dart';
import 'package:smart_store/src/presentation/screens/layout/main_layout.dart';

class AppRouter {
  static GoRouter createRouter(
    AuthService authService, {
    StoreProfileService? storeProfileService,
  }) {
    final profileService = storeProfileService ?? StoreProfileService();
    return GoRouter(
      initialLocation: '/dashboard',
      refreshListenable: Listenable.merge([authService, profileService]),
      redirect: (context, state) {
        if (authService.isLoading) return null;

        final isAuth = authService.isAuthenticated;
        final loc = state.uri.path;
        final isLoginOrSignup = loc == '/login' || loc == '/signup';
        final isStoreSetup = loc == '/store-setup';

        if (!isAuth && !isLoginOrSignup) {
          return '/login';
        }

        if (isAuth && profileService.isInitialized) {
          final user = authService.currentUser;
          if (profileService.isCheckingOnboardingFor(user)) {
            profileService.ensureRemoteSyncedFor(user);
            return null;
          }
          if (profileService.needsOnboardingFor(user)) {
            return isStoreSetup ? null : '/store-setup';
          }
        }

        if (isAuth && (isLoginOrSignup || isStoreSetup)) {
          return '/dashboard';
        }

        return null;
      },
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, state) => LoginScreen(authService: authService),
        ),
        GoRoute(
          path: '/signup',
          builder: (context, state) => SignupScreen(authService: authService),
        ),
        GoRoute(
          path: '/store-setup',
          builder: (context, state) =>
              StoreSetupScreen(authService: authService),
        ),
        ShellRoute(
          builder: (context, state, child) {
            return MainLayout(child: child);
          },
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (context, state) => const DashboardScreen(),
            ),
            GoRoute(
              path: '/stock-value',
              builder: (context, state) => const StockValueScreen(),
            ),
            GoRoute(
              path: '/analytics',
              builder: (context, state) => const SalesAnalyticsScreen(),
              routes: [
                GoRoute(
                  path: 'category/:id',
                  builder: (context, state) => CategoryDrilldownScreen(
                    categoryId: state.pathParameters['id'] ?? '',
                    categoryName: state.uri.queryParameters['name'] ?? 'Category',
                  ),
                ),
                GoRoute(
                  path: 'item/:id',
                  builder: (context, state) => ItemDrilldownScreen(
                    itemId: state.pathParameters['id'] ?? '',
                  ),
                ),
              ],
            ),
            GoRoute(
              path: '/inventory',
              builder: (context, state) {
                final lowStock = state.uri.queryParameters['low_stock'] == 'true';
                return InventoryScreen(showLowStockOnly: lowStock);
              },
            ),
            GoRoute(
              path: '/inventory/categories',
              builder: (context, state) => const CategoryManagementScreen(),
            ),
            GoRoute(
              path: '/sales',
              builder: (context, state) => const SalesScreen(),
            ),
            GoRoute(
              path: '/sales/new',
              builder: (context, state) => const ManualSaleScreen(),
            ),
            GoRoute(
              path: '/purchase',
              builder: (context, state) => const PurchaseScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  builder: (context, state) => const AddPurchaseScreen(),
                ),
                GoRoute(
                  path: 'manual-stock',
                  builder: (context, state) => const ManualStockEntryScreen(),
                ),
                GoRoute(
                  path: 'bill-upload',
                  builder: (context, state) => const PurchaseBillUploadScreen(),
                ),
                GoRoute(
                  path: 'bill-verify',
                  builder: (context, state) {
                    final args = (state.extra as Map<String, dynamic>?) ?? {};
                    return PurchaseBillVerificationScreen(arguments: args);
                  },
                ),
                GoRoute(
                  path: 'history',
                  builder: (context, state) => const PurchaseHistoryScreen(),
                ),
                GoRoute(
                  path: 'monthly',
                  builder: (context, state) => const MonthlyPurchasesScreen(),
                ),
                GoRoute(
                  path: 'pending-bills',
                  builder: (context, state) => const PendingBillsScreen(),
                ),
                GoRoute(
                  path: 'detail/:id',
                  builder: (context, state) {
                    final id = state.pathParameters['id'] ?? '';
                    return PurchaseDetailScreen(purchaseId: id);
                  },
                ),
                GoRoute(
                  path: 'returns',
                  builder: (context, state) => const PurchaseReturnsScreen(),
                  routes: [
                    GoRoute(
                      path: 'new',
                      builder: (context, state) => const NewPurchaseReturnScreen(),
                    ),
                    GoRoute(
                      path: 'new/:id',
                      builder: (context, state) {
                        final id = state.pathParameters['id'];
                        return NewPurchaseReturnScreen(initialPurchaseId: id);
                      },
                    ),
                  ],
                ),
                GoRoute(
                  path: 'stock-ledger',
                  builder: (context, state) => const StockMovementLedgerScreen(),
                ),
                GoRoute(
                  path: 'stock-transfer',
                  builder: (context, state) => const StockTransferScreen(),
                ),
              ],
            ),
            GoRoute(
              path: '/suppliers',
              builder: (context, state) => const SupplierScreen(),
            ),
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
            GoRoute(
              path: '/settings/users',
              builder: (context, state) => UserManagementScreen(authService: authService),
            ),
            GoRoute(
              path: '/settings/branches',
              builder: (context, state) => const BranchManagementScreen(),
            ),
            GoRoute(
              path: '/profile',
              builder: (context, state) => UserProfileScreen(authService: authService),
            ),
            GoRoute(
              path: '/profile/:userId',
              builder: (context, state) => UserProfileScreen(
                authService: authService,
                userId: state.pathParameters['userId'],
                initialUser: state.extra as Map<String, dynamic>?,
              ),
            ),
          ],
        ),
      ],
    );
  }
}


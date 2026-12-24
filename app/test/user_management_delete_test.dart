import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/presentation/screens/settings/user_management_screen.dart';

class _TestAuthService extends ChangeNotifier implements AuthService {
  User? _user;

  _TestAuthService(this._user);

  @override
  User? get currentUser => _user;

  @override
  bool get isAuthenticated => _user != null;

  @override
  bool get isLoading => false;

  @override
  Future<Map<String, dynamic>?> fetchUserProfile(String userId) async => null;

  @override
  Future<({String? error, bool emailConfirmationPending})> updateUserProfile({
    required String userId,
    required String name,
    required String phone,
    required String email,
  }) async =>
      (error: null, emailConfirmationPending: false);

  @override
  Future<String?> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async =>
      null;

  @override
  Future<({String? avatarUrl, String? error})> uploadAndSaveProfilePhoto({
    required String userId,
    required XFile imageFile,
  }) async =>
      (avatarUrl: null, error: null);

  @override
  Future<String?> removeProfilePhoto({required String userId}) async => null;

  @override
  Future<String?> login(String credential, String password) async => null;

  @override
  Future<String?> signup({
    required String credential,
    required String password,
    required String role,
    String? branchId,
    String? branchName,
    String? name,
  }) async =>
      null;

  @override
  Future<void> logout() async {
    _user = null;
    notifyListeners();
  }
}

void main() {
  List<Map<String, dynamic>> makeSampleUsers() => [
        {
          'id': 'owner-1',
          'name': 'Owner Raj',
          'full_name': 'Owner Raj',
          'email': 'owner@store.com',
          'role': 'owner',
          'selected_branch': 'Main Store',
          'is_verified': true,
          'is_active': true,
          'is_deleted': false,
          'can_verify_users': true,
        },
        {
          'id': 'mgr-1',
          'name': 'Manager Meera',
          'full_name': 'Manager Meera',
          'email': 'meera@store.com',
          'role': 'manager',
          'selected_branch': 'Main Store',
          'is_verified': true,
          'is_active': true,
          'is_deleted': false,
          'can_verify_users': true,
        },
        {
          'id': 'staff-1',
          'name': 'Cashier Arjun',
          'full_name': 'Cashier Arjun',
          'email': 'arjun@store.com',
          'role': 'cashier',
          'selected_branch': 'Main Store',
          'is_verified': true,
          'is_active': true,
          'is_deleted': false,
          'can_verify_users': false,
        },
      ];

  testWidgets(
    'Owner can soft-delete a user preserving data, view in Deleted filter, and restore',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final users = makeSampleUsers();
      final owner = User(
        id: 'owner-1',
        email: 'owner@store.com',
        role: 'owner',
        name: 'Owner Raj',
        canVerifyUsers: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: UserManagementScreen(
            authService: _TestAuthService(owner),
            branchesLoader: () async => [
              {'name': 'Main Store'},
            ],
            usersLoader: () async =>
                users.map((u) => Map<String, dynamic>.from(u)).toList(),
            deleteUserHandler: (userId) async {
              final target = users.firstWhere((u) => u['id'] == userId);
              target['is_deleted'] = true;
              target['is_active'] = false;
              target['deleted_at'] = DateTime.now().toUtc().toIso8601String();
            },
            restoreUserHandler: (userId) async {
              final target = users.firstWhere((u) => u['id'] == userId);
              target['is_deleted'] = false;
              target['is_active'] = true;
              target['deleted_at'] = null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Owner cannot delete self (only mgr-1 and staff-1 have Delete buttons = 2)
      expect(find.text('Cashier Arjun'), findsOneWidget);
      expect(find.text('Delete'), findsNWidgets(2));

      // Tap Delete on Cashier Arjun (last card)
      await tester.ensureVisible(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(find.text('Delete User Account?'), findsOneWidget);
      expect(
        find.textContaining('No historical data will be deleted'),
        findsOneWidget,
      );

      await tester.tap(find.text('Delete User'));
      await tester.pumpAndSettle();

      // Hidden from active directory
      expect(find.text('Cashier Arjun'), findsNothing);
      expect(find.text('ACTIVE STORE PERSONNEL (2)'), findsOneWidget);

      // Switch Status filter to Deleted
      await tester.tap(find.text('All Status'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deleted').last);
      await tester.pumpAndSettle();

      expect(find.text('DELETED / ARCHIVED PERSONNEL (1)'), findsOneWidget);
      expect(find.text('Cashier Arjun'), findsOneWidget);
      expect(find.text('DELETED'), findsOneWidget);
      expect(find.text('Restore'), findsOneWidget);

      // Restore user
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Restore User Account?'), findsOneWidget);
      await tester.tap(find.text('Restore User'));
      await tester.pumpAndSettle();

      // Switch back to All Status -> Cashier Arjun is restored
      await tester.tap(find.text('Deleted'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Status').last);
      await tester.pumpAndSettle();

      expect(find.text('Cashier Arjun'), findsOneWidget);
      expect(find.text('ACTIVE STORE PERSONNEL (3)'), findsOneWidget);
    },
  );

  testWidgets(
    'Manager with verification privilege can delete non-owner staff only (never self or owner)',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final users = makeSampleUsers();
      final verifierManager = User(
        id: 'mgr-1',
        email: 'meera@store.com',
        role: 'manager',
        name: 'Manager Meera',
        canVerifyUsers: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: UserManagementScreen(
            authService: _TestAuthService(verifierManager),
            branchesLoader: () async => [
              {'name': 'Main Store'},
            ],
            usersLoader: () async =>
                users.map((u) => Map<String, dynamic>.from(u)).toList(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only Cashier Arjun should have Delete (not Owner Raj, not Manager Meera herself)
      expect(find.text('Delete'), findsOneWidget);
    },
  );

  testWidgets(
    'Manager without verification privilege cannot see Delete button',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final users = makeSampleUsers();
      final plainManager = User(
        id: 'mgr-2',
        email: 'plain@store.com',
        role: 'manager',
        name: 'Plain Manager',
        canVerifyUsers: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: UserManagementScreen(
            authService: _TestAuthService(plainManager),
            branchesLoader: () async => [
              {'name': 'Main Store'},
            ],
            usersLoader: () async =>
                users.map((u) => Map<String, dynamic>.from(u)).toList(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Delete'), findsNothing);
    },
  );

  testWidgets(
    'Owner sees Delete button on secondary owner-role card (never on own card)',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final owner = User(
        id: 'owner-1',
        email: 'owner@store.com',
        role: 'owner',
        name: 'Ajit Nath',
        canVerifyUsers: true,
      );

      final users = [
        {
          'id': 'owner-1',
          'name': 'Ajit Nath',
          'full_name': 'Ajit Nath',
          'email': 'owner@store.com',
          'role': 'owner',
          'selected_branch': 'Main Store',
          'is_verified': true,
          'is_active': true,
          'is_deleted': false,
          'can_verify_users': true,
        },
        {
          'id': 'owner-2',
          'name': 'Staff Member',
          'full_name': 'Staff Member',
          'email': '',
          'role': 'owner',
          'selected_branch': 'Main Store',
          'is_verified': true,
          'is_active': false,
          'is_deleted': false,
          'can_verify_users': false,
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: UserManagementScreen(
            authService: _TestAuthService(owner),
            branchesLoader: () async => [
              {'name': 'Main Store'},
            ],
            usersLoader: () async => users,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Secondary owner card gets Delete button; own card does not
      expect(find.text('Delete'), findsOneWidget);
    },
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/presentation/screens/settings/user_profile_screen.dart';

class FakeAuthService extends ChangeNotifier implements AuthService {
  User? _user;
  final Map<String, Map<String, dynamic>> profiles;
  String? lastUpdatedUserId;
  String? lastUpdatedName;
  String? lastUpdatedPhone;
  String? lastUpdatedEmail;
  String? lastNewPassword;
  String? lastRemovedPhotoUserId;

  FakeAuthService({
    required User currentUser,
    required this.profiles,
  }) : _user = currentUser;

  @override
  User? get currentUser => _user;

  @override
  bool get isAuthenticated => _user != null;

  @override
  bool get isLoading => false;

  @override
  Future<Map<String, dynamic>?> fetchUserProfile(String userId) async {
    return profiles[userId];
  }

  @override
  Future<({String? error, bool emailConfirmationPending})> updateUserProfile({
    required String userId,
    required String name,
    required String phone,
    required String email,
  }) async {
    lastUpdatedUserId = userId;
    lastUpdatedName = name;
    lastUpdatedPhone = phone;
    lastUpdatedEmail = email;

    final existing = profiles[userId] ?? {};
    profiles[userId] = {
      ...existing,
      'name': name,
      'full_name': name,
      'phone': phone,
      'email': email,
    };

    if (_user?.id == userId) {
      _user = _user!.copyWith(name: name, phone: phone, email: email);
      notifyListeners();
    }

    return (error: null, emailConfirmationPending: false);
  }

  @override
  Future<String?> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    lastNewPassword = newPassword;
    return null;
  }

  @override
  Future<({String? avatarUrl, String? error})> uploadAndSaveProfilePhoto({
    required String userId,
    required XFile imageFile,
  }) async {
    const url = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final existing = profiles[userId] ?? {};
    profiles[userId] = {...existing, 'avatar_url': url};
    if (_user?.id == userId) {
      _user = _user!.copyWith(avatarUrl: url);
      notifyListeners();
    }
    return (avatarUrl: url, error: null);
  }

  @override
  Future<String?> removeProfilePhoto({required String userId}) async {
    lastRemovedPhotoUserId = userId;
    final existing = profiles[userId] ?? {};
    profiles[userId] = {...existing, 'avatar_url': null};
    if (_user?.id == userId) {
      _user = _user!.copyWith(clearAvatarUrl: true);
      notifyListeners();
    }
    return null;
  }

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
  testWidgets('Own profile shows editable personal fields, read-only role/branch, and password security',
      (WidgetTester tester) async {
    final owner = User(
      id: 'user-1',
      email: 'owner@smartstore.com',
      role: 'owner',
      selectedBranch: 'Main Store',
      name: 'Rajesh Sharma',
      phone: '9876543210',
      isVerified: true,
      isActive: true,
      canVerifyUsers: true,
    );

    final authService = FakeAuthService(
      currentUser: owner,
      profiles: {
        'user-1': {
          'id': 'user-1',
          'name': 'Rajesh Sharma',
          'full_name': 'Rajesh Sharma',
          'email': 'owner@smartstore.com',
          'phone': '9876543210',
          'role': 'owner',
          'selected_branch': 'Main Store',
          'is_verified': true,
          'is_active': true,
          'can_verify_users': true,
        },
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: UserProfileScreen(authService: authService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MY PROFILE'), findsOneWidget);
    expect(find.text('Rajesh Sharma'), findsAtLeastNWidgets(1));
    expect(find.text('9876543210'), findsOneWidget);
    expect(find.text('owner@smartstore.com'), findsAtLeastNWidgets(1));
    expect(find.text('OWNER'), findsOneWidget);
    expect(find.text('Main Store'), findsOneWidget);
    expect(find.text('VERIFIED'), findsOneWidget);
    expect(find.text('Role & Branch Assignment'), findsNothing);
    expect(find.text('Password & Security'), findsOneWidget);

    // Enter Edit Mode
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Full Name'), 'Rajesh K. Sharma');
    await tester.enterText(find.widgetWithText(TextFormField, 'Phone Number'), '9988776655');
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(authService.lastUpdatedUserId, 'user-1');
    expect(authService.lastUpdatedName, 'Rajesh K. Sharma');
    expect(authService.lastUpdatedPhone, '9988776655');
    expect(find.text('Rajesh K. Sharma'), findsAtLeastNWidgets(1));

    // Toggle Change Password visibility
    await tester.ensureVisible(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();

    expect(find.text('Update Password'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Current Password'), 'oldpass123');
    await tester.enterText(find.widgetWithText(TextFormField, 'New Password'), 'newpass123');
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm New Password'), 'newpass123');
    await tester.ensureVisible(find.text('Update Password'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();

    expect(authService.lastNewPassword, 'newpass123');
  });

  testWidgets('Owner viewing staff profile can edit details but hides own-account password section',
      (WidgetTester tester) async {
    final owner = User(
      id: 'owner-1',
      email: 'owner@smartstore.com',
      role: 'owner',
      name: 'Owner',
    );

    final authService = FakeAuthService(
      currentUser: owner,
      profiles: {
        'staff-2': {
          'id': 'staff-2',
          'name': 'Amit Verma',
          'full_name': 'Amit Verma',
          'email': 'amit@smartstore.com',
          'phone': '9123456789',
          'role': 'cashier',
          'selected_branch': 'Branch West',
          'is_verified': true,
          'is_active': true,
          'can_verify_users': false,
        },
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: UserProfileScreen(
          authService: authService,
          userId: 'staff-2',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('USER PROFILE'), findsOneWidget);
    expect(find.text('Amit Verma'), findsAtLeastNWidgets(1));
    expect(find.text('Branch West'), findsAtLeastNWidgets(1));
    expect(find.text('Password & Security'), findsNothing);
    expect(find.text('Sign Out'), findsNothing);
    expect(find.text('Edit'), findsOneWidget);
  });

  testWidgets('Profile screen shows photo upload sheet and supports removing existing photo',
      (WidgetTester tester) async {
    const sampleDataUri =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

    final owner = User(
      id: 'user-1',
      email: 'owner@smartstore.com',
      role: 'owner',
      name: 'Rajesh Sharma',
      avatarUrl: sampleDataUri,
    );

    final authService = FakeAuthService(
      currentUser: owner,
      profiles: {
        'user-1': {
          'id': 'user-1',
          'name': 'Rajesh Sharma',
          'full_name': 'Rajesh Sharma',
          'email': 'owner@smartstore.com',
          'role': 'owner',
          'selected_branch': 'Main Store',
          'is_verified': true,
          'is_active': true,
          'avatar_url': sampleDataUri,
        },
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: UserProfileScreen(authService: authService),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Change Photo'), findsOneWidget);
    await tester.tap(find.text('Change Photo'));
    await tester.pumpAndSettle();

    expect(find.text('Take Photo'), findsOneWidget);
    expect(find.text('Choose from Gallery'), findsOneWidget);
    expect(find.text('Remove Current Photo'), findsOneWidget);

    await tester.tap(find.text('Remove Current Photo'));
    await tester.pumpAndSettle();

    expect(authService.lastRemovedPhotoUserId, 'user-1');
    expect(find.text('Add Profile Photo'), findsOneWidget);
  });
}

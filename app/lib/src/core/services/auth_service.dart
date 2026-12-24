import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import 'branch_service.dart';

class User {
  final String id;
  final String email;
  final String role; // 'owner', 'manager', 'cashier', 'inventory_clerk', 'staff'
  final String? selectedBranch;
  final String? name;
  final String? phone;
  final bool isVerified;
  final bool isActive;
  final bool canVerifyUsers;
  final String? avatarUrl;

  User({
    required this.id,
    required this.email,
    required this.role,
    this.selectedBranch,
    this.name,
    this.phone,
    this.isVerified = true,
    this.isActive = true,
    this.canVerifyUsers = false,
    this.avatarUrl,
  });

  bool get isOwner => role.toLowerCase() == 'owner';
  bool get isManager => role.toLowerCase() == 'manager';
  bool get isCashier => role.toLowerCase() == 'cashier';
  bool get isInventoryClerk => role.toLowerCase() == 'inventory_clerk';
  bool get canVerifyStaff => isOwner || (isManager && canVerifyUsers);

  User copyWith({
    String? email,
    String? selectedBranch,
    String? role,
    String? name,
    String? phone,
    bool? isVerified,
    bool? isActive,
    bool? canVerifyUsers,
    String? avatarUrl,
    bool clearAvatarUrl = false,
  }) {
    return User(
      id: id,
      email: email ?? this.email,
      role: role ?? this.role,
      selectedBranch: selectedBranch ?? this.selectedBranch,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      isVerified: isVerified ?? this.isVerified,
      isActive: isActive ?? this.isActive,
      canVerifyUsers: canVerifyUsers ?? this.canVerifyUsers,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
    );
  }
}

class AuthService extends ChangeNotifier {
  User? _currentUser;
  bool _isLoading = true;
  String? _currentSessionAuditId;
  bool _avatarsBucketMissing = false;
  bool _avatarColumnMissing = false;

  User? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isLoading => _isLoading;

  AuthService() {
    _init();
  }

  void _init() {
    // Listen to auth state changes for robust session management
    supabase.Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
      final event = data.event;
      final session = data.session;

      if (event == supabase.AuthChangeEvent.signedIn && session != null) {
        await _refreshSession();
        await _createSessionAudit(session);
      } else if (event == supabase.AuthChangeEvent.signedOut) {
        await _deactivateSessionAudit();
        _currentUser = null;
        _isLoading = false;
        notifyListeners();
      } else if (event == supabase.AuthChangeEvent.tokenRefreshed) {
        await _refreshSession();
        await _updateSessionActivity();
      } else {
        await _refreshSession();
      }
    });
  }

  // ─── SESSION AUDIT LOGIC ───────────────────────────────────────

  Future<void> _createSessionAudit(supabase.Session session) async {
    try {
      final client = supabase.Supabase.instance.client;
      // We store the session audit in the public schema
      final response = await client.from('user_sessions').insert({
        'user_id': session.user.id,
        'user_agent': 'Flutter App', // In a real app, use device_info_plus
        'is_active': true,
      }).select('id').single();

      _currentSessionAuditId = response['id'];
    } catch (e) {
      debugPrint('Error creating session audit: $e');
    }
  }

  Future<void> _updateSessionActivity() async {
    if (_currentSessionAuditId == null) return;
    try {
      await supabase.Supabase.instance.client
          .from('user_sessions')
          .update({'last_active_at': DateTime.now().toIso8601String()})
          .eq('id', _currentSessionAuditId!);
    } catch (e) {
      debugPrint('Error updating session activity: $e');
    }
  }

  Future<void> _deactivateSessionAudit() async {
    if (_currentSessionAuditId == null) return;
    try {
      await supabase.Supabase.instance.client
          .from('user_sessions')
          .update({'is_active': false})
          .eq('id', _currentSessionAuditId!);
      _currentSessionAuditId = null;
    } catch (e) {
      debugPrint('Error deactivating session audit: $e');
    }
  }

  // ─── REFRESH SESSION & FETCH ROLE/BRANCH ────────────────────────
  Future<void> _refreshSession() async {
    final session = supabase.Supabase.instance.client.auth.currentSession;
    if (session != null) {
      try {
        // 1. Check profiles table (retry without new columns if migration not yet applied)
        Map<String, dynamic>? profile;
        try {
          final List<dynamic> pRows = await supabase.Supabase.instance.client
              .from('profiles')
              .select('name, full_name, role, selected_branch, is_verified, is_active, is_deleted, can_verify_users, phone, avatar_url')
              .eq('id', session.user.id);
          if (pRows.isNotEmpty) {
            profile = pRows.first as Map<String, dynamic>;
          }
        } catch (e) {
          try {
            final List<dynamic> pRows = await supabase.Supabase.instance.client
                .from('profiles')
                .select('name, full_name, role, selected_branch, is_verified, is_active, can_verify_users, phone, avatar_url')
                .eq('id', session.user.id);
            if (pRows.isNotEmpty) {
              profile = pRows.first as Map<String, dynamic>;
            }
          } catch (_) {
            try {
              final List<dynamic> pRows = await supabase.Supabase.instance.client
                  .from('profiles')
                  .select('name, full_name, role, selected_branch, is_verified, is_active, can_verify_users, phone')
                  .eq('id', session.user.id);
              if (pRows.isNotEmpty) {
                profile = pRows.first as Map<String, dynamic>;
              }
            } catch (innerErr) {
              debugPrint('[AuthService] profiles query error: $innerErr');
            }
          }
        }

        // 2. Check public.users table (synced legacy schema)
        Map<String, dynamic>? userRow;
        try {
          final List<dynamic> uRows = await supabase.Supabase.instance.client
              .from('users')
              .select('name, email, role, selected_branch, is_verified, is_active, is_deleted, can_verify_users, phone, avatar_url')
              .eq('id', session.user.id);
          if (uRows.isNotEmpty) {
            userRow = uRows.first as Map<String, dynamic>;
          }
        } catch (_) {
          try {
            final List<dynamic> uRows = await supabase.Supabase.instance.client
                .from('users')
                .select('name, email, role, selected_branch, is_verified, is_active, can_verify_users, phone')
                .eq('id', session.user.id);
            if (uRows.isNotEmpty) {
              userRow = uRows.first as Map<String, dynamic>;
            }
          } catch (innerErr) {
            debugPrint('[AuthService] users query error: $innerErr');
          }
        }

        final isDeleted = (profile?['is_deleted'] as bool? ?? false) ||
            (userRow?['is_deleted'] as bool? ?? false);
        if (isDeleted) {
          try {
            await supabase.Supabase.instance.client.auth.signOut();
          } catch (_) {}
          _currentUser = null;
          _isLoading = false;
          notifyListeners();
          return;
        }

        // 3. Resolve role from profiles, users table, or auth metadata
        final String? pRole = profile?['role']?.toString();
        final String? uRole = userRow?['role']?.toString();
        final String? mRole = session.user.userMetadata?['role']?.toString();

        String resolvedRole = 'owner'; // Default to owner so admin is never locked out
        if (pRole != null && pRole.isNotEmpty) {
          resolvedRole = pRole.toLowerCase();
        } else if (uRole != null && uRole.isNotEmpty) {
          resolvedRole = uRole.toLowerCase();
        } else if (mRole != null && mRole.isNotEmpty) {
          resolvedRole = mRole.toLowerCase();
        }

        // If any source marks this account as owner, ensure full Owner authority
        if (pRole?.toLowerCase() == 'owner' || uRole?.toLowerCase() == 'owner' || mRole?.toLowerCase() == 'owner') {
          resolvedRole = 'owner';
        }

        // Check if there is ANY other verified non-deleted owner in the store. If not, this user MUST be the owner!
        if (resolvedRole != 'owner') {
          try {
            List<dynamic> owners;
            try {
              owners = await supabase.Supabase.instance.client
                  .from('profiles')
                  .select('id')
                  .eq('role', 'owner')
                  .eq('is_verified', true)
                  .or('is_deleted.is.null,is_deleted.eq.false')
                  .neq('id', session.user.id)
                  .limit(1);
            } catch (_) {
              owners = await supabase.Supabase.instance.client
                  .from('profiles')
                  .select('id')
                  .eq('role', 'owner')
                  .eq('is_verified', true)
                  .neq('id', session.user.id)
                  .limit(1);
            }
            if (owners.isEmpty) {
              resolvedRole = 'owner';
            }
          } catch (_) {}
        }

        final isOwner = resolvedRole == 'owner';
        final isVerified = isOwner || (profile?['is_verified'] as bool? ?? userRow?['is_verified'] as bool? ?? true);
        final isActive = isOwner || (profile?['is_active'] as bool? ?? userRow?['is_active'] as bool? ?? true);
        final canVerify = isOwner || (profile?['can_verify_users'] as bool? ?? userRow?['can_verify_users'] as bool? ?? false);
        final branch = profile?['selected_branch']?.toString() ?? userRow?['selected_branch']?.toString();
        final name = _pickNonEmpty([
          profile?['full_name']?.toString(),
          profile?['name']?.toString(),
          userRow?['name']?.toString(),
          session.user.userMetadata?['full_name']?.toString(),
          session.user.userMetadata?['name']?.toString(),
          session.user.email?.split('@').first,
        ]);
        final cachedAvatar = await _getCachedAvatar(session.user.id);
        final avatarUrl = _pickNonEmpty([
          profile?['avatar_url']?.toString(),
          userRow?['avatar_url']?.toString(),
          session.user.userMetadata?['avatar_url']?.toString(),
          cachedAvatar,
        ]);

        _currentUser = User(
          id: session.user.id,
          email: session.user.email ?? '',
          role: resolvedRole,
          selectedBranch: branch,
          name: name,
          phone: profile?['phone']?.toString() ?? userRow?['phone']?.toString(),
          isVerified: isVerified,
          isActive: isActive,
          canVerifyUsers: canVerify,
          avatarUrl: avatarUrl,
        );

        // Auto-heal profiles table in background if owner was missing or mislabeled
        if (isOwner && (pRole == null || pRole.toLowerCase() != 'owner' || profile?['is_verified'] != true)) {
          supabase.Supabase.instance.client.from('profiles').upsert({
            'id': session.user.id,
            'name': name,
            'full_name': name,
            'email': session.user.email,
            'role': 'owner',
            'is_verified': true,
            'is_active': true,
            'can_verify_users': true,
          }).then((_) {}).catchError((_) {});
        }

        // Sync branch selection from database if available
        if (branch != null && branch.isNotEmpty) {
          BranchService().setBranch(branch, persistToDb: false);
        }
      } catch (e) {
        debugPrint('[AuthService] ❌ Error fetching profile: $e');
        _currentUser = User(
          id: session.user.id,
          email: session.user.email ?? '',
          role: 'owner', // Default to owner so store owner is never locked out
          isVerified: true,
          isActive: true,
          canVerifyUsers: true,
        );
      }
    } else {
      _currentUser = null;
    }
    _isLoading = false;
    notifyListeners();
  }

  // ─── AUTH ACTIONS ──────────────────────────────────────────────

  Future<String?> login(String credential, String password) async {
    try {
      final isEmail = credential.contains('@');
      final res = await supabase.Supabase.instance.client.auth.signInWithPassword(
        email: isEmail ? credential : null,
        phone: !isEmail ? credential : null,
        password: password,
      );

      // Verify that user is active and approved by store owner
      if (res.user != null) {
        try {
          // 1. Fetch profile record
          Map<String, dynamic>? profileData;
          try {
            profileData = await supabase.Supabase.instance.client
                .from('profiles')
                .select('role, is_verified, is_active, is_deleted, name, full_name')
                .eq('id', res.user!.id)
                .maybeSingle();
          } catch (_) {
            try {
              profileData = await supabase.Supabase.instance.client
                  .from('profiles')
                  .select('role, is_verified, is_active, name, full_name')
                  .eq('id', res.user!.id)
                  .maybeSingle();
            } catch (_) {}
          }

          // 2. Fetch legacy users record if available
          Map<String, dynamic>? userRow;
          try {
            final List<dynamic> uRows = await supabase.Supabase.instance.client
                .from('users')
                .select('role, is_verified, is_active, is_deleted, name')
                .eq('id', res.user!.id);
            if (uRows.isNotEmpty) {
              userRow = uRows.first as Map<String, dynamic>;
            }
          } catch (_) {
            try {
              final List<dynamic> uRows = await supabase.Supabase.instance.client
                  .from('users')
                  .select('role, is_verified, is_active, name')
                  .eq('id', res.user!.id);
              if (uRows.isNotEmpty) {
                userRow = uRows.first as Map<String, dynamic>;
              }
            } catch (_) {}
          }

          final bool isDeleted = (profileData?['is_deleted'] as bool? ?? false) ||
              (userRow?['is_deleted'] as bool? ?? false);
          if (isDeleted) {
            await supabase.Supabase.instance.client.auth.signOut();
            return 'This user account has been deleted. Please contact the store administrator.';
          }

          final String? pRole = profileData?['role']?.toString();
          final String? uRole = userRow?['role']?.toString();
          final String? mRole = res.user!.userMetadata?['role']?.toString();

          // Resolve role with preference for owner
          String role = 'staff';
          if (pRole != null && pRole.isNotEmpty) {
            role = pRole.toLowerCase();
          } else if (uRole != null && uRole.isNotEmpty) {
            role = uRole.toLowerCase();
          } else if (mRole != null && mRole.isNotEmpty) {
            role = mRole.toLowerCase();
          }

          bool isOwner = role == 'owner' ||
              pRole?.toLowerCase() == 'owner' ||
              uRole?.toLowerCase() == 'owner' ||
              mRole?.toLowerCase() == 'owner';

          // If not explicitly owner, check if ANY other verified owner exists in the database.
          // If no other verified owner exists, this user is promoted to Owner to avoid lockouts!
          if (!isOwner) {
            try {
              List<dynamic> owners;
              try {
                owners = await supabase.Supabase.instance.client
                    .from('profiles')
                    .select('id')
                    .eq('role', 'owner')
                    .eq('is_verified', true)
                    .or('is_deleted.is.null,is_deleted.eq.false')
                    .neq('id', res.user!.id)
                    .limit(1);
              } catch (_) {
                owners = await supabase.Supabase.instance.client
                    .from('profiles')
                    .select('id')
                    .eq('role', 'owner')
                    .eq('is_verified', true)
                    .neq('id', res.user!.id)
                    .limit(1);
              }
              if (owners.isEmpty) {
                isOwner = true;
                role = 'owner';
              }
            } catch (_) {}
          }

          final isVerified = isOwner ||
              (profileData?['is_verified'] as bool? ??
                  userRow?['is_verified'] as bool? ??
                  false);
          final isActive = isOwner ||
              (profileData?['is_active'] as bool? ??
                  userRow?['is_active'] as bool? ??
                  true);
          final userName = profileData?['name']?.toString() ??
              profileData?['full_name']?.toString() ??
              userRow?['name']?.toString() ??
              res.user!.email ??
              'Staff';

          if (isOwner) {
            role = 'owner';
            // Auto-heal profiles table to ensure database has owner flags in sync
            try {
              await supabase.Supabase.instance.client.from('profiles').upsert({
                'id': res.user!.id,
                'email': res.user!.email,
                'name': userName,
                'full_name': userName,
                'role': 'owner',
                'is_verified': true,
                'is_active': true,
                'can_verify_users': true,
                'updated_at': DateTime.now().toIso8601String(),
              });
            } catch (_) {}
          } else {
            // Check verification and suspension for non-owners
            if (!isVerified) {
              await supabase.Supabase.instance.client.auth.signOut();
              return 'Your account is pending verification. Please wait for activation.';
            }
            if (!isActive) {
              await supabase.Supabase.instance.client.auth.signOut();
              return 'Your account has been suspended by the store administrator.';
            }
          }

          // Record login audit log
          try {
            await supabase.Supabase.instance.client.from('activity_logs').insert({
              'user_id': res.user!.id,
              'user_name': userName,
              'user_role': role,
              'action_type': 'LOGIN',
              'description': 'User $userName ($role) logged into the system',
            });
          } catch (_) {}
        } catch (e) {
          debugPrint('[AuthService] Warning checking profile status: $e');
        }
      }

      return null; // onAuthStateChange will handle the rest
    } on supabase.AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> signup({
    required String credential,
    required String password,
    required String role,
    String? branchId,
    String? branchName,
    String? name,
  }) async {
    try {
      final isEmail = credential.contains('@');
      final response = await supabase.Supabase.instance.client.auth.signUp(
        email: isEmail ? credential : null,
        phone: !isEmail ? credential : null,
        password: password,
        data: {
          'name': name ?? (isEmail ? credential.split('@').first : 'New User'),
          'role': role,
          if (branchId != null && branchId.isNotEmpty) 'branch_id': branchId,
          if (branchName != null && branchName.isNotEmpty) 'branch_name': branchName,
        },
      );
      
      if (response.user != null) {
        // If signing up as owner or if role is owner, ensure profiles record is verified immediately
        if (role.toLowerCase() == 'owner') {
          try {
            await supabase.Supabase.instance.client.from('profiles').upsert({
              'id': response.user!.id,
              'email': response.user!.email,
              'name': name ?? response.user!.email?.split('@').first,
              'full_name': name ?? response.user!.email?.split('@').first,
              'role': 'owner',
              'is_verified': true,
              'is_active': true,
              'can_verify_users': true,
              'selected_branch': branchName,
              'updated_at': DateTime.now().toIso8601String(),
            });
          } catch (_) {}
        }
        return null;
      }
      return 'Signup failed';
    } on supabase.AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  // ─── PROFILE MANAGEMENT ────────────────────────────────────────

  String? _pickNonEmpty(List<String?> candidates) {
    for (final item in candidates) {
      if (item != null && item.trim().isNotEmpty) {
        return item.trim();
      }
    }
    return null;
  }

  Future<String?> _getCachedAvatar(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('avatar_url_$userId');
    } catch (_) {
      return null;
    }
  }

  Future<void> _setCachedAvatar(String userId, String? url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (url == null || url.trim().isEmpty) {
        await prefs.remove('avatar_url_$userId');
      } else {
        await prefs.setString('avatar_url_$userId', url.trim());
      }
    } catch (_) {}
  }

  /// Fetches full profile record for [userId] from `public.profiles` (with `public.users` fallback).
  Future<Map<String, dynamic>?> fetchUserProfile(String userId) async {
    final client = supabase.Supabase.instance.client;
    Map<String, dynamic>? profile;

    try {
      profile = await client
          .from('profiles')
          .select('id, name, full_name, email, phone, role, selected_branch, is_verified, is_active, can_verify_users, verified_at, created_at, updated_at, avatar_url')
          .eq('id', userId)
          .maybeSingle();
    } catch (e) {
      try {
        profile = await client
            .from('profiles')
            .select('id, name, full_name, email, phone, role, selected_branch, is_verified, is_active, can_verify_users, verified_at, created_at, updated_at')
            .eq('id', userId)
            .maybeSingle();
      } catch (innerErr) {
        debugPrint('[AuthService] fetchUserProfile profiles error: $innerErr');
      }
    }

    if (profile == null) {
      try {
        final uRow = await client
            .from('users')
            .select('id, name, email, phone, role, selected_branch, is_verified, is_active, can_verify_users, created_at, updated_at, avatar_url')
            .eq('id', userId)
            .maybeSingle();
        if (uRow != null) {
          profile = Map<String, dynamic>.from(uRow);
        }
      } catch (_) {
        try {
          final uRow = await client
              .from('users')
              .select('id, name, email, phone, role, selected_branch, is_verified, is_active, can_verify_users, created_at, updated_at')
              .eq('id', userId)
              .maybeSingle();
          if (uRow != null) {
            profile = Map<String, dynamic>.from(uRow);
          }
        } catch (innerErr) {
          debugPrint('[AuthService] fetchUserProfile users error: $innerErr');
        }
      }
    }

    final cachedAvatar = await _getCachedAvatar(userId);
    final isOwnAccount = _currentUser != null && _currentUser!.id == userId;

    if (profile == null && isOwnAccount) {
      return {
        'id': _currentUser!.id,
        'name': _currentUser!.name ?? _currentUser!.email.split('@').first,
        'full_name': _currentUser!.name ?? '',
        'email': _currentUser!.email,
        'phone': _currentUser!.phone ?? '',
        'role': _currentUser!.role,
        'selected_branch': _currentUser!.selectedBranch ?? 'Main Store',
        'is_verified': _currentUser!.isVerified,
        'is_active': _currentUser!.isActive,
        'can_verify_users': _currentUser!.canVerifyUsers,
        'avatar_url': _pickNonEmpty([_currentUser!.avatarUrl, cachedAvatar]),
      };
    }

    if (profile != null) {
      final merged = Map<String, dynamic>.from(profile);
      final resolvedAvatar = _pickNonEmpty([
        merged['avatar_url']?.toString(),
        if (isOwnAccount) client.auth.currentUser?.userMetadata?['avatar_url']?.toString(),
        cachedAvatar,
      ]);
      if (resolvedAvatar != null) {
        merged['avatar_url'] = resolvedAvatar;
      }
      return merged;
    }

    return profile;
  }

  /// Uploads a cropped profile photo for [userId] and persists `avatar_url`.
  /// Uses Supabase Storage (`avatars`, then `product-images` fallback) and falls back to base64 data URI if needed.
  Future<({String? avatarUrl, String? error})> uploadAndSaveProfilePhoto({
    required String userId,
    required XFile imageFile,
  }) async {
    final client = supabase.Supabase.instance.client;
    final isOwnAccount = _currentUser?.id == userId;

    try {
      String ext = imageFile.name.split('.').last.toLowerCase();
      if (ext.isEmpty || ext.length > 5 || ext == imageFile.name.toLowerCase()) {
        ext = 'png';
      }
      final bytes = await imageFile.readAsBytes();
      final ts = DateTime.now().millisecondsSinceEpoch;
      String? finalUrl;

      // 1. Try dedicated 'avatars' bucket (skip if already detected missing in this session)
      if (!_avatarsBucketMissing) {
        try {
          final storagePath = '$userId/avatar_$ts.$ext';
          await client.storage.from('avatars').uploadBinary(
                storagePath,
                bytes,
                fileOptions: supabase.FileOptions(contentType: 'image/$ext', upsert: true),
              );
          finalUrl = client.storage.from('avatars').getPublicUrl(storagePath);
        } catch (e) {
          if (e.toString().contains('Bucket not found')) {
            _avatarsBucketMissing = true;
          }
          debugPrint('[AuthService] avatars bucket not ready, using fallback: $e');
        }
      }

      // 2. Fallback to existing 'product-images' bucket if 'avatars' bucket isn't provisioned yet
      if (finalUrl == null || finalUrl.isEmpty) {
        try {
          final storagePath = 'avatars/${userId}_$ts.$ext';
          await client.storage.from('product-images').uploadBinary(
                storagePath,
                bytes,
                fileOptions: supabase.FileOptions(contentType: 'image/$ext', upsert: true),
              );
          finalUrl = client.storage.from('product-images').getPublicUrl(storagePath);
        } catch (e) {
          debugPrint('[AuthService] product-images fallback upload error: $e');
        }
      }

      // 3. Fallback to compact base64 data URI if storage buckets are unavailable
      finalUrl ??= 'data:image/$ext;base64,${base64Encode(bytes)}';

      await _persistAvatarUrl(userId: userId, avatarUrl: finalUrl, isOwnAccount: isOwnAccount);

      // Record audit log
      try {
        final actorName = _currentUser?.name ?? _currentUser?.email ?? 'User';
        await client.from('activity_logs').insert({
          'user_id': _currentUser?.id,
          'user_name': actorName,
          'user_role': _currentUser?.role ?? 'staff',
          'action_type': 'PROFILE_PHOTO_UPDATED',
          'description': isOwnAccount
              ? '$actorName updated their profile photo.'
              : '$actorName updated the profile photo for user $userId.',
        });
      } catch (_) {}

      return (avatarUrl: finalUrl, error: null);
    } catch (e) {
      return (avatarUrl: null, error: e.toString());
    }
  }

  /// Removes the profile photo for [userId].
  Future<String?> removeProfilePhoto({required String userId}) async {
    final client = supabase.Supabase.instance.client;
    final isOwnAccount = _currentUser?.id == userId;

    try {
      await _persistAvatarUrl(userId: userId, avatarUrl: null, isOwnAccount: isOwnAccount);

      try {
        final actorName = _currentUser?.name ?? _currentUser?.email ?? 'User';
        await client.from('activity_logs').insert({
          'user_id': _currentUser?.id,
          'user_name': actorName,
          'user_role': _currentUser?.role ?? 'staff',
          'action_type': 'PROFILE_PHOTO_REMOVED',
          'description': isOwnAccount
              ? '$actorName removed their profile photo.'
              : '$actorName removed the profile photo for user $userId.',
        });
      } catch (_) {}

      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> _persistAvatarUrl({
    required String userId,
    required String? avatarUrl,
    required bool isOwnAccount,
  }) async {
    final client = supabase.Supabase.instance.client;
    await _setCachedAvatar(userId, avatarUrl);

    // Sync HTTP URL (or clear) to auth user metadata for own account
    if (isOwnAccount && (avatarUrl == null || !avatarUrl.startsWith('data:'))) {
      try {
        await client.auth.updateUser(
          supabase.UserAttributes(
            data: {'avatar_url': avatarUrl},
          ),
        );
      } catch (_) {}
    }

    // Best-effort update in public.profiles (skip repeat calls if schema hasn't migrated yet)
    if (!_avatarColumnMissing) {
      try {
        await client.from('profiles').update({
          'avatar_url': avatarUrl,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', userId);
      } catch (e) {
        if (e.toString().contains('PGRST204') || e.toString().contains('avatar_url')) {
          _avatarColumnMissing = true;
        }
        debugPrint('[AuthService] profiles avatar_url update skipped (run avatar SQL migration): $e');
      }
    }

    // Best-effort update in public.users
    try {
      await client.from('users').update({
        'avatar_url': avatarUrl,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);
    } catch (_) {}

    if (isOwnAccount && _currentUser != null) {
      _currentUser = avatarUrl == null
          ? _currentUser!.copyWith(clearAvatarUrl: true)
          : _currentUser!.copyWith(avatarUrl: avatarUrl);
      notifyListeners();
    }
  }

  /// Updates editable profile fields (Full Name, Phone, Email) for [userId].
  /// Returns a record with optional [error] and whether [emailConfirmationPending] was triggered.
  Future<({String? error, bool emailConfirmationPending})> updateUserProfile({
    required String userId,
    required String name,
    required String phone,
    required String email,
  }) async {
    final client = supabase.Supabase.instance.client;
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    final cleanEmail = email.trim();
    final isOwnAccount = _currentUser?.id == userId;
    bool emailConfirmationPending = false;

    try {
      if (isOwnAccount) {
        final authUser = client.auth.currentUser;
        final currentAuthEmail = (authUser?.email ?? _currentUser?.email ?? '').trim();
        final emailChanged = cleanEmail.isNotEmpty && cleanEmail.toLowerCase() != currentAuthEmail.toLowerCase();

        await client.auth.updateUser(
          supabase.UserAttributes(
            email: emailChanged ? cleanEmail : null,
            data: {
              'name': cleanName,
              'full_name': cleanName,
              'phone': cleanPhone,
            },
          ),
        );

        if (emailChanged) {
          emailConfirmationPending = true;
        }
      }

      // Persist changes in public.profiles (update existing row, or upsert if missing)
      final profilePayload = {
        'name': cleanName,
        'full_name': cleanName,
        'phone': cleanPhone.isEmpty ? null : cleanPhone,
        'email': cleanEmail.isEmpty ? null : cleanEmail,
        'updated_at': DateTime.now().toIso8601String(),
      };
      final updatedRows = await client
          .from('profiles')
          .update(profilePayload)
          .eq('id', userId)
          .select('id');
      if ((updatedRows as List).isEmpty) {
        await client.from('profiles').upsert({
          'id': userId,
          ...profilePayload,
          if (isOwnAccount && _currentUser != null) 'role': _currentUser!.role,
          if (isOwnAccount && _currentUser != null) 'is_verified': _currentUser!.isVerified,
          if (isOwnAccount && _currentUser != null) 'is_active': _currentUser!.isActive,
        });
      }

      // Best-effort sync to legacy public.users table
      try {
        await client.from('users').update({
          'name': cleanName,
          'phone': cleanPhone.isEmpty ? null : cleanPhone,
          'email': cleanEmail.isEmpty ? null : cleanEmail,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', userId);
      } catch (_) {}

      // Refresh local AuthService state immediately if editing own profile
      if (isOwnAccount && _currentUser != null) {
        _currentUser = _currentUser!.copyWith(
          name: cleanName,
          phone: cleanPhone,
          email: emailConfirmationPending ? _currentUser!.email : (cleanEmail.isNotEmpty ? cleanEmail : _currentUser!.email),
        );
        notifyListeners();
      }

      // Record audit log
      try {
        final actorName = _currentUser?.name ?? _currentUser?.email ?? 'User';
        final actorRole = _currentUser?.role ?? 'staff';
        await client.from('activity_logs').insert({
          'user_id': _currentUser?.id,
          'user_name': actorName,
          'user_role': actorRole,
          'action_type': 'PROFILE_UPDATED',
          'description': isOwnAccount
              ? '$actorName updated their profile details.'
              : '$actorName updated profile details for $cleanName ($cleanEmail).',
        });
      } catch (_) {}

      return (error: null, emailConfirmationPending: emailConfirmationPending);
    } on supabase.AuthException catch (e) {
      return (error: e.message, emailConfirmationPending: false);
    } catch (e) {
      return (error: e.toString(), emailConfirmationPending: false);
    }
  }

  /// Changes the currently signed-in user's password after optionally verifying [currentPassword].
  Future<String?> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final client = supabase.Supabase.instance.client;
    final authUser = client.auth.currentUser;
    if (authUser == null || _currentUser == null) {
      return 'You must be signed in to change your password.';
    }

    try {
      // Verify current password if user signed in via email
      final userEmail = authUser.email ?? _currentUser!.email;
      if (userEmail.isNotEmpty && currentPassword.isNotEmpty) {
        try {
          await client.auth.signInWithPassword(
            email: userEmail,
            password: currentPassword,
          );
        } on supabase.AuthException {
          return 'Current password is incorrect.';
        }
      }

      await client.auth.updateUser(
        supabase.UserAttributes(password: newPassword),
      );

      // Record password change audit log
      try {
        final actorName = _currentUser?.name ?? userEmail;
        await client.from('activity_logs').insert({
          'user_id': _currentUser!.id,
          'user_name': actorName,
          'user_role': _currentUser!.role,
          'action_type': 'PASSWORD_CHANGED',
          'description': '$actorName changed their account password.',
        });
      } catch (_) {}

      return null;
    } on supabase.AuthException catch (e) {
      return e.message;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> logout() async {
    await supabase.Supabase.instance.client.auth.signOut();
  }
}

class AuthProvider extends InheritedNotifier<AuthService> {
  const AuthProvider({
    super.key,
    required AuthService authService,
    required super.child,
  }) : super(notifier: authService);

  static AuthService of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AuthProvider>()!.notifier!;
  }
}

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/common/role_badge.dart';
import 'package:smart_store/src/presentation/common/user_avatar.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/branch_service.dart';

class UserManagementScreen extends StatefulWidget {
  final AuthService authService;
  final Future<List<Map<String, dynamic>>> Function()? usersLoader;
  final Future<List<Map<String, dynamic>>> Function()? branchesLoader;
  final Future<void> Function(String userId)? deleteUserHandler;
  final Future<void> Function(String userId)? restoreUserHandler;

  const UserManagementScreen({
    super.key,
    required this.authService,
    this.usersLoader,
    this.branchesLoader,
    this.deleteUserHandler,
    this.restoreUserHandler,
  });

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _activityLogs = [];
  List<Map<String, dynamic>> _branches = [];
  bool _isLoading = true;
  bool _isLoadingLogs = false;

  // Search & Filter state
  final TextEditingController _searchController = TextEditingController();
  String _selectedRoleFilter = 'All Roles';
  String _selectedStatusFilter = 'All Status';
  String _selectedBranchFilter = 'All Branches';
  String _selectedLogTypeFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 2 && _activityLogs.isEmpty) {
        _loadActivityLogs();
      }
    });
    _initData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    await Future.wait([
      _loadUsers(),
      _loadBranches(),
    ]);
  }

  Future<void> _loadBranches() async {
    try {
      if (widget.branchesLoader != null) {
        final loaded = await widget.branchesLoader!();
        if (mounted) setState(() => _branches = loaded);
        return;
      }
      final branches = BranchService().branches;
      if (branches.isNotEmpty) {
        setState(() => _branches = branches);
      } else {
        await BranchService().refreshBranches();
        if (mounted) {
          setState(() => _branches = BranchService().branches);
        }
      }
    } catch (e) {
      debugPrint('[UserManagement] Error loading branches: $e');
    }
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      if (widget.usersLoader != null) {
        final loaded = await widget.usersLoader!();
        if (mounted) {
          setState(() {
            _users = loaded;
            _isLoading = false;
          });
        }
        return;
      }

      // Query profiles with all authorization, branch & soft-delete details (fallbacks for older schemas)
      List<dynamic> data;
      try {
        data = await Supabase.instance.client
            .from('profiles')
            .select('id, name, full_name, email, phone, role, selected_branch, is_verified, is_active, is_deleted, deleted_at, deleted_by, can_verify_users, verified_at, created_at, avatar_url')
            .order('created_at', ascending: false);
      } catch (_) {
        try {
          data = await Supabase.instance.client
              .from('profiles')
              .select('id, name, full_name, email, phone, role, selected_branch, is_verified, is_active, can_verify_users, verified_at, created_at, avatar_url')
              .order('created_at', ascending: false);
        } catch (_) {
          data = await Supabase.instance.client
              .from('profiles')
              .select('id, name, full_name, email, phone, role, selected_branch, is_verified, is_active, can_verify_users, verified_at, created_at')
              .order('created_at', ascending: false);
        }
      }

      if (mounted) {
        setState(() {
          _users = List<Map<String, dynamic>>.from(data);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[UserManagement] Error loading users: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadActivityLogs() async {
    setState(() => _isLoadingLogs = true);
    try {
      var query = Supabase.instance.client
          .from('activity_logs')
          .select('*');

      if (_selectedLogTypeFilter != 'ALL') {
        query = query.eq('action_type', _selectedLogTypeFilter);
      }

      final logs = await query
          .order('created_at', ascending: false)
          .limit(60);
      if (mounted) {
        setState(() {
          _activityLogs = List<Map<String, dynamic>>.from(logs);
          _isLoadingLogs = false;
        });
      }
    } catch (e) {
      debugPrint('[UserManagement] Error loading activity logs: $e');
      if (mounted) setState(() => _isLoadingLogs = false);
    }
  }

  // ─── ACTION HANDLERS ─────────────────────────────────────────────

  Future<void> _verifyUser({
    required String userId,
    required String role,
    required String branch,
    required bool canVerify,
  }) async {
    try {
      final currentUserId = widget.authService.currentUser?.id;
      final currentUserName = widget.authService.currentUser?.name ?? 'Admin';

      await Supabase.instance.client.from('profiles').update({
        'is_verified': true,
        'is_active': true,
        'role': role.toLowerCase(),
        'selected_branch': branch,
        'can_verify_users': canVerify,
        'verified_by': currentUserId,
        'verified_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      // Also sync to public.users if present
      try {
        await Supabase.instance.client.from('users').update({
          'is_verified': true,
          'is_active': true,
          'role': RoleStyle.format(role),
          'selected_branch': branch,
          'can_verify_users': canVerify,
          'verified_by': currentUserId,
          'verified_at': DateTime.now().toIso8601String(),
        }).eq('id', userId);
      } catch (_) {}

      // Log verification activity
      try {
        await Supabase.instance.client.from('activity_logs').insert({
          'user_id': currentUserId,
          'user_name': currentUserName,
          'user_role': widget.authService.currentUser?.role,
          'branch_name': branch,
          'action_type': 'USER_VERIFIED',
          'description': '$currentUserName verified staff member as ${RoleStyle.format(role)} assigned to $branch.',
        });
      } catch (_) {}

      if (!mounted) return;
      _showSuccessSnack('User verified & access granted successfully');
      _loadUsers();
    } catch (e) {
      debugPrint('[UserManagement] Error verifying user: $e');
      if (!mounted) return;
      _showErrorSnack('Failed to verify user: $e');
    }
  }

  Future<void> _toggleUserActiveStatus(Map<String, dynamic> user) async {
    final bool currentStatus = user['is_active'] as bool? ?? true;
    final bool newStatus = !currentStatus;
    final String userId = user['id'];
    final String userName = user['name'] ?? user['email'] ?? 'User';

    try {
      await Supabase.instance.client.from('profiles').update({
        'is_active': newStatus,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      try {
        await Supabase.instance.client.from('users').update({
          'is_active': newStatus,
        }).eq('id', userId);
      } catch (_) {}

      // Log suspension activity
      final currentUserName = widget.authService.currentUser?.name ?? 'Admin';
      try {
        await Supabase.instance.client.from('activity_logs').insert({
          'user_id': widget.authService.currentUser?.id,
          'user_name': currentUserName,
          'user_role': widget.authService.currentUser?.role,
          'action_type': newStatus ? 'USER_ACTIVATED' : 'USER_SUSPENDED',
          'description': '$currentUserName ${newStatus ? 're-activated' : 'suspended'} account for $userName.',
        });
      } catch (_) {}

      if (!mounted) return;
      _showSuccessSnack(newStatus
          ? '$userName has been re-activated'
          : '$userName suspended (Branch access frozen)');
      _loadUsers();
    } catch (e) {
      if (!mounted) return;
      _showErrorSnack('Failed to update status: $e');
    }
  }

  Future<void> _updateUserAssignment({
    required String userId,
    required String role,
    required String branch,
    required bool canVerify,
  }) async {
    try {
      await Supabase.instance.client.from('profiles').update({
        'role': role.toLowerCase(),
        'selected_branch': branch,
        'can_verify_users': canVerify,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      try {
        await Supabase.instance.client.from('users').update({
          'role': RoleStyle.format(role),
          'selected_branch': branch,
          'can_verify_users': canVerify,
        }).eq('id', userId);
      } catch (_) {}

      if (!mounted) return;
      _showSuccessSnack('Staff profile & branch assignment updated');
      _loadUsers();
    } catch (e) {
      if (!mounted) return;
      _showErrorSnack('Failed to update assignment: $e');
    }
  }

  Future<void> _rejectUser(String userId, String userName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Reject User Registration?',
            style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
        content: Text(
          'Are you sure you want to reject and remove registration for $userName? They will not be able to log in.',
          style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reject & Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client.from('profiles').delete().eq('id', userId);
      try {
        await Supabase.instance.client.from('users').delete().eq('id', userId);
      } catch (_) {}

      if (!mounted) return;
      _showSuccessSnack('Registration request rejected');
      _loadUsers();
    } catch (e) {
      if (!mounted) return;
      _showErrorSnack('Failed to remove registration: $e');
    }
  }

  Future<void> _deleteUser(Map<String, dynamic> user) async {
    final userId = user['id']?.toString() ?? '';
    if (userId.isEmpty) return;
    final userName =
        (user['name'] ?? user['full_name'] ?? user['email'] ?? 'User')
            .toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Delete User Account?',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Remove $userName from active staff and block their login access?\n\n'
          'No historical data will be deleted — all sales records, purchases, '
          'stock movements, and audit logs linked to this user will remain preserved.',
          style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete User'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      if (widget.deleteUserHandler != null) {
        await widget.deleteUserHandler!(userId);
      } else {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final currentUserId = widget.authService.currentUser?.id;
        final currentUserName =
            widget.authService.currentUser?.name ?? 'Admin';

        await Supabase.instance.client.from('profiles').update({
          'is_deleted': true,
          'is_active': false,
          'deleted_at': nowIso,
          'deleted_by': currentUserId,
          'updated_at': nowIso,
        }).eq('id', userId);

        try {
          await Supabase.instance.client.from('users').update({
            'is_deleted': true,
            'is_active': false,
            'deleted_at': nowIso,
            'deleted_by': currentUserId,
          }).eq('id', userId);
        } catch (_) {}

        try {
          await Supabase.instance.client.from('activity_logs').insert({
            'user_id': currentUserId,
            'user_name': currentUserName,
            'user_role': widget.authService.currentUser?.role,
            'branch_name': user['selected_branch']?.toString(),
            'action_type': 'USER_DELETED',
            'description':
                '$currentUserName deleted user account for $userName. All sales & historical records preserved.',
          });
        } catch (_) {}
      }

      if (!mounted) return;
      _showSuccessSnack('$userName removed. All sales & activity records preserved.');
      _loadUsers();
    } catch (e) {
      if (!mounted) return;
      _showErrorSnack('Failed to delete user: $e');
    }
  }

  Future<void> _restoreUser(Map<String, dynamic> user) async {
    final userId = user['id']?.toString() ?? '';
    if (userId.isEmpty) return;
    final userName =
        (user['name'] ?? user['full_name'] ?? user['email'] ?? 'User')
            .toString();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Restore User Account?',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Restore $userName back to active staff and re-enable login access?',
          style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore User'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      if (widget.restoreUserHandler != null) {
        await widget.restoreUserHandler!(userId);
      } else {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final currentUserId = widget.authService.currentUser?.id;
        final currentUserName =
            widget.authService.currentUser?.name ?? 'Admin';

        await Supabase.instance.client.from('profiles').update({
          'is_deleted': false,
          'is_active': true,
          'deleted_at': null,
          'deleted_by': null,
          'updated_at': nowIso,
        }).eq('id', userId);

        try {
          await Supabase.instance.client.from('users').update({
            'is_deleted': false,
            'is_active': true,
            'deleted_at': null,
            'deleted_by': null,
          }).eq('id', userId);
        } catch (_) {}

        try {
          await Supabase.instance.client.from('activity_logs').insert({
            'user_id': currentUserId,
            'user_name': currentUserName,
            'user_role': widget.authService.currentUser?.role,
            'branch_name': user['selected_branch']?.toString(),
            'action_type': 'USER_RESTORED',
            'description':
                '$currentUserName restored user account for $userName.',
          });
        } catch (_) {}
      }

      if (!mounted) return;
      _showSuccessSnack('$userName restored to active staff');
      _loadUsers();
    } catch (e) {
      if (!mounted) return;
      _showErrorSnack('Failed to restore user: $e');
    }
  }

  void _showSuccessSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
        backgroundColor: const Color(0xFF0F766E), // Teal 700
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showErrorSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600)),
        backgroundColor: AppTheme.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ─── MAIN BUILD ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final pendingUsers = _users
        .where((u) => u['is_verified'] != true && u['is_deleted'] != true)
        .toList();
    final isAuthorizedToVerify = widget.authService.currentUser?.canVerifyStaff ?? false;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
          onPressed: () => context.pop(),
        ),
        title: Column(
          children: [
            Text(
              'USER MANAGEMENT & ACCESS',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: AppTheme.primary,
                letterSpacing: 1.5,
              ),
            ),
            Text(
              'Staff Directory • Permissions • Audit Trail',
              style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Directory',
            onPressed: () {
              _loadUsers();
              if (_tabController.index == 2) _loadActivityLogs();
            },
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Colors.white,
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.secondary,
              indicatorWeight: 3,
              labelColor: AppTheme.primary,
              unselectedLabelColor: AppTheme.outline,
              labelStyle: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700),
              tabs: [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Flexible(
                        child: Text(
                          'Staff Directory',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (pendingUsers.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.secondary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${pendingUsers.length}',
                            style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Tab(text: 'Roles & Permissions'),
                const Tab(text: 'Activity & Audit'),
              ],
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildStaffDirectoryTab(pendingUsers, isAuthorizedToVerify),
                _buildRolesPermissionsTab(),
                _buildActivityLogsTab(),
              ],
            ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // TAB 1: STAFF DIRECTORY
  // ═════════════════════════════════════════════════════════════════

  Widget _buildStaffDirectoryTab(List<Map<String, dynamic>> pendingUsers, bool canVerify) {
    final query = _searchController.text.trim().toLowerCase();
    final bool viewingDeleted = _selectedStatusFilter == 'Deleted';
    final activeAndVerified = _users.where((u) {
      final isDeleted = u['is_deleted'] as bool? ?? false;
      if (viewingDeleted) {
        if (!isDeleted) return false;
      } else {
        if (isDeleted || u['is_verified'] != true) return false;
      }

      // Search query
      if (query.isNotEmpty) {
        final name = (u['name'] ?? u['full_name'] ?? '').toString().toLowerCase();
        final email = (u['email'] ?? '').toString().toLowerCase();
        final phone = (u['phone'] ?? '').toString().toLowerCase();
        if (!name.contains(query) && !email.contains(query) && !phone.contains(query)) {
          return false;
        }
      }

      // Role filter
      if (_selectedRoleFilter != 'All Roles') {
        final role = (u['role'] ?? '').toString().toLowerCase();
        if (role != _selectedRoleFilter.toLowerCase()) return false;
      }

      // Status filter
      if (_selectedStatusFilter != 'All Status' && !viewingDeleted) {
        final isActive = u['is_active'] as bool? ?? true;
        if (_selectedStatusFilter == 'Active' && !isActive) return false;
        if (_selectedStatusFilter == 'Suspended' && isActive) return false;
      }

      // Branch filter
      if (_selectedBranchFilter != 'All Branches') {
        final b = u['selected_branch']?.toString() ?? '';
        if (b != _selectedBranchFilter) return false;
      }

      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadUsers,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        children: [
          // ── Pending Approvals Section ──
          if (pendingUsers.isNotEmpty) ...[
            _buildPendingApprovalBanner(pendingUsers, canVerify),
            const SizedBox(height: 24),
          ],

          // ── Filter & Search Controls ──
          _buildFilterBar(),
          const SizedBox(height: 18),

          // ── Directory Counter Header ──
          Row(
            children: [
              Expanded(
                child: Text(
                  viewingDeleted
                      ? 'DELETED / ARCHIVED PERSONNEL (${activeAndVerified.length})'
                      : 'ACTIVE STORE PERSONNEL (${activeAndVerified.length})',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.onSurfaceVariant,
                    letterSpacing: 1.0,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (pendingUsers.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 12, color: Color(0xFF15803D)),
                      const SizedBox(width: 4),
                      Text(
                        'All Staff Verified',
                        style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFF15803D)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // ── Staff Cards List ──
          if (activeAndVerified.isEmpty)
            Container(
              padding: const EdgeInsets.all(40),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: Column(
                children: [
                  const Icon(Icons.person_search_outlined, size: 48, color: AppTheme.outline),
                  const SizedBox(height: 12),
                  Text('No personnel matching filters',
                      style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('Try clearing the search query or role/branch filters.',
                      style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline)),
                ],
              ),
            )
          else
            ...activeAndVerified.map((user) => _buildStaffUserCard(user)),
        ],
      ),
    );
  }

  Widget _buildPendingApprovalBanner(List<Map<String, dynamic>> pendingUsers, bool canVerify) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB), // Amber 50
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFFDE68A), width: 1.5), // Amber 200
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDE68A),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.shield_outlined, color: Color(0xFF92400E), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${pendingUsers.length} Staff Member${pendingUsers.length > 1 ? 's' : ''} Awaiting Verification',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF92400E),
                      ),
                    ),
                    Text(
                      canVerify
                          ? 'Review credentials, assign designated branch and role to grant login access.'
                          : 'Awaiting verification by the Store Owner or an authorized Manager.',
                      style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFFB45309)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFFDE68A)),
          const SizedBox(height: 12),
          ...pendingUsers.map((u) => _buildPendingUserTile(u, canVerify)),
        ],
      ),
    );
  }

  Widget _buildPendingUserTile(Map<String, dynamic> user, bool canVerify) {
    final name = user['name'] ?? user['full_name'] ?? 'New Staff';
    final email = user['email'] ?? 'No email';
    final registeredAt = _formatTimestamp(user['created_at']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFFEF3C7),
            child: Text(
              (name.isNotEmpty ? name[0] : 'U').toUpperCase(),
              style: GoogleFonts.outfit(fontWeight: FontWeight.w800, color: const Color(0xFF92400E)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w700)),
                Text(email, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline)),
                Text('Registered: $registeredAt',
                    style: GoogleFonts.inter(fontSize: 10, color: AppTheme.outline)),
              ],
            ),
          ),
          if (canVerify)
            ElevatedButton.icon(
              icon: const Icon(Icons.verified_user_rounded, size: 14),
              label: const Text('Verify Access'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F766E), // Teal 700
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
              onPressed: () => _openVerificationModal(user),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Pending Review',
                style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700, color: const Color(0xFFB45309)),
              ),
            ),
          const SizedBox(width: 6),
          if (canVerify)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18, color: AppTheme.error),
              tooltip: 'Reject Registration',
              onPressed: () => _rejectUser(user['id'], name),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search staff by name, email, or phone...',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppTheme.outlineVariant),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // Role Filter
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedRoleFilter,
                  isExpanded: true,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: ['All Roles', 'Owner', 'Manager', 'Cashier', 'Inventory Clerk', 'Staff']
                      .map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedRoleFilter = val);
                  },
                ),
              ),
              const SizedBox(width: 8),

              // Status Filter
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedStatusFilter,
                  isExpanded: true,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: ['All Status', 'Active', 'Suspended', 'Deleted']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedStatusFilter = val);
                  },
                ),
              ),
              const SizedBox(width: 8),

              // Branch Filter
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedBranchFilter,
                  isExpanded: true,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: [
                    'All Branches',
                    ..._branches.map((b) => b['name']?.toString() ?? 'Branch').toSet(),
                  ].map((b) => DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedBranchFilter = val);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openUserProfile(Map<String, dynamic> user) {
    final userId = user['id']?.toString();
    if (userId == null || userId.isEmpty) return;
    context.push('/profile/$userId', extra: user).then((_) {
      if (mounted) _loadUsers();
    });
  }

  Widget _buildStaffUserCard(Map<String, dynamic> user) {
    final name = user['name'] ?? user['full_name'] ?? 'Staff Member';
    final email = user['email'] ?? 'No email';
    final phone = user['phone'] ?? '';
    final role = user['role']?.toString().toLowerCase() ?? 'staff';
    final branch = user['selected_branch']?.toString() ?? 'Unassigned';
    final isActive = user['is_active'] as bool? ?? true;
    final isDeleted = user['is_deleted'] as bool? ?? false;
    final deletedAt = _formatTimestamp(user['deleted_at']);
    final canVerify = user['can_verify_users'] as bool? ?? false;
    final currentUser = widget.authService.currentUser;
    final isMe = user['id'] == currentUser?.id;
    final isOwnerRole = role == 'owner';
    final canManageThisUser = currentUser?.isOwner == true && !isMe && !isDeleted;
    final canDeleteOrRestore =
        !isMe &&
        ((currentUser?.isOwner == true) ||
            ((currentUser?.canVerifyStaff == true) && !isOwnerRole));
    final canViewProfile = isMe || (currentUser?.isOwner == true);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (isDeleted || !isActive)
              ? const Color(0xFFFCA5A5)
              : AppTheme.outlineVariant,
          width: (isDeleted || !isActive) ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: canViewProfile ? () => _openUserProfile(user) : null,
                  child: Row(
                    children: [
                      UserAvatar(
                        avatarUrl: user['avatar_url']?.toString(),
                        name: name.toString(),
                        role: role,
                        radius: 20,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name,
                                    style: GoogleFonts.outfit(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (isMe) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text('You', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(email, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline)),
                            if (phone.isNotEmpty)
                              Text('📞 $phone', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
                            if (isDeleted && deletedAt.isNotEmpty)
                              Text(
                                'Deleted: $deletedAt',
                                style: GoogleFonts.inter(
                                  fontSize: 11,
                                  color: AppTheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Status Badge / Switch
              if (isDeleted)
                _buildStatusChip(false, labelOverride: 'DELETED')
              else if (!isMe && canManageThisUser)
                Switch.adaptive(
                  value: isActive,
                  activeTrackColor: const Color(0xFF0F766E),
                  activeThumbColor: Colors.white,
                  inactiveThumbColor: AppTheme.error,
                  onChanged: (val) => _toggleUserActiveStatus(user),
                )
              else
                _buildStatusChip(isActive),
            ],
          ),

          const SizedBox(height: 12),
          const Divider(height: 1, color: AppTheme.outlineVariant),
          const SizedBox(height: 10),

          // Role, Branch & Verification Authority Chips + Action Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              UserRoleBadge(role: role),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.store_mall_directory_outlined, size: 12, color: AppTheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      isDeleted
                          ? '$branch (Archived)'
                          : (isActive ? branch : '$branch (Frozen)'),
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: (isDeleted || !isActive)
                            ? AppTheme.error
                            : AppTheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              if (canVerify && !isOwnerRole)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.verified_user_rounded, size: 11, color: Color(0xFF15803D)),
                      const SizedBox(width: 4),
                      Text(
                        'Can Verify Staff',
                        style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: const Color(0xFF15803D)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (canViewProfile || canManageThisUser || canDeleteOrRestore) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canViewProfile)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.person_outline_rounded, size: 14),
                      label: Text(isMe ? 'My Profile' : 'Profile'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        side: const BorderSide(color: AppTheme.outlineVariant),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _openUserProfile(user),
                    ),
                  if (canManageThisUser)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 14),
                      label: const Text('Role & Branch'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.secondary,
                        side: BorderSide(color: AppTheme.secondary.withValues(alpha: 0.4)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _openEditAssignmentModal(user),
                    ),
                  if (!isDeleted && canDeleteOrRestore)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.delete_outline_rounded, size: 14),
                      label: const Text('Delete'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.error,
                        side: BorderSide(color: AppTheme.error.withValues(alpha: 0.45)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _deleteUser(user),
                    ),
                  if (isDeleted && canDeleteOrRestore)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.restore_rounded, size: 14),
                      label: const Text('Restore'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F766E),
                        side: const BorderSide(color: Color(0xFF0F766E)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _restoreUser(user),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // TAB 2: ROLES & PERMISSIONS MATRIX
  // ═════════════════════════════════════════════════════════════════

  Widget _buildRolesPermissionsTab() {
    final permissions = [
      {
        'module': 'POS Billing & Sales Terminal',
        'owner': true,
        'manager': true,
        'cashier': true,
        'clerk': false,
        'desc': 'Create sales invoices, scan barcodes, tender cash/UPI, print receipts.',
      },
      {
        'module': 'Price & Rate Overrides',
        'owner': true,
        'manager': true,
        'cashier': false,
        'clerk': false,
        'desc': 'Adjust unit selling prices or apply manager-level invoice discounts.',
      },
      {
        'module': 'Inter-Branch Stock Transfers',
        'owner': true,
        'manager': true,
        'cashier': false,
        'clerk': true,
        'desc': 'Transfer items between Main Store and Warehouse branches.',
      },
      {
        'module': 'Purchase Bills & Vendor Inward',
        'owner': true,
        'manager': true,
        'cashier': false,
        'clerk': true,
        'desc': 'Upload purchase invoices, verify OCR extractions, and stock in products.',
      },
      {
        'module': 'Inventory Level Corrections',
        'owner': true,
        'manager': true,
        'cashier': false,
        'clerk': true,
        'desc': 'Record physical stock adjustments, damaged items, and shrinkage.',
      },
      {
        'module': 'Sales Analytics & Profit Reports',
        'owner': true,
        'manager': true,
        'cashier': false,
        'clerk': false,
        'desc': 'View revenue projections, profit margins, and performance charts.',
      },
      {
        'module': 'Branch Outlet Configuration',
        'owner': true,
        'manager': false,
        'cashier': false,
        'clerk': false,
        'desc': 'Add, edit, or rename store outlets and warehouse locations.',
      },
      {
        'module': 'Staff Verification & Onboarding',
        'owner': true,
        'manager': 'Authorized Only',
        'cashier': false,
        'clerk': false,
        'desc': 'Approve new staff signups, assign branches, and toggle accounts.',
      },
    ];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Overview Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Role-Based Access Control (RBAC)',
                  style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.primary)),
              const SizedBox(height: 4),
              Text(
                'Staff members are strictly locked to their assigned branch. Only Store Owners & authorized Managers can access multiple branches or approve new accounts.',
                style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Matrix Header & Rows
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(AppTheme.surfaceContainerLow),
              headingTextStyle: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.onSurfaceVariant),
              dataTextStyle: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurface),
              columns: const [
                DataColumn(label: Text('CAPABILITY / MODULE')),
                DataColumn(label: Text('OWNER')),
                DataColumn(label: Text('STORE MANAGER')),
                DataColumn(label: Text('CASHIER')),
                DataColumn(label: Text('INVENTORY CLERK')),
              ],
              rows: permissions.map((p) {
                return DataRow(
                  cells: [
                    DataCell(
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(p['module'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(p['desc'] as String, style: const TextStyle(fontSize: 10, color: AppTheme.outline)),
                          ],
                        ),
                      ),
                    ),
                    DataCell(_buildCheckCell(p['owner'])),
                    DataCell(_buildCheckCell(p['manager'])),
                    DataCell(_buildCheckCell(p['cashier'])),
                    DataCell(_buildCheckCell(p['clerk'])),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCheckCell(dynamic val) {
    if (val == true) {
      return const Icon(Icons.check_circle_rounded, color: Color(0xFF15803D), size: 18);
    } else if (val == false) {
      return const Icon(Icons.remove_circle_outline_rounded, color: AppTheme.outline, size: 16);
    } else {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          val.toString(),
          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
        ),
      );
    }
  }

  // ═════════════════════════════════════════════════════════════════
  // TAB 3: ACTIVITY & AUDIT LOGS
  // ═════════════════════════════════════════════════════════════════

  Widget _buildActivityLogsTab() {
    if (_isLoadingLogs) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    }

    return RefreshIndicator(
      onRefresh: _loadActivityLogs,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildLogFilterChip('ALL', 'All Events'),
                _buildLogFilterChip('USER_VERIFIED', 'Approvals'),
                _buildLogFilterChip('USER_SUSPENDED', 'Suspensions'),
                _buildLogFilterChip('USER_DELETED', 'Deletions'),
                _buildLogFilterChip('USER_RESTORED', 'Restorations'),
                _buildLogFilterChip('PURCHASE_EDITED', 'Bill Edits'),
                _buildLogFilterChip('LOGIN', 'Logins'),
                _buildLogFilterChip('USER_REGISTERED', 'Signups'),
              ],
            ),
          ),
          const SizedBox(height: 16),

          if (_activityLogs.isEmpty)
            Container(
              padding: const EdgeInsets.all(40),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: Column(
                children: [
                  const Icon(Icons.history_toggle_off_rounded, size: 48, color: AppTheme.outline),
                  const SizedBox(height: 12),
                  Text('No activity records recorded yet',
                      style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('Staff logins, approvals, and access modifications will be logged here.',
                      style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline)),
                ],
              ),
            )
          else
            ..._activityLogs.map((log) => _buildActivityLogTile(log)),
        ],
      ),
    );
  }

  Widget _buildLogFilterChip(String type, String label) {
    final isSelected = _selectedLogTypeFilter == type;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: isSelected,
        label: Text(label),
        labelStyle: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? Colors.white : AppTheme.primary,
        ),
        backgroundColor: Colors.white,
        selectedColor: AppTheme.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: isSelected ? AppTheme.primary : AppTheme.outlineVariant),
        ),
        onSelected: (val) {
          setState(() => _selectedLogTypeFilter = type);
          _loadActivityLogs();
        },
      ),
    );
  }

  Widget _buildActivityLogTile(Map<String, dynamic> log) {
    final action = log['action_type']?.toString() ?? 'EVENT';
    final desc = log['description']?.toString() ?? '';
    final userName = log['user_name']?.toString() ?? 'System';
    final branch = log['branch_name']?.toString() ?? '';
    final timeStr = _formatTimestamp(log['created_at']);

    Color chipBg = const Color(0xFFF1F5F9);
    Color chipFg = const Color(0xFF475569);

    if (action.contains('VERIFIED') ||
        action.contains('ACTIVATED') ||
        action.contains('RESTORED')) {
      chipBg = const Color(0xFFDCFCE7);
      chipFg = const Color(0xFF15803D);
    } else if (action.contains('SUSPENDED') || action.contains('DELETE')) {
      chipBg = const Color(0xFFFEE2E2);
      chipFg = const Color(0xFFB91C1C);
    } else if (action.contains('LOGIN')) {
      chipBg = const Color(0xFFCCFBF1);
      chipFg = const Color(0xFF0F766E);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: chipBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              action.replaceAll('_', ' '),
              style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w800, color: chipFg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(desc, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.primary)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('By $userName', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
                    if (branch.isNotEmpty) ...[
                      const Text(' • ', style: TextStyle(color: AppTheme.outline)),
                      Text(branch, style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
                    ],
                    const Spacer(),
                    Text(timeStr, style: GoogleFonts.inter(fontSize: 10, color: AppTheme.outline)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // MODALS: VERIFICATION & EDIT ASSIGNMENT
  // ═════════════════════════════════════════════════════════════════

  void _openVerificationModal(Map<String, dynamic> user) {
    String selectedRole = 'cashier';
    String selectedBranch = _branches.isNotEmpty ? _branches.first['name'] : 'Main Store';
    bool canVerifyOthers = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_user_outlined, color: Color(0xFF0F766E), size: 24),
                  const SizedBox(width: 10),
                  Text('Verify & Grant Access',
                      style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Assign the role and dedicated store outlet for ${user['name'] ?? user['email']}.',
                style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline),
              ),
              const SizedBox(height: 20),

              // Role Dropdown
              Text('SELECT ROLE',
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: selectedRole,
                decoration: InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                items: [
                  const DropdownMenuItem(value: 'cashier', child: Text('Cashier / Billing Staff')),
                  const DropdownMenuItem(value: 'inventory_clerk', child: Text('Inventory Clerk')),
                  const DropdownMenuItem(value: 'manager', child: Text('Store Manager')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedRole = val);
                },
              ),
              const SizedBox(height: 16),

              // Branch Dropdown
              Text('ASSIGN BRANCH OUTLET',
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: selectedBranch,
                decoration: InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                items: _branches
                    .map((b) => DropdownMenuItem<String>(
                          value: b['name']?.toString() ?? 'Branch',
                          child: Text(b['name']?.toString() ?? 'Branch'),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedBranch = val);
                },
              ),
              const SizedBox(height: 16),

              // If Manager: Option to allow them to verify other staff
              if (selectedRole == 'manager' && widget.authService.currentUser?.isOwner == true) ...[
                CheckboxListTile(
                  value: canVerifyOthers,
                  activeColor: const Color(0xFF0F766E),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Grant User Verification Privilege',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    'Allows this manager to verify and assign other staff members.',
                    style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline),
                  ),
                  onChanged: (val) => setModalState(() => canVerifyOthers = val ?? false),
                ),
                const SizedBox(height: 12),
              ],

              // Confirmation button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E), // Teal 700
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _verifyUser(
                      userId: user['id'],
                      role: selectedRole,
                      branch: selectedBranch,
                      canVerify: canVerifyOthers,
                    );
                  },
                  child: Text('Confirm & Authorize Account',
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openEditAssignmentModal(Map<String, dynamic> user) {
    String selectedRole = user['role']?.toString().toLowerCase() ?? 'cashier';
    if (!['cashier', 'inventory_clerk', 'manager'].contains(selectedRole)) {
      selectedRole = 'cashier';
    }
    String selectedBranch = user['selected_branch']?.toString() ?? (_branches.isNotEmpty ? _branches.first['name'] : 'Main Store');
    bool canVerifyOthers = user['can_verify_users'] as bool? ?? false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Edit Staff Assignment',
                  style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w800)),
              Text(user['name'] ?? user['email'] ?? 'User',
                  style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline)),
              const SizedBox(height: 20),

              Text('ROLE',
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: selectedRole,
                decoration: InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                items: [
                  const DropdownMenuItem(value: 'cashier', child: Text('Cashier / Billing Staff')),
                  const DropdownMenuItem(value: 'inventory_clerk', child: Text('Inventory Clerk')),
                  const DropdownMenuItem(value: 'manager', child: Text('Store Manager')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedRole = val);
                },
              ),
              const SizedBox(height: 16),

              Text('ASSIGNED BRANCH OUTLET',
                  style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: selectedBranch,
                decoration: InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                items: _branches
                    .map((b) => DropdownMenuItem<String>(
                          value: b['name']?.toString() ?? 'Branch',
                          child: Text(b['name']?.toString() ?? 'Branch'),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => selectedBranch = val);
                },
              ),
              const SizedBox(height: 16),

              if (selectedRole == 'manager' && widget.authService.currentUser?.isOwner == true) ...[
                CheckboxListTile(
                  value: canVerifyOthers,
                  activeColor: const Color(0xFF0F766E),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Allow Manager to Verify Other Users',
                    style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  onChanged: (val) => setModalState(() => canVerifyOthers = val ?? false),
                ),
                const SizedBox(height: 12),
              ],

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _updateUserAssignment(
                      userId: user['id'],
                      role: selectedRole,
                      branch: selectedBranch,
                      canVerify: canVerifyOthers,
                    );
                  },
                  child: Text('Save Changes',
                      style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════════════════════════
  // HELPERS & BADGES
  // ═════════════════════════════════════════════════════════════════

  Widget _buildStatusChip(bool isActive, {String? labelOverride}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isActive ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5),
        ),
      ),
      child: Text(
        labelOverride ?? (isActive ? 'ACTIVE' : 'SUSPENDED'),
        style: GoogleFonts.inter(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: isActive ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
        ),
      ),
    );
  }

  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return '';
    try {
      final dt = DateTime.parse(timestamp.toString()).toLocal();
      return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
    } catch (_) {
      return timestamp.toString();
    }
  }
}

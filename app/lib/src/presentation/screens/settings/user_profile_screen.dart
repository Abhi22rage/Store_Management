import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/presentation/common/image_cropper_dialog.dart';
import 'package:smart_store/src/presentation/common/role_badge.dart';
import 'package:smart_store/src/presentation/common/user_avatar.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class UserProfileScreen extends StatefulWidget {
  final AuthService authService;
  final String? userId;
  final Map<String, dynamic>? initialUser;

  const UserProfileScreen({
    super.key,
    required this.authService,
    this.userId,
    this.initialUser,
  });

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _profileFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;

  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  Map<String, dynamic>? _profileData;
  bool _isLoading = true;
  bool _isEditing = false;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;

  // Password visibility states
  bool _showStoredPasswordHint = false;
  bool _isChangePasswordExpanded = false;
  bool _isChangingPassword = false;
  bool _obscureCurrentPassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  String get _targetUserId =>
      widget.userId ?? widget.authService.currentUser?.id ?? '';

  bool get _isOwnProfile {
    final currentId = widget.authService.currentUser?.id;
    return currentId != null && _targetUserId == currentId;
  }

  bool get _canEditProfile {
    final currentUser = widget.authService.currentUser;
    if (currentUser == null) return false;
    return _isOwnProfile || currentUser.isOwner;
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _phoneController = TextEditingController();
    _emailController = TextEditingController();

    if (widget.initialUser != null) {
      _applyProfileData(widget.initialUser!);
      _isLoading = false;
    }
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _applyProfileData(Map<String, dynamic> data) {
    _profileData = data;
    final resolvedName =
        (data['full_name']?.toString().trim().isNotEmpty == true
                ? data['full_name']
                : data['name'])
            ?.toString() ??
        '';
    _nameController.text = resolvedName;
    _phoneController.text = data['phone']?.toString() ?? '';
    _emailController.text = data['email']?.toString() ?? '';
  }

  Future<void> _loadProfile() async {
    if (_targetUserId.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    if (_profileData == null) {
      setState(() => _isLoading = true);
    }

    final data = await widget.authService.fetchUserProfile(_targetUserId);
    if (!mounted) return;

    setState(() {
      if (data != null) {
        _applyProfileData(data);
      }
      _isLoading = false;
    });
  }

  Future<void> _saveProfileChanges() async {
    if (!_profileFormKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final result = await widget.authService.updateUserProfile(
      userId: _targetUserId,
      name: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      email: _emailController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (result.error == null) {
      await _loadProfile();
      if (!mounted) return;
      setState(() => _isEditing = false);

      final message = result.emailConfirmationPending
          ? 'Profile updated! Please confirm the verification link sent to your new email.'
          : 'Profile updated successfully!';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFF0F766E),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update profile: ${result.error}'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  Future<void> _handleChangePassword() async {
    if (!_passwordFormKey.currentState!.validate()) return;

    setState(() => _isChangingPassword = true);
    final error = await widget.authService.changeOwnPassword(
      currentPassword: _currentPasswordController.text,
      newPassword: _newPasswordController.text,
    );

    if (!mounted) return;
    setState(() => _isChangingPassword = false);

    if (error == null) {
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      setState(() {
        _isChangePasswordExpanded = false;
        _obscureCurrentPassword = true;
        _obscureNewPassword = true;
        _obscureConfirmPassword = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password updated successfully!'),
          backgroundColor: Color(0xFF0F766E),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  Future<void> _showPhotoOptionsSheet() async {
    if (!_canEditProfile || _isUploadingPhoto) return;
    final currentAvatar = _profileData?['avatar_url']?.toString().trim() ?? '';
    final hasPhoto = currentAvatar.isNotEmpty;

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Text(
                  hasPhoto ? 'Update Profile Photo' : 'Add Profile Photo',
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.camera_alt_outlined, color: AppTheme.primary),
                ),
                title: Text(
                  'Take Photo',
                  style: GoogleFonts.manrope(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Capture a new photo with your camera',
                  style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline),
                ),
                onTap: () => Navigator.pop(ctx, 'camera'),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.photo_library_outlined, color: AppTheme.primary),
                ),
                title: Text(
                  'Choose from Gallery',
                  style: GoogleFonts.manrope(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Select an existing photo from your device',
                  style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline),
                ),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              if (hasPhoto) ...[
                const Divider(height: 12, color: AppTheme.outlineVariant),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.delete_outline_rounded, color: AppTheme.error),
                  ),
                  title: Text(
                    'Remove Current Photo',
                    style: GoogleFonts.manrope(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.error,
                    ),
                  ),
                  onTap: () => Navigator.pop(ctx, 'remove'),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (action == 'camera') {
      await _pickAndUploadPhoto(ImageSource.camera);
    } else if (action == 'gallery') {
      await _pickAndUploadPhoto(ImageSource.gallery);
    } else if (action == 'remove') {
      await _removePhoto();
    }
  }

  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;

      final cropped = await ImageCropperDialog.cropImage(context, picked);
      if (cropped == null || !mounted) return;

      setState(() => _isUploadingPhoto = true);
      final result = await widget.authService.uploadAndSaveProfilePhoto(
        userId: _targetUserId,
        imageFile: cropped,
      );
      if (!mounted) return;
      setState(() => _isUploadingPhoto = false);

      if (result.error == null && result.avatarUrl != null) {
        setState(() {
          _profileData = {
            ...?_profileData,
            'avatar_url': result.avatarUrl,
          };
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile photo updated!'),
            backgroundColor: Color(0xFF0F766E),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update photo: ${result.error ?? "Upload failed"}'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to select photo: $e'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  Future<void> _removePhoto() async {
    setState(() => _isUploadingPhoto = true);
    final error = await widget.authService.removeProfilePhoto(userId: _targetUserId);
    if (!mounted) return;
    setState(() => _isUploadingPhoto = false);

    if (error == null) {
      setState(() {
        _profileData = {
          ...?_profileData,
          'avatar_url': null,
        };
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile photo removed.'),
          backgroundColor: AppTheme.primary,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not remove photo: $error'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _profileData ?? {};
    final displayName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : (data['email']?.toString().split('@').first ?? 'User');
    final email = _emailController.text.trim().isNotEmpty
        ? _emailController.text.trim()
        : 'No email assigned';
    final role = (data['role']?.toString() ?? 'staff').toLowerCase();
    final branch = data['selected_branch']?.toString().trim();
    final assignedBranch =
        (branch != null && branch.isNotEmpty) ? branch : 'Unassigned';
    final isVerified =
        role == 'owner' || (data['is_verified'] as bool? ?? false);
    final isActive = role == 'owner' || (data['is_active'] as bool? ?? true);
    final canVerifyUsers =
        role == 'owner' || (data['can_verify_users'] as bool? ?? false);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
          tooltip: 'Back',
          onPressed: () => context.pop(),
        ),
        title: Text(
          _isOwnProfile ? 'MY PROFILE' : 'USER PROFILE',
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: AppTheme.primary,
            letterSpacing: 2.0,
          ),
        ),
        actions: [
          if (_canEditProfile && !_isLoading)
            IconButton(
              icon: Icon(
                _isEditing ? Icons.close_rounded : Icons.edit_outlined,
                color: AppTheme.primary,
              ),
              tooltip: _isEditing ? 'Cancel Editing' : 'Edit Profile',
              onPressed: () {
                setState(() {
                  if (_isEditing && _profileData != null) {
                    _applyProfileData(_profileData!);
                  }
                  _isEditing = !_isEditing;
                });
              },
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primary),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: RefreshIndicator(
                  onRefresh: _loadProfile,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildProfileHeaderCard(
                          displayName: displayName,
                          email: email,
                          role: role,
                          assignedBranch: assignedBranch,
                          isVerified: isVerified,
                          isActive: isActive,
                          canVerifyUsers: canVerifyUsers,
                          avatarUrl: data['avatar_url']?.toString(),
                        ),
                        const SizedBox(height: 20),

                        _buildPersonalDetailsCard(),

                        if (_isOwnProfile) ...[
                          const SizedBox(height: 20),
                          _buildPasswordSecurityCard(),
                          const SizedBox(height: 28),
                          _buildSignOutButton(),
                        ],
                        const SizedBox(height: 36),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildProfileHeaderCard({
    required String displayName,
    required String email,
    required String role,
    required String assignedBranch,
    required bool isVerified,
    required bool isActive,
    required bool canVerifyUsers,
    String? avatarUrl,
  }) {
    final hasPhoto = avatarUrl != null && avatarUrl.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppTheme.outlineVariant.withValues(alpha: 0.8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Tooltip(
                message: _canEditProfile
                    ? (hasPhoto ? 'Change Profile Photo' : 'Add Profile Photo')
                    : displayName,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _canEditProfile ? _showPhotoOptionsSheet : null,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      UserAvatar(
                        avatarUrl: avatarUrl,
                        name: displayName,
                        role: role,
                        radius: 34,
                        borderColor: RoleStyle.foregroundColor(role).withValues(alpha: 0.35),
                        borderWidth: 2,
                      ),
                      if (_isUploadingPhoto)
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      if (_canEditProfile && !_isUploadingPhoto)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: AppTheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName,
                            style: GoogleFonts.outfit(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_isOwnProfile) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'YOU',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      email,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                    if (_canEditProfile) ...[
                      const SizedBox(height: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: _isUploadingPhoto ? null : _showPhotoOptionsSheet,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.add_a_photo_outlined,
                                size: 13,
                                color: AppTheme.secondary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                hasPhoto ? 'Change Photo' : 'Add Profile Photo',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_canEditProfile && !_isEditing)
                OutlinedButton.icon(
                  onPressed: () => setState(() => _isEditing = true),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primary,
                    side: const BorderSide(color: AppTheme.outlineVariant),
                    minimumSize: const Size(48, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppTheme.outlineVariant),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildBadge(
                label: RoleStyle.format(role).toUpperCase(),
                bgColor: RoleStyle.backgroundColor(role),
                fgColor: RoleStyle.foregroundColor(role),
                icon: Icons.badge_outlined,
              ),
              _buildBadge(
                label: assignedBranch,
                bgColor: AppTheme.surfaceContainerLow,
                fgColor: AppTheme.primary,
                icon: Icons.storefront_outlined,
              ),
              _buildBadge(
                label: isVerified ? 'VERIFIED' : 'PENDING VERIFICATION',
                bgColor: isVerified
                    ? const Color(0xFFDCFCE7)
                    : const Color(0xFFFEF3C7),
                fgColor: isVerified
                    ? const Color(0xFF15803D)
                    : const Color(0xFFB45309),
                icon: isVerified
                    ? Icons.verified_rounded
                    : Icons.hourglass_top_rounded,
              ),
              _buildBadge(
                label: isActive ? 'ACTIVE' : 'SUSPENDED',
                bgColor: isActive
                    ? const Color(0xFFE0F2FE)
                    : const Color(0xFFFEE2E2),
                fgColor: isActive
                    ? const Color(0xFF0369A1)
                    : const Color(0xFFB91C1C),
                icon: isActive
                    ? Icons.check_circle_outline_rounded
                    : Icons.block_rounded,
              ),
              if (canVerifyUsers && role != 'owner')
                _buildBadge(
                  label: 'CAN VERIFY STAFF',
                  bgColor: const Color(0xFFCCFBF1),
                  fgColor: const Color(0xFF0F766E),
                  icon: Icons.verified_user_outlined,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPersonalDetailsCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.outlineVariant.withValues(alpha: 0.8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Form(
        key: _profileFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 20,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Personal Details',
                    style: GoogleFonts.manrope(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                if (_isEditing)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.secondaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'EDITING',
                      style: GoogleFonts.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.onSecondaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _isEditing
                  ? 'Update Full Name, Phone Number, or Email below and save your changes.'
                  : 'Full Name, Phone Number, and Email address associated with this account.',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: AppTheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),

            if (_isEditing) ...[
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: _inputDecoration(
                  label: 'Full Name',
                  icon: Icons.badge_outlined,
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Full name is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s]')),
                  LengthLimitingTextInputFormatter(15),
                ],
                decoration: _inputDecoration(
                  label: 'Phone Number',
                  icon: Icons.phone_outlined,
                  hint: 'e.g. +91 9876543210',
                ),
                validator: (val) {
                  final digits = (val ?? '').replaceAll(RegExp(r'\D'), '');
                  if (val != null &&
                      val.trim().isNotEmpty &&
                      digits.length < 10) {
                    return 'Enter a valid phone number (at least 10 digits)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: _inputDecoration(
                  label: 'Email Address',
                  icon: Icons.email_outlined,
                ),
                validator: (val) {
                  final trimmed = (val ?? '').trim();
                  if (trimmed.isEmpty) return 'Email address is required';
                  if (!trimmed.contains('@') || !trimmed.contains('.')) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              if (!_isOwnProfile) ...[
                const SizedBox(height: 10),
                Text(
                  'Note: Updating another user\'s email updates their store directory profile. Their login credentials remain managed via Supabase Auth.',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    color: AppTheme.outline,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSaving
                          ? null
                          : () {
                              setState(() {
                                if (_profileData != null) {
                                  _applyProfileData(_profileData!);
                                }
                                _isEditing = false;
                              });
                            },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppTheme.onSurfaceVariant,
                        side: const BorderSide(color: AppTheme.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : _saveProfileChanges,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(_isSaving ? 'Saving...' : 'Save Changes'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              _buildReadOnlyDetailRow(
                icon: Icons.badge_outlined,
                label: 'Full Name',
                value: _nameController.text.trim().isNotEmpty
                    ? _nameController.text.trim()
                    : 'Not set',
              ),
              const Divider(height: 20, color: AppTheme.outlineVariant),
              _buildReadOnlyDetailRow(
                icon: Icons.phone_outlined,
                label: 'Phone Number',
                value: _phoneController.text.trim().isNotEmpty
                    ? _phoneController.text.trim()
                    : 'Not added',
              ),
              const Divider(height: 20, color: AppTheme.outlineVariant),
              _buildReadOnlyDetailRow(
                icon: Icons.email_outlined,
                label: 'Email Address',
                value: _emailController.text.trim().isNotEmpty
                    ? _emailController.text.trim()
                    : 'Not set',
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordSecurityCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.outlineVariant.withValues(alpha: 0.8),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lock_outline_rounded,
                size: 20,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Password & Security',
                  style: GoogleFonts.manrope(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Password status row with view-hint toggle & change password CTA
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.key_rounded,
                      size: 18,
                      color: AppTheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ACCOUNT PASSWORD',
                            style: GoogleFonts.inter(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.outline,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _showStoredPasswordHint
                                ? 'Encrypted (Supabase Auth Hash)'
                                : '••••••••••••',
                            style: GoogleFonts.inter(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                              letterSpacing:
                                  _showStoredPasswordHint ? 0.0 : 2.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        _showStoredPasswordHint
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AppTheme.onSurfaceVariant,
                      ),
                      tooltip: _showStoredPasswordHint
                          ? 'Hide Password Info'
                          : 'View Password Info',
                      onPressed: () {
                        setState(() {
                          _showStoredPasswordHint = !_showStoredPasswordHint;
                        });
                      },
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _isChangePasswordExpanded =
                              !_isChangePasswordExpanded;
                        });
                      },
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 44),
                        foregroundColor: AppTheme.secondary,
                      ),
                      child: Text(
                        _isChangePasswordExpanded ? 'Close' : 'Change',
                        style: GoogleFonts.inter(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_showStoredPasswordHint) ...[
                  const SizedBox(height: 8),
                  Text(
                    'For account protection, saved passwords are one-way encrypted by Supabase Auth and cannot be displayed in plain text. You can toggle visibility on new passwords below.',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AppTheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (_isChangePasswordExpanded) ...[
            const SizedBox(height: 18),
            Form(
              key: _passwordFormKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _currentPasswordController,
                    obscureText: _obscureCurrentPassword,
                    decoration: _inputDecoration(
                      label: 'Current Password',
                      icon: Icons.lock_clock_outlined,
                      suffix: IconButton(
                        icon: Icon(
                          _obscureCurrentPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: AppTheme.onSurfaceVariant,
                        ),
                        tooltip: _obscureCurrentPassword
                            ? 'Show current password'
                            : 'Hide current password',
                        onPressed: () => setState(
                          () => _obscureCurrentPassword =
                              !_obscureCurrentPassword,
                        ),
                      ),
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'Please enter your current password';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _newPasswordController,
                    obscureText: _obscureNewPassword,
                    decoration: _inputDecoration(
                      label: 'New Password',
                      icon: Icons.lock_reset_rounded,
                      suffix: IconButton(
                        icon: Icon(
                          _obscureNewPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: AppTheme.onSurfaceVariant,
                        ),
                        tooltip: _obscureNewPassword
                            ? 'Show new password'
                            : 'Hide new password',
                        onPressed: () => setState(
                          () => _obscureNewPassword = !_obscureNewPassword,
                        ),
                      ),
                    ),
                    validator: (val) {
                      if (val == null || val.length < 6) {
                        return 'New password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirmPassword,
                    decoration: _inputDecoration(
                      label: 'Confirm New Password',
                      icon: Icons.check_circle_outline_rounded,
                      suffix: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: AppTheme.onSurfaceVariant,
                        ),
                        tooltip: _obscureConfirmPassword
                            ? 'Show confirm password'
                            : 'Hide confirm password',
                        onPressed: () => setState(
                          () => _obscureConfirmPassword =
                              !_obscureConfirmPassword,
                        ),
                      ),
                    ),
                    validator: (val) {
                      if (val != _newPasswordController.text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton.icon(
                    onPressed:
                        _isChangingPassword ? null : _handleChangePassword,
                    icon: _isChangingPassword
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.shield_outlined, size: 18),
                    label: Text(
                      _isChangingPassword
                          ? 'Updating Password...'
                          : 'Update Password',
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: AppTheme.secondary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSignOutButton() {
    return ElevatedButton.icon(
      onPressed: () async {
        await widget.authService.logout();
        if (mounted) context.go('/login');
      },
      icon: const Icon(Icons.logout_rounded),
      label: const Text('Sign Out'),
      style: ElevatedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        backgroundColor: AppTheme.errorContainer,
        foregroundColor: AppTheme.error,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }

  // ─── WIDGET HELPERS ─────────────────────────────────────────────

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? hint,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: AppTheme.onSurfaceVariant),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppTheme.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
      ),
    );
  }

  Widget _buildReadOnlyDetailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: AppTheme.primary),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: GoogleFonts.inter(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.outline,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBadge({
    required String label,
    required Color bgColor,
    required Color fgColor,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fgColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fgColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: fgColor,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

}

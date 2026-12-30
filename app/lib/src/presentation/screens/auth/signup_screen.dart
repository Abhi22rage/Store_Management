import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/core/services/auth_service.dart';

class SignupScreen extends StatefulWidget {
  final AuthService authService;

  const SignupScreen({super.key, required this.authService});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String _selectedRole = 'cashier';
  String? _selectedBranchId;
  String? _selectedBranchName;
  bool _isLoading = false;
  bool _isLoadingBranches = true;
  bool _obscurePassword = true;

  List<Map<String, dynamic>> _branches = [];

  final List<Map<String, String>> _roles = [
    {'value': 'cashier', 'label': 'Cashier / Billing Staff'},
    {'value': 'inventory_clerk', 'label': 'Inventory Clerk'},
    {'value': 'manager', 'label': 'Store Manager'},
    {'value': 'owner', 'label': 'Store Owner'},
  ];

  @override
  void initState() {
    super.initState();
    _fetchBranches();
  }

  static const String _fallbackMainId = 'fallback-main-branch';

  static List<Map<String, dynamic>> normalizeBranches(
    List<Map<String, dynamic>> raw,
  ) {
    final seen = <String>{};
    final result = <Map<String, dynamic>>[];
    for (int i = 0; i < raw.length; i++) {
      final entry = raw[i];
      final rawName = (entry['name'] ?? '').toString().trim();
      final name = rawName.isNotEmpty ? rawName : 'Branch ${i + 1}';
      final rawId = (entry['id'] ?? '').toString().trim();
      final id = rawId.isNotEmpty ? rawId : 'fallback-branch-$i';
      if (seen.add(id)) {
        result.add({'id': id, 'name': name});
      }
    }
    return result;
  }

  static List<Map<String, dynamic>> get _defaultBranches => [
        {'id': _fallbackMainId, 'name': 'Main Branch'},
      ];

  Future<void> _fetchBranches() async {
    try {
      dynamic response;
      try {
        response = await supabase.Supabase.instance.client
            .rpc('get_signup_branches');
      } catch (_) {
        response = await supabase.Supabase.instance.client
            .from('branches')
            .select('id, name')
            .order('name', ascending: true);
      }

      final parsed = response is List
          ? normalizeBranches(
              response
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList(),
            )
          : <Map<String, dynamic>>[];

      final loadedBranches = parsed.isNotEmpty ? parsed : _defaultBranches;

      if (mounted) {
        setState(() {
          _branches = loadedBranches;
          _selectedBranchId = _branches.first['id']?.toString();
          _selectedBranchName = _branches.first['name']?.toString();
          _isLoadingBranches = false;
        });
      }
    } catch (e) {
      debugPrint('[SignupScreen] Error fetching branches: $e');
      if (mounted) {
        setState(() {
          _branches = _defaultBranches;
          _selectedBranchId = _branches.first['id']?.toString();
          _selectedBranchName = _branches.first['name']?.toString();
          _isLoadingBranches = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignup() async {
    setState(() => _isLoading = true);
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all required fields')),
      );
      setState(() => _isLoading = false);
      return;
    }

    final branchIdToSend =
        (_selectedBranchId != null &&
                _selectedBranchId!.isNotEmpty &&
                !_selectedBranchId!.startsWith('fallback-'))
            ? _selectedBranchId
            : null;

    final errorMessage = await widget.authService.signup(
      credential: email,
      password: password,
      role: _selectedRole,
      branchId: branchIdToSend,
      branchName: _selectedBranchName,
      name: name,
    );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (errorMessage == null) {
      if (_selectedRole == 'owner') {
        context.go('/dashboard');
        return;
      }

      // Clear auto-login session so staff have to await verification and manually login
      await widget.authService.logout();
      if (!mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                const Icon(Icons.shield_outlined, color: Color(0xFF0F766E), size: 28),
                const SizedBox(width: 10),
                Text(
                  'Registration Submitted',
                  style: GoogleFonts.outfit(fontWeight: FontWeight.w800, fontSize: 18),
                ),
              ],
            ),
            content: Text(
              'Your staff registration has been received successfully.\n\nYour account is now pending approval. You will be able to log in as soon as your account and branch outlet are verified.',
              style: GoogleFonts.inter(fontSize: 13, height: 1.45, color: AppTheme.onSurfaceVariant),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  context.go('/login');
                },
                child: Text(
                  'PROCEED TO LOGIN',
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
          );
        },
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Registration failed: $errorMessage', textAlign: TextAlign.center)),
      );
    }
  }

  static const Color _inputBorder = Color(0xFFCBD5E1);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              children: [
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Create Account',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              color: AppTheme.primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Create your account to manage your store',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 22),
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.outlineVariant),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF0F172A)
                                      .withValues(alpha: 0.05),
                                  blurRadius: 28,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildInputLabel('Full Name'),
                                const SizedBox(height: 6),
                                _buildTextField(
                                  controller: _nameController,
                                  hint: 'Enter your full name',
                                  icon: Icons.person_outline_rounded,
                                  keyboardType: TextInputType.name,
                                  textInputAction: TextInputAction.next,
                                ),
                                const SizedBox(height: 16),
                                _buildInputLabel('Email Address'),
                                const SizedBox(height: 6),
                                _buildTextField(
                                  controller: _emailController,
                                  hint: 'name@business.com',
                                  icon: Icons.email_outlined,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                ),
                                const SizedBox(height: 16),
                                _buildInputLabel('Password'),
                                const SizedBox(height: 6),
                                _buildTextField(
                                  controller: _passwordController,
                                  hint: 'Create a password',
                                  icon: Icons.lock_outline_rounded,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.done,
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: const Color(0xFF64748B),
                                      size: 20,
                                    ),
                                    onPressed: () => setState(
                                      () => _obscurePassword = !_obscurePassword,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _buildInputLabel('Role'),
                                const SizedBox(height: 6),
                                _buildRoleDropdown(),
                                const SizedBox(height: 16),
                                _buildInputLabel('Branch'),
                                const SizedBox(height: 6),
                                _buildBranchDropdown(),
                                const SizedBox(height: 24),
                                SizedBox(
                                  height: 48,
                                  child: ElevatedButton(
                                    onPressed:
                                        _isLoading ? null : _handleSignup,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.primary,
                                      foregroundColor: AppTheme.onPrimary,
                                      disabledBackgroundColor: AppTheme.primary
                                          .withValues(alpha: 0.65),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      elevation: 0,
                                    ),
                                    child: _isLoading
                                        ? const SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                'SIGN UP',
                                                style:
                                                    GoogleFonts.plusJakartaSans(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.8,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              const Icon(
                                                Icons.arrow_forward_rounded,
                                                size: 18,
                                                color: AppTheme.accent,
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Already have an account? ',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: AppTheme.onSurfaceVariant,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () => context.go('/login'),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          'Sign in',
                                          style: GoogleFonts.plusJakartaSans(
                                            color: AppTheme.secondary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 20,
                              height: 2,
                              decoration: BoxDecoration(
                                color: AppTheme.secondary,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'One dashboard for your Business',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 20,
                              height: 2,
                              decoration: BoxDecoration(
                                color: AppTheme.secondary,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Inventory · Billing · UPI · Analytics',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.4,
                            color: AppTheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: AppTheme.primary,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        color: AppTheme.onSurface,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.plusJakartaSans(
          color: AppTheme.outline,
          fontSize: 13.5,
        ),
        prefixIcon: Icon(icon, color: AppTheme.outline, size: 19),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: AppTheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.secondary, width: 1.8),
        ),
      ),
    );
  }

  Widget _buildRoleDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _inputBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedRole,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppTheme.outline,
          ),
          isExpanded: true,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: AppTheme.onSurface,
            fontWeight: FontWeight.w500,
          ),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(12),
          items: _roles.map((role) {
            return DropdownMenuItem<String>(
              value: role['value'],
              child: Row(
                children: [
                  const Icon(
                    Icons.badge_outlined,
                    color: AppTheme.outline,
                    size: 19,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      role['label']!,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
          onChanged: (String? newValue) {
            if (newValue != null) {
              setState(() => _selectedRole = newValue);
            }
          },
        ),
      ),
    );
  }

  Widget _buildBranchDropdown() {
    final safeBranches = normalizeBranches(_branches);
    final ids = safeBranches.map((b) => b['id']?.toString() ?? '').toList();
    final selectedValue =
        (_selectedBranchId != null && ids.contains(_selectedBranchId))
            ? _selectedBranchId
            : (ids.isNotEmpty ? ids.first : null);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _inputBorder),
      ),
      child: _isLoadingBranches
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Loading branches...',
                    style: TextStyle(color: AppTheme.outline, fontSize: 13),
                  ),
                ],
              ),
            )
          : DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selectedValue,
                hint: const Row(
                  children: [
                    Icon(
                      Icons.storefront_outlined,
                      color: AppTheme.outline,
                      size: 19,
                    ),
                    SizedBox(width: 12),
                    Text('Select Branch'),
                  ],
                ),
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppTheme.outline,
                ),
                isExpanded: true,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: AppTheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
                dropdownColor: Colors.white,
                borderRadius: BorderRadius.circular(12),
                items: safeBranches.map((branch) {
                  final branchId = branch['id']?.toString() ?? '';
                  final branchName = branch['name']?.toString() ?? 'Branch';
                  return DropdownMenuItem<String>(
                    value: branchId,
                    child: Row(
                      children: [
                        const Icon(
                          Icons.storefront_outlined,
                          color: AppTheme.outline,
                          size: 19,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            branchName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (String? newBranchId) {
                  if (newBranchId != null) {
                    final branch = safeBranches.firstWhere(
                      (b) => b['id']?.toString() == newBranchId,
                      orElse: () => {'id': newBranchId, 'name': 'Main Branch'},
                    );
                    setState(() {
                      _selectedBranchId = newBranchId;
                      _selectedBranchName = branch['name']?.toString();
                    });
                  }
                },
              ),
            ),
    );
  }
}

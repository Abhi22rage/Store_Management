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

  Future<void> _fetchBranches() async {
    try {
      final response = await supabase.Supabase.instance.client
          .from('branches')
          .select('id, name')
          .order('name', ascending: true);

      final List<Map<String, dynamic>> loadedBranches =
          List<Map<String, dynamic>>.from(response);

      if (mounted) {
        setState(() {
          _branches = loadedBranches;
          if (_branches.isNotEmpty) {
            _selectedBranchId = _branches.first['id']?.toString();
            _selectedBranchName = _branches.first['name']?.toString();
          }
          _isLoadingBranches = false;
        });
      }
    } catch (e) {
      debugPrint('[SignupScreen] Error fetching branches: $e');
      if (mounted) {
        setState(() {
          // Fallback if table is still loading or offline
          _branches = [
            {'id': '', 'name': 'Main Store'},
            {'id': '', 'name': 'Warehouse'},
          ];
          _selectedBranchName = 'Main Store';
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

    final errorMessage = await widget.authService.signup(
      credential: email,
      password: password,
      role: _selectedRole,
      branchId: _selectedBranchId,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Container(
                width: constraints.maxWidth > 500 ? 500 : double.infinity,
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 30,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Create Account',
                      style: GoogleFonts.rubik(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Create your account to manage your store',
                      style: GoogleFonts.nunitoSans(
                        fontSize: 14,
                        color: AppTheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 32),
                    _buildTextField(
                      controller: _nameController,
                      label: 'Full Name',
                      icon: Icons.person_outline_rounded,
                      keyboardType: TextInputType.name,
                    ),
                    const SizedBox(height: 20),
                    _buildTextField(
                      controller: _emailController,
                      label: 'Email Address',
                      icon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 20),
                    _buildTextField(
                      controller: _passwordController,
                      label: 'Password',
                      icon: Icons.lock_outline,
                      obscureText: _obscurePassword,
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          color: const Color(0xFF767683),
                        ),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildRoleDropdown(),
                    const SizedBox(height: 20),
                    _buildBranchDropdown(),
                    const SizedBox(height: 40),
                    ElevatedButton(
                      onPressed: _isLoading ? null : _handleSignup,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: AppTheme.onPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : Text(
                              'SIGN UP',
                              style: GoogleFonts.nunitoSans(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.0,
                              ),
                            ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Already have an account? ',
                          style: GoogleFonts.nunitoSans(color: AppTheme.onSurfaceVariant, fontSize: 13),
                        ),
                        TextButton(
                          onPressed: () => context.go('/login'),
                          child: Text(
                            'Sign in',
                            style: GoogleFonts.nunitoSans(
                              color: AppTheme.accent,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: GoogleFonts.inter(fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.nunitoSans(color: AppTheme.outline, fontSize: 14),
        prefixIcon: Icon(icon, color: AppTheme.outline, size: 20),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: AppTheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusColor: AppTheme.primary,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
        ),
      ),
    );
  }

  Widget _buildRoleDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedRole,
          icon: const Icon(Icons.keyboard_arrow_down, color: AppTheme.outline),
          isExpanded: true,
          style: GoogleFonts.nunitoSans(fontSize: 14, color: AppTheme.primary, fontWeight: FontWeight.w600),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(12),
          items: _roles.map((role) {
            return DropdownMenuItem<String>(
              value: role['value'],
              child: Row(
                children: [
                  const Icon(Icons.badge_outlined, color: Color(0xFF767683), size: 20),
                  const SizedBox(width: 12),
                  Text(role['label']!),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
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
                  Text('Loading branches...', style: TextStyle(color: AppTheme.outline, fontSize: 13)),
                ],
              ),
            )
          : DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedBranchId ?? (_branches.isNotEmpty ? _branches.first['id']?.toString() : null),
                hint: const Row(
                  children: [
                    Icon(Icons.storefront_outlined, color: Color(0xFF767683), size: 20),
                    SizedBox(width: 12),
                    Text('Select Branch'),
                  ],
                ),
                icon: const Icon(Icons.keyboard_arrow_down, color: AppTheme.outline),
                isExpanded: true,
                style: GoogleFonts.nunitoSans(
                  fontSize: 14,
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
                dropdownColor: Colors.white,
                borderRadius: BorderRadius.circular(12),
                items: _branches.map((branch) {
                  final branchId = branch['id']?.toString() ?? '';
                  final branchName = branch['name']?.toString() ?? 'Branch';
                  return DropdownMenuItem<String>(
                    value: branchId,
                    child: Row(
                      children: [
                        const Icon(Icons.storefront_outlined, color: Color(0xFF767683), size: 20),
                        const SizedBox(width: 12),
                        Text(branchName),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (String? newBranchId) {
                  if (newBranchId != null) {
                    final branch = _branches.firstWhere(
                      (b) => b['id']?.toString() == newBranchId,
                      orElse: () => {'id': newBranchId, 'name': 'Main Store'},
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

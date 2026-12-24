import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/store_profile_service.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class StoreSetupScreen extends StatefulWidget {
  final AuthService authService;

  const StoreSetupScreen({super.key, required this.authService});

  @override
  State<StoreSetupScreen> createState() => _StoreSetupScreenState();
}

class _StoreSetupScreenState extends State<StoreSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _businessNameCtrl;
  late final TextEditingController _ownerNameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _gstinCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final profile = StoreProfileService();
    final user = widget.authService.currentUser;

    _businessNameCtrl = TextEditingController(
      text: StoreProfileService.isPlaceholderName(profile.storeName)
          ? ''
          : profile.storeName,
    );
    _ownerNameCtrl = TextEditingController(
      text: profile.ownerName.isNotEmpty
          ? profile.ownerName
          : (user?.name ?? ''),
    );
    _phoneCtrl = TextEditingController(
      text: !StoreProfileService.isPlaceholderPhone(profile.storePhone)
          ? profile.storePhone
          : (user?.phone ?? ''),
    );
    _addressCtrl = TextEditingController(
      text: StoreProfileService.isPlaceholderAddress(profile.storeAddress)
          ? ''
          : profile.storeAddress,
    );
    _gstinCtrl = TextEditingController(
      text: StoreProfileService.isPlaceholderGstin(profile.storeGstin)
          ? ''
          : profile.storeGstin,
    );

    for (final ctrl in [
      _businessNameCtrl,
      _ownerNameCtrl,
      _phoneCtrl,
      _addressCtrl,
      _gstinCtrl,
    ]) {
      ctrl.addListener(_onFieldChanged);
    }
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final ctrl in [
      _businessNameCtrl,
      _ownerNameCtrl,
      _phoneCtrl,
      _addressCtrl,
      _gstinCtrl,
    ]) {
      ctrl.removeListener(_onFieldChanged);
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      await StoreProfileService().saveStoreDetails(
        businessName: _businessNameCtrl.text,
        ownerName: _ownerNameCtrl.text,
        phone: _phoneCtrl.text,
        address: _addressCtrl.text,
        gstin: _gstinCtrl.text,
        markSetupCompleted: true,
      );
      if (!mounted) return;
      context.go('/dashboard');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save store details: $e'),
          backgroundColor: AppTheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: GoogleFonts.inter(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.onSurfaceVariant,
      ),
      hintStyle: GoogleFonts.inter(
        fontSize: 12.5,
        color: AppTheme.outline,
      ),
      prefixIcon: Icon(icon, size: 19, color: AppTheme.onSurfaceVariant),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.error),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewName = _businessNameCtrl.text.trim().isNotEmpty
        ? _businessNameCtrl.text.trim()
        : 'Your Business Name';
    final previewPhone = _phoneCtrl.text.trim();
    final previewAddress = _addressCtrl.text.trim();
    final previewGstin = _gstinCtrl.text.trim().toUpperCase();

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppTheme.outlineVariant),
                          ),
                          child: const Icon(
                            Icons.storefront_rounded,
                            color: AppTheme.categoryBadgeText,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Set Up Your Store',
                                style: GoogleFonts.outfit(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primary,
                                ),
                              ),
                              Text(
                                'These details appear on sales invoices, PDFs, and exports.',
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  color: AppTheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Form Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.outlineVariant),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _businessNameCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: _fieldDecoration(
                              label: 'Business Name *',
                              hint: 'e.g. Sharma Garments',
                              icon: Icons.business_rounded,
                            ),
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                ? 'Business name is required'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _ownerNameCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: _fieldDecoration(
                              label: 'Owner Name *',
                              hint: 'e.g. Rajesh Sharma',
                              icon: Icons.person_outline_rounded,
                            ),
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.primary,
                            ),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                ? 'Owner name is required'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[0-9+\-\s]'),
                              ),
                              LengthLimitingTextInputFormatter(16),
                            ],
                            decoration: _fieldDecoration(
                              label: 'Contact Number *',
                              hint: 'e.g. +91 9876543210',
                              icon: Icons.phone_outlined,
                            ),
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.primary,
                            ),
                            validator: (val) {
                              final digits = (val ?? '').replaceAll(
                                RegExp(r'[^0-9]'),
                                '',
                              );
                              if (digits.length < 10) {
                                return 'Enter a valid contact number (at least 10 digits)';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _addressCtrl,
                            minLines: 2,
                            maxLines: 3,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: _fieldDecoration(
                              label: 'Store Address *',
                              hint: 'Shop no., street, city, PIN code',
                              icon: Icons.location_on_outlined,
                            ),
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.primary,
                            ),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                ? 'Store address is required'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _gstinCtrl,
                            textCapitalization: TextCapitalization.characters,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[a-zA-Z0-9]'),
                              ),
                              LengthLimitingTextInputFormatter(15),
                            ],
                            decoration: _fieldDecoration(
                              label: 'GSTIN (Optional)',
                              hint: '15-character GST number (if registered)',
                              icon: Icons.receipt_long_outlined,
                            ),
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                            validator: (val) {
                              final clean = (val ?? '').trim();
                              if (clean.isNotEmpty && clean.length != 15) {
                                return 'GSTIN must be 15 characters (or leave blank)';
                              }
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Live Invoice Header Preview
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'INVOICE HEADER PREVIEW',
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurfaceVariant,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            previewName,
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primary,
                            ),
                          ),
                          if (previewAddress.isNotEmpty)
                            Text(
                              previewAddress,
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          if (previewPhone.isNotEmpty)
                            Text(
                              'Phone: $previewPhone',
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          if (previewGstin.isNotEmpty)
                            Text(
                              'GSTIN: $previewGstin',
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.categoryBadgeText,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Save & Continue button
                    ElevatedButton(
                      onPressed: _isSaving ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Save & Continue',
                              style: GoogleFonts.outfit(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: _isSaving
                          ? null
                          : () {
                              widget.authService.logout();
                              context.go('/login');
                            },
                      icon: const Icon(Icons.logout_rounded, size: 17),
                      label: Text(
                        'Sign Out',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


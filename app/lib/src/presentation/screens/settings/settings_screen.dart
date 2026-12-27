import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/core/services/api_service.dart';
import 'package:smart_store/src/core/services/auth_service.dart';
import 'package:smart_store/src/core/services/data_repository.dart';
import 'package:smart_store/src/core/services/branch_service.dart';
import 'package:smart_store/src/core/services/store_profile_service.dart';
import 'package:smart_store/src/core/services/upi_payment_service.dart';
import 'package:smart_store/src/presentation/common/branch_selector.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // In-memory cache so reopening Settings renders instantly without skeleton flashes.
  static Map<String, dynamic>? _cachedSettings;

  bool _isLoading = true;

  // Store Information
  String _storeName = 'Smart Counter';
  String _ownerName = '';
  String _storeAddress = 'Main Road, Sample City';
  String _storePhone = '+91 9876543210';
  String _storeGSTIN = '';
  String _receiptTagline = 'Thank you for shopping with us!';

  // Account & Payment Settings
  String _merchantUpiId = 'smartdukan@okhdfcbank';
  String _upiDisplayName = 'Smart Counter';
  String _businessEmail = 'store@smartdukan.com';
  String _defaultPaymentMethod = 'UPI';
  String _gatewayStatus = 'ACTIVE';
  String _accountHolderName = 'Smart Counter Retail LLP';
  String _bankName = 'HDFC Bank';
  String _accountNumber = '50200012345678';
  String _ifscCode = 'HDFC0001234';
  String _accountType = 'Current';
  String _settlementStatus = 'Verified';

  // Tax & Inventory Settings
  double _lowStockThreshold = 10.0;
  bool _lowStockAlertEnabled = true;
  double _sgst = 0.0;
  double _cgst = 0.0;
  double _igst = 0.0;
  bool _taxInclusive = false;

  // Localization & Regional
  String _currencySymbol = '₹';
  String _currencyPosition = 'before'; // 'before' or 'after'
  String _dateFormat = 'DD/MM/YYYY';

  // Security
  bool _pinLockEnabled = false;
  int _sessionTimeoutMinutes = 30;

  // Printers & Hardware
  String _printerPaperSize = '58mm';
  bool _autoPrintReceipt = false;
  String _receiptHeader = 'SMART COUNTER POS';
  String _receiptFooter = 'Visit Again!';

  @override
  void initState() {
    super.initState();
    final cached = _cachedSettings;
    if (cached != null) {
      _applySettingsFromMap(cached);
      _isLoading = false;
      unawaited(_syncRemoteSettings());
    } else {
      _loadInitialSettings();
    }
  }

  Map<String, dynamic> _currentSettingsMap() {
    return {
      'store_name': _storeName,
      'owner_name': _ownerName,
      'store_address': _storeAddress,
      'store_phone': _storePhone,
      'store_gstin': _storeGSTIN,
      'receipt_tagline': _receiptTagline,
      'merchant_upi_id': _merchantUpiId,
      'upi_display_name': _upiDisplayName,
      'business_email': _businessEmail,
      'default_payment_method': _defaultPaymentMethod,
      'gateway_status': _gatewayStatus,
      'account_holder_name': _accountHolderName,
      'bank_name': _bankName,
      'account_number': _accountNumber,
      'ifsc_code': _ifscCode,
      'account_type': _accountType,
      'settlement_status': _settlementStatus,
      'low_stock_threshold': _lowStockThreshold,
      'low_stock_alert_enabled': _lowStockAlertEnabled,
      'sgst_percent': _sgst,
      'cgst_percent': _cgst,
      'igst_percent': _igst,
      'tax_inclusive': _taxInclusive,
      'currency_symbol': _currencySymbol,
      'currency_position': _currencyPosition,
      'date_format': _dateFormat,
      'pin_lock_enabled': _pinLockEnabled,
      'session_timeout_minutes': _sessionTimeoutMinutes,
      'printer_paper_size': _printerPaperSize,
      'auto_print_receipt': _autoPrintReceipt,
      'receipt_header': _receiptHeader,
      'receipt_footer': _receiptFooter,
    };
  }

  Map<String, dynamic> _resolveSettingsMap({
    Map<String, dynamic>? remote,
    SharedPreferences? prefs,
  }) {
    String pickString(String key, String fallback) =>
        (remote?[key] ?? prefs?.getString(key) ?? fallback).toString();
    bool pickBool(String key, bool fallback) {
      final raw = remote?[key];
      if (raw is bool) return raw;
      return prefs?.getBool(key) ?? fallback;
    }
    double pickDouble(String key, double fallback) =>
        double.tryParse(remote?[key]?.toString() ?? '') ??
        prefs?.getDouble(key) ??
        fallback;
    int pickInt(String key, int fallback) =>
        int.tryParse(remote?[key]?.toString() ?? '') ??
        prefs?.getInt(key) ??
        fallback;

    final storeName = pickString('store_name', 'Smart Counter');
    return {
      'store_name': storeName,
      'owner_name': pickString('owner_name', ''),
      'store_address': pickString('store_address', ''),
      'store_phone': pickString('store_phone', ''),
      'store_gstin': pickString('store_gstin', ''),
      'receipt_tagline': pickString(
        'receipt_tagline',
        'Thank you for shopping with us!',
      ),
      'merchant_upi_id': pickString('merchant_upi_id', 'smartdukan@okhdfcbank'),
      'upi_display_name': pickString('upi_display_name', storeName),
      'business_email': pickString('business_email', 'store@smartdukan.com'),
      'default_payment_method': pickString('default_payment_method', 'UPI'),
      'gateway_status': pickString('gateway_status', 'ACTIVE'),
      'account_holder_name': pickString(
        'account_holder_name',
        'Smart Counter Retail LLP',
      ),
      'bank_name': pickString('bank_name', 'HDFC Bank'),
      'account_number': pickString('account_number', '50200012345678'),
      'ifsc_code': pickString('ifsc_code', 'HDFC0001234'),
      'account_type': pickString('account_type', 'Current'),
      'settlement_status': pickString('settlement_status', 'Verified'),
      'low_stock_threshold': pickDouble('low_stock_threshold', 10.0),
      'low_stock_alert_enabled': pickBool('low_stock_alert_enabled', true),
      'sgst_percent': pickDouble('sgst_percent', 0.0),
      'cgst_percent': pickDouble('cgst_percent', 0.0),
      'igst_percent': pickDouble('igst_percent', 0.0),
      'tax_inclusive': pickBool('tax_inclusive', false),
      'currency_symbol': pickString('currency_symbol', '₹'),
      'currency_position': pickString('currency_position', 'before'),
      'date_format': pickString('date_format', 'DD/MM/YYYY'),
      'pin_lock_enabled': pickBool('pin_lock_enabled', false),
      'session_timeout_minutes': pickInt('session_timeout_minutes', 30),
      'printer_paper_size': pickString('printer_paper_size', '58mm'),
      'auto_print_receipt': pickBool('auto_print_receipt', false),
      'receipt_header': pickString('receipt_header', 'SMART COUNTER POS'),
      'receipt_footer': pickString('receipt_footer', 'Visit Again!'),
    };
  }

  /// Applies values from [map] to local state fields and returns `true` only
  /// when at least one setting actually changed.
  bool _applySettingsFromMap(Map<String, dynamic> map) {
    final before = _currentSettingsMap();
    _storeName = map['store_name'] as String;
    _ownerName = (map['owner_name'] ?? '').toString();
    _storeAddress = map['store_address'] as String;
    _storePhone = map['store_phone'] as String;
    _storeGSTIN = map['store_gstin'] as String;
    _receiptTagline = map['receipt_tagline'] as String;
    _merchantUpiId = map['merchant_upi_id'] as String;
    _upiDisplayName = map['upi_display_name'] as String;
    _businessEmail = map['business_email'] as String;
    _defaultPaymentMethod = map['default_payment_method'] as String;
    _gatewayStatus = map['gateway_status'] as String;
    _accountHolderName = map['account_holder_name'] as String;
    _bankName = map['bank_name'] as String;
    _accountNumber = map['account_number'] as String;
    _ifscCode = map['ifsc_code'] as String;
    _accountType = map['account_type'] as String;
    _settlementStatus = map['settlement_status'] as String;
    _lowStockThreshold = map['low_stock_threshold'] as double;
    _lowStockAlertEnabled = map['low_stock_alert_enabled'] as bool;
    _sgst = map['sgst_percent'] as double;
    _cgst = map['cgst_percent'] as double;
    _igst = map['igst_percent'] as double;
    _taxInclusive = map['tax_inclusive'] as bool;
    _currencySymbol = map['currency_symbol'] as String;
    _currencyPosition = map['currency_position'] as String;
    _dateFormat = map['date_format'] as String;
    _pinLockEnabled = map['pin_lock_enabled'] as bool;
    _sessionTimeoutMinutes = map['session_timeout_minutes'] as int;
    _printerPaperSize = map['printer_paper_size'] as String;
    _autoPrintReceipt = map['auto_print_receipt'] as bool;
    _receiptHeader = map['receipt_header'] as String;
    _receiptFooter = map['receipt_footer'] as String;

    for (final entry in map.entries) {
      if (before[entry.key] != entry.value) return true;
    }
    return false;
  }

  /// Writes only keys whose values differ from what is currently cached in
  /// [SharedPreferences].
  Future<void> _persistChangedPrefs(
    SharedPreferences prefs,
    Map<String, dynamic> map,
  ) async {
    for (final entry in map.entries) {
      final key = entry.key;
      final value = entry.value;
      if (value is String) {
        if (prefs.getString(key) != value) {
          await prefs.setString(key, value);
        }
      } else if (value is bool) {
        if (prefs.getBool(key) != value) {
          await prefs.setBool(key, value);
        }
      } else if (value is double) {
        if (prefs.getDouble(key) != value) {
          await prefs.setDouble(key, value);
        }
      } else if (value is int) {
        if (prefs.getInt(key) != value) {
          await prefs.setInt(key, value);
        }
      }
    }
  }

  Future<void> _loadInitialSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final localMap = _resolveSettingsMap(prefs: prefs);
    _cachedSettings = Map<String, dynamic>.from(localMap);

    if (!mounted) return;
    setState(() {
      _applySettingsFromMap(localMap);
      _isLoading = false;
    });

    await _syncRemoteSettings(prefs: prefs);
  }

  Future<void> _syncRemoteSettings({SharedPreferences? prefs}) async {
    Map<String, dynamic>? remote;
    try {
      remote = await ApiService().getStoreSettings();
    } catch (e) {
      debugPrint('Could not fetch remote store settings: $e');
      return;
    }

    final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
    final merged = _resolveSettingsMap(remote: remote, prefs: resolvedPrefs);
    final hasChanged = _applySettingsFromMap(merged);
    _cachedSettings = Map<String, dynamic>.from(merged);

    if (hasChanged && mounted) {
      setState(() {});
    }

    await _persistChangedPrefs(resolvedPrefs, merged);
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final map = _currentSettingsMap();
    _cachedSettings = Map<String, dynamic>.from(map);
    await _persistChangedPrefs(prefs, map);

    // Immediately notify all app screens (instant UI response)
    DataRepository().notifySettingsChanged();
    unawaited(
      StoreProfileService().saveStoreDetails(
        businessName: _storeName,
        ownerName: _ownerName,
        phone: _storePhone,
        address: _storeAddress,
        gstin: _storeGSTIN,
      ),
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Settings saved successfully!'),
          backgroundColor: AppTheme.accent,
          duration: Duration(seconds: 2),
        ),
      );
    }

    // Save permanently to remote database in background
    unawaited(
      ApiService().saveStoreSettings(map).catchError((e) {
        debugPrint('Error persisting settings to database: $e');
      }),
    );
  }


  // ─── ACCOUNT & PAYMENT SETTINGS DIALOG ────────────────────────────
  void _showAccountAndPaymentDialog() {
    final userRole = (AuthProvider.of(context).currentUser?.role ?? 'Staff').toLowerCase();
    final bool canEdit = userRole == 'owner' || userRole == 'manager';

    final storeNameCtrl = TextEditingController(text: _storeName);
    final storeAddressCtrl = TextEditingController(text: _storeAddress);
    final storePhoneCtrl = TextEditingController(text: _storePhone);
    final emailCtrl = TextEditingController(text: _businessEmail);
    final gstinCtrl = TextEditingController(text: _storeGSTIN);

    final upiCtrl = TextEditingController(text: _merchantUpiId);
    final upiNameCtrl = TextEditingController(text: _upiDisplayName);
    final accHolderCtrl = TextEditingController(text: _accountHolderName);
    final bankCtrl = TextEditingController(text: _bankName);
    final accNumCtrl = TextEditingController(text: _accountNumber);
    final ifscCtrl = TextEditingController(text: _ifscCode);

    String tempDefaultPayment = _defaultPaymentMethod;
    String tempGatewayStatus = _gatewayStatus;
    String tempAccountType = _accountType;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          final liveUpiId = upiCtrl.text.trim().isNotEmpty ? upiCtrl.text.trim() : 'smartdukan@okhdfcbank';
          final livePayee = upiNameCtrl.text.trim().isNotEmpty ? upiNameCtrl.text.trim() : 'Smart Counter';
          final liveTestQr = UpiPaymentService.buildUpiQrString(
            payeeVpa: liveUpiId,
            payeeName: livePayee,
            amount: 1.0,
            invoiceNumber: 'TEST-001',
            transactionRefId: 'TEST-CFG-${DateTime.now().millisecondsSinceEpoch}',
          );

          final screenWidth = MediaQuery.sizeOf(context).width;
          final bool isCompact = screenWidth < 540;

          Widget pairRow(Widget first, Widget second, {int firstFlex = 1, int secondFlex = 1}) {
            if (isCompact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  first,
                  const SizedBox(height: 10),
                  second,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: firstFlex, child: first),
                const SizedBox(width: 10),
                Expanded(flex: secondFlex, child: second),
              ],
            );
          }

          InputDecoration dropdownDecoration({String? labelText}) =>
              InputDecoration(
                labelText: labelText,
                labelStyle: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AppTheme.onSurfaceVariant,
                ),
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
                  borderSide:
                      const BorderSide(color: AppTheme.primary, width: 1.4),
                ),
                filled: true,
                fillColor: AppTheme.surfaceContainerLow,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              );

          final qrPreviewImage = Tooltip(
            message: 'Tap to enlarge QR',
            child: InkWell(
              onTap: () => _showEnlargedQrDialog(
                qrData: liveTestQr,
                payee: livePayee,
                upiId: liveUpiId,
              ),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.outlineVariant),
                ),
                child: Stack(
                  children: [
                    QrImageView(
                      data: liveTestQr,
                      version: QrVersions.auto,
                      size: isCompact ? 104.0 : 110.0,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.outlineVariant),
                        ),
                        child: const Icon(
                          Icons.zoom_in_rounded,
                          size: 14,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

          final qrPreviewDetails = Column(
            crossAxisAlignment: isCompact
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize:
                    isCompact ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  const Icon(
                    Icons.qr_code_scanner_rounded,
                    size: 16,
                    color: AppTheme.secondary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'LIVE QR PREVIEW',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.secondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Payee: $livePayee',
                textAlign: isCompact ? TextAlign.center : TextAlign.start,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.manrope(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppTheme.primary,
                ),
              ),
              Text(
                'VPA: $liveUpiId',
                textAlign: isCompact ? TextAlign.center : TextAlign.start,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Standards-compliant NPCI UPI Deep Link dynamically configured for instant POS checkout.',
                textAlign: isCompact ? TextAlign.center : TextAlign.start,
                style: GoogleFonts.inter(
                  fontSize: 10,
                  color: AppTheme.outline,
                ),
              ),
            ],
          );

          return AlertDialog(
            backgroundColor: Colors.white,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 20,
            ),
            titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppTheme.outlineVariant),
            ),
            title: Row(
              children: [
                _buildIconBadge(
                  Icons.account_balance_wallet_rounded,
                  const Color(0xFF15803D),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Account & Payment Settings',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                          color: AppTheme.primary,
                        ),
                      ),
                      Text(
                        'Configure merchant UPI, settlement bank & payment gateway',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!canEdit)
                        Container(
                          padding: const EdgeInsets.all(12),
                          margin: const EdgeInsets.only(bottom: 16),
                          decoration: BoxDecoration(
                            color: AppTheme.secondaryContainer.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.secondary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.lock_outline_rounded,
                                color: AppTheme.secondary,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'View Only: Only Owner and Manager roles have permission to modify payment settings.',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // SECTION A: MERCHANT & BUSINESS DETAILS
                      Text(
                        'MERCHANT & BUSINESS DETAILS',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.secondary,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildTextInput('Store / Merchant Name', storeNameCtrl, icon: Icons.store),
                      const SizedBox(height: 10),
                      _buildTextInput('Business Address', storeAddressCtrl, icon: Icons.location_on, maxLines: 2),
                      const SizedBox(height: 10),
                      pairRow(
                        _buildTextInput('Contact Phone', storePhoneCtrl, icon: Icons.phone, isPhone: true),
                        _buildTextInput('Business Email', emailCtrl, icon: Icons.email_outlined),
                      ),
                      const SizedBox(height: 10),
                      _buildTextInput('GSTIN (Tax ID)', gstinCtrl, icon: Icons.receipt_long),
                      const SizedBox(height: 20),
                      const Divider(height: 1),
                      const SizedBox(height: 16),

                      // SECTION B: UPI PAYMENT CONFIGURATION
                      Text(
                        'UPI PAYMENT CONFIGURATION',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.secondary,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      pairRow(
                        TextField(
                          controller: upiCtrl,
                          enabled: canEdit,
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Merchant UPI ID / VPA *',
                            hintText: 'e.g. name@bank or store@okaxis',
                            labelStyle: GoogleFonts.inter(
                              fontSize: 12.5,
                              color: AppTheme.onSurfaceVariant,
                            ),
                            prefixIcon: const Icon(Icons.alternate_email_rounded, size: 19),
                            isDense: true,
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
                            filled: true,
                            fillColor: AppTheme.surfaceContainerLow,
                          ),
                        ),
                        TextField(
                          controller: upiNameCtrl,
                          enabled: canEdit,
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(
                            labelText: 'UPI Display Name',
                            hintText: 'e.g. Smart Counter',
                            labelStyle: GoogleFonts.inter(
                              fontSize: 12.5,
                              color: AppTheme.onSurfaceVariant,
                            ),
                            prefixIcon: const Icon(Icons.badge_outlined, size: 19),
                            isDense: true,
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
                            filled: true,
                            fillColor: AppTheme.surfaceContainerLow,
                          ),
                        ),
                        firstFlex: 3,
                        secondFlex: 2,
                      ),
                      const SizedBox(height: 12),

                      pairRow(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DEFAULT PAYMENT METHOD',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.outline,
                              ),
                            ),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              initialValue: tempDefaultPayment,
                              isExpanded: true,
                              decoration: dropdownDecoration(),
                              items: const [
                                DropdownMenuItem(
                                  value: 'UPI',
                                  child: Text('UPI Digital', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'Cash',
                                  child: Text('Cash', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'Card',
                                  child: Text('Card / POS', overflow: TextOverflow.ellipsis),
                                ),
                              ],
                              onChanged: canEdit
                                  ? (val) => setModalState(() => tempDefaultPayment = val!)
                                  : null,
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GATEWAY STATUS',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.outline,
                              ),
                            ),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              initialValue: tempGatewayStatus,
                              isExpanded: true,
                              decoration: dropdownDecoration(),
                              items: const [
                                DropdownMenuItem(
                                  value: 'ACTIVE',
                                  child: Text('Active (Direct UPI)', overflow: TextOverflow.ellipsis),
                                ),
                                DropdownMenuItem(
                                  value: 'SANDBOX',
                                  child: Text('Sandbox / Demo Mode', overflow: TextOverflow.ellipsis),
                                ),
                              ],
                              onChanged: canEdit
                                  ? (val) => setModalState(() => tempGatewayStatus = val!)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // LIVE QR CODE PREVIEW CARD
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppTheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        child: isCompact
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  qrPreviewImage,
                                  const SizedBox(height: 12),
                                  qrPreviewDetails,
                                ],
                              )
                            : Row(
                                children: [
                                  qrPreviewImage,
                                  const SizedBox(width: 16),
                                  Expanded(child: qrPreviewDetails),
                                ],
                              ),
                      ),
                      const SizedBox(height: 20),
                      const Divider(height: 1),
                      const SizedBox(height: 16),

                      // SECTION C: BANK SETTLEMENT ACCOUNT DETAILS
                      Text(
                        'BANK SETTLEMENT ACCOUNT DETAILS (OPTIONAL)',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.secondary,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      pairRow(
                        _buildTextInput('Account Holder Name', accHolderCtrl, icon: Icons.person),
                        _buildTextInput('Bank Name', bankCtrl, icon: Icons.account_balance),
                      ),
                      const SizedBox(height: 10),
                      pairRow(
                        _buildTextInput('Account Number', accNumCtrl, icon: Icons.tag),
                        _buildTextInput('IFSC Code', ifscCtrl, icon: Icons.pin),
                      ),
                      const SizedBox(height: 10),
                      pairRow(
                        DropdownButtonFormField<String>(
                          initialValue: tempAccountType,
                          isExpanded: true,
                          decoration: dropdownDecoration(labelText: 'Account Type'),
                          items: const [
                            DropdownMenuItem(
                              value: 'Current',
                              child: Text('Current Account', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem(
                              value: 'Savings',
                              child: Text('Savings Account', overflow: TextOverflow.ellipsis),
                            ),
                          ],
                          onChanged: canEdit
                              ? (val) => setModalState(() => tempAccountType = val!)
                              : null,
                        ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppTheme.outlineVariant.withValues(alpha: 0.7),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.verified_rounded,
                                size: 18,
                                color: Color(0xFF047857),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Settlement: $_settlementStatus',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF047857),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // TEST CONFIGURATION BUTTON
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _showTestQrDialog(
                            upiCtrl.text.trim(),
                            upiNameCtrl.text.trim(),
                            ifscCtrl.text.trim(),
                          ),
                          icon: const Icon(
                            Icons.verified_outlined,
                            size: 18,
                            color: AppTheme.secondary,
                          ),
                          label: Text(
                            'TEST CONFIGURATION (VERIFY QR & CODES)',
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.secondary,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppTheme.secondary),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('CANCEL', style: TextStyle(color: AppTheme.outline)),
              ),
              if (canEdit)
                ElevatedButton(
                  onPressed: () {
                    final cleanUpi = upiCtrl.text.trim();
                    if (!UpiPaymentService.isValidUpiId(cleanUpi)) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid UPI ID (e.g., storename@bank or mobile@upi)'),
                          backgroundColor: AppTheme.error,
                        ),
                      );
                      return;
                    }

                    final cleanIfsc = ifscCtrl.text.trim();
                    if (accNumCtrl.text.trim().isNotEmpty && cleanIfsc.isNotEmpty && !UpiPaymentService.isValidIfsc(cleanIfsc)) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Please enter a valid 11-digit IFSC code (e.g., HDFC0001234)'),
                          backgroundColor: AppTheme.error,
                        ),
                      );
                      return;
                    }

                    setState(() {
                      _storeName = storeNameCtrl.text.trim();
                      _storeAddress = storeAddressCtrl.text.trim();
                      _storePhone = storePhoneCtrl.text.trim();
                      _businessEmail = emailCtrl.text.trim();
                      _storeGSTIN = gstinCtrl.text.trim();

                      _merchantUpiId = cleanUpi;
                      _upiDisplayName = upiNameCtrl.text.trim().isNotEmpty ? upiNameCtrl.text.trim() : _storeName;
                      _defaultPaymentMethod = tempDefaultPayment;
                      _gatewayStatus = tempGatewayStatus;

                      _accountHolderName = accHolderCtrl.text.trim();
                      _bankName = bankCtrl.text.trim();
                      _accountNumber = accNumCtrl.text.trim();
                      _ifscCode = cleanIfsc.toUpperCase();
                      _accountType = tempAccountType;
                    });

                    Navigator.pop(context);
                    _saveSettings();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: AppTheme.onPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: EdgeInsets.symmetric(
                      horizontal: isCompact ? 16 : 20,
                      vertical: 12,
                    ),
                  ),
                  child: Text(
                    isCompact ? 'SAVE SETTINGS' : 'SAVE ACCOUNT SETTINGS',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  void _showEnlargedQrDialog({
    required String qrData,
    required String payee,
    required String upiId,
  }) {
    showDialog(
      context: context,
      builder: (ctx) {
        final screenWidth = MediaQuery.sizeOf(ctx).width;
        final qrSize = (screenWidth - 112).clamp(200.0, 300.0);
        return Dialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppTheme.outlineVariant),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.qr_code_2_rounded,
                        size: 20,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'UPI QR Preview',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        tooltip: 'Close',
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.surfaceContainerLow,
                          side: const BorderSide(color: AppTheme.outlineVariant),
                          minimumSize: const Size(34, 34),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.outlineVariant),
                    ),
                    child: QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      size: qrSize,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    payee,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    upiId,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showTestQrDialog(String upiId, String displayName, String ifsc) {
    final cleanUpi = upiId.isNotEmpty ? upiId : _merchantUpiId;
    final isUpiValid = UpiPaymentService.isValidUpiId(cleanUpi);
    final isIfscValid = ifsc.isEmpty || UpiPaymentService.isValidIfsc(ifsc);

    final testQr = UpiPaymentService.buildUpiQrString(
      payeeVpa: cleanUpi,
      payeeName: displayName.isNotEmpty ? displayName : _storeName,
      amount: 1.0,
      invoiceNumber: 'TEST-DIAGNOSTIC',
      transactionRefId: 'TXN-TEST-${DateTime.now().millisecondsSinceEpoch}',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.outlineVariant),
        ),
        title: Text(
          'Payment Gateway Diagnostics',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w700,
            color: AppTheme.primary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.outlineVariant),
              ),
              child: QrImageView(
                data: testQr,
                version: QrVersions.auto,
                size: 160.0,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              dense: true,
              leading: Icon(
                isUpiValid ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: isUpiValid ? const Color(0xFF047857) : AppTheme.error,
              ),
              title: Text('UPI ID Format: $cleanUpi', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold)),
              subtitle: Text(isUpiValid ? 'Valid NPCI VPA format' : 'Invalid UPI pattern', style: GoogleFonts.inter(fontSize: 11)),
            ),
            if (ifsc.isNotEmpty)
              ListTile(
                dense: true,
                leading: Icon(
                  isIfscValid ? Icons.check_circle_rounded : Icons.cancel_rounded,
                  color: isIfscValid ? const Color(0xFF047857) : AppTheme.error,
                ),
                title: Text('Bank IFSC: $ifsc', style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold)),
                subtitle: Text(isIfscValid ? 'Valid RBI IFSC pattern' : 'Invalid IFSC pattern', style: GoogleFonts.inter(fontSize: 11)),
              ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CLOSE'),
          ),
        ],
      ),
    );
  }

  // ─── 1. STORE DETAILS DIALOG ──────────────────────────────────────
  void _showStoreDetailsDialog() {
    final nameCtrl = TextEditingController(text: _storeName);
    final ownerCtrl = TextEditingController(text: _ownerName);
    final addrCtrl = TextEditingController(text: _storeAddress);
    final phoneCtrl = TextEditingController(text: _storePhone);
    final gstinCtrl = TextEditingController(text: _storeGSTIN);
    final taglineCtrl = TextEditingController(text: _receiptTagline);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.outlineVariant),
        ),
        title: Row(
          children: [
            _buildIconBadge(
              Icons.storefront_rounded,
              AppTheme.categoryBadgeText,
            ),
            const SizedBox(width: 10),
            Text(
              'Store Details',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTextInput('Business Name', nameCtrl, icon: Icons.store),
              const SizedBox(height: 12),
              _buildTextInput('Owner Name', ownerCtrl, icon: Icons.person_outline),
              const SizedBox(height: 12),
              _buildTextInput('Address', addrCtrl, maxLines: 2, icon: Icons.location_on),
              const SizedBox(height: 12),
              _buildTextInput('Phone', phoneCtrl, icon: Icons.phone),
              const SizedBox(height: 12),
              _buildTextInput('GSTIN / Tax ID (Optional)', gstinCtrl, icon: Icons.receipt_long),
              const SizedBox(height: 12),
              _buildTextInput('Receipt Tagline', taglineCtrl, icon: Icons.style),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL', style: TextStyle(color: AppTheme.outline)),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _storeName = nameCtrl.text.trim();
                _ownerName = ownerCtrl.text.trim();
                _storeAddress = addrCtrl.text.trim();
                _storePhone = phoneCtrl.text.trim();
                _storeGSTIN = gstinCtrl.text.trim().toUpperCase();
                _receiptTagline = taglineCtrl.text.trim();
              });
              Navigator.pop(context);
              _saveSettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
  }

  // ─── 2. TAX & INVENTORY SETTINGS DIALOG ────────────────────────────
  void _showTaxAndStockDialog() {
    final sgstStr = _sgst % 1 == 0 ? _sgst.toInt().toString() : _sgst.toString();
    final cgstStr = _cgst % 1 == 0 ? _cgst.toInt().toString() : _cgst.toString();
    final igstStr = _igst % 1 == 0 ? _igst.toInt().toString() : _igst.toString();
    final sgstCtrl = TextEditingController(text: sgstStr);
    final cgstCtrl = TextEditingController(text: cgstStr);
    final igstCtrl = TextEditingController(text: igstStr);
    final thresholdCtrl = TextEditingController(text: _lowStockThreshold.round().toString());
    bool tempInclusive = _taxInclusive;
    bool tempAlertEnabled = _lowStockAlertEnabled;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppTheme.outlineVariant),
          ),
          title: Row(
            children: [
              _buildIconBadge(Icons.percent_rounded, AppTheme.secondary),
              const SizedBox(width: 10),
              Text(
                'Tax & Inventory Rules',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GST TAX RATES (%)',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.outline,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _buildNumberInput('SGST (%)', sgstCtrl)),
                    const SizedBox(width: 8),
                    Expanded(child: _buildNumberInput('CGST (%)', cgstCtrl)),
                    const SizedBox(width: 8),
                    Expanded(child: _buildNumberInput('IGST (%)', igstCtrl)),
                  ],
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Prices Include Tax',
                    style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: Text(
                    'Tax is included in listed item prices',
                    style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline),
                  ),
                  value: tempInclusive,
                  onChanged: (val) {
                    setModalState(() => tempInclusive = val);
                  },
                ),
                const Divider(height: 24),
                Text(
                  'INVENTORY ALERTS',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.outline,
                  ),
                ),
                const SizedBox(height: 8),
                _buildNumberInput('Low Stock Threshold (Units)', thresholdCtrl, suffix: 'units'),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Enable Low Stock Warning',
                    style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: Text(
                    'Show warnings when item quantity drops below threshold',
                    style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline),
                  ),
                  value: tempAlertEnabled,
                  onChanged: (val) {
                    setModalState(() => tempAlertEnabled = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCEL', style: TextStyle(color: AppTheme.outline)),
            ),
            ElevatedButton(
              onPressed: () async {
                final sgstVal = double.tryParse(sgstCtrl.text) ?? 0.0;
                final cgstVal = double.tryParse(cgstCtrl.text) ?? 0.0;
                final igstVal = double.tryParse(igstCtrl.text) ?? 0.0;
                final thresholdVal = double.tryParse(thresholdCtrl.text) ?? 10.0;

                setState(() {
                  _sgst = sgstVal;
                  _cgst = cgstVal;
                  _igst = igstVal;
                  _lowStockThreshold = thresholdVal;
                  _taxInclusive = tempInclusive;
                  _lowStockAlertEnabled = tempAlertEnabled;
                });
                Navigator.pop(context);
                await _saveSettings();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('SAVE'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 3. LOCALIZATION DIALOG ──────────────────────────────────────
  void _showLocalizationDialog() {
    String tempSymbol = _currencySymbol;
    String tempPos = _currencyPosition;
    String tempDateFmt = _dateFormat;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppTheme.outlineVariant),
          ),
          title: Row(
            children: [
              _buildIconBadge(
                Icons.language_rounded,
                AppTheme.categoryBadgeText,
              ),
              const SizedBox(width: 10),
              Text(
                'Currency & Regional',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CURRENCY SYMBOL', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.outline)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['₹', '\$', '€', '£', '¥', 'AED'].map((sym) {
                    final selected = tempSymbol == sym;
                    return ChoiceChip(
                      label: Text(sym, style: TextStyle(fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
                      selected: selected,
                      selectedColor: AppTheme.primary.withValues(alpha: 0.2),
                      onSelected: (val) {
                        if (val) setModalState(() => tempSymbol = sym);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Text('CURRENCY POSITION', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.outline)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'before', label: Text('Before ($tempSymbol 100)')),
                    ButtonSegment(value: 'after', label: Text('After (100 $tempSymbol)')),
                  ],
                  selected: {tempPos},
                  onSelectionChanged: (set) {
                    setModalState(() => tempPos = set.first);
                  },
                ),
                const SizedBox(height: 16),
                Text('DATE FORMAT', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.outline)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: tempDateFmt,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: AppTheme.surfaceContainerLow,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'DD/MM/YYYY', child: Text('DD/MM/YYYY (e.g. 04/08/2026)')),
                    DropdownMenuItem(value: 'MM/DD/YYYY', child: Text('MM/DD/YYYY (e.g. 08/04/2026)')),
                    DropdownMenuItem(value: 'YYYY-MM-DD', child: Text('YYYY-MM-DD (e.g. 2026-08-04)')),
                  ],
                  onChanged: (val) {
                    if (val != null) setModalState(() => tempDateFmt = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCEL', style: TextStyle(color: AppTheme.outline)),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _currencySymbol = tempSymbol;
                  _currencyPosition = tempPos;
                  _dateFormat = tempDateFmt;
                });
                Navigator.pop(context);
                _saveSettings();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('SAVE'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 4. SECURITY DIALOG ───────────────────────────────────────────
  void _showSecurityDialog() {
    bool tempPinLock = _pinLockEnabled;
    int tempTimeout = _sessionTimeoutMinutes;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppTheme.outlineVariant),
          ),
          title: Row(
            children: [
              _buildIconBadge(Icons.security_rounded, AppTheme.primary),
              const SizedBox(width: 10),
              Text(
                'Security Settings',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Require PIN Lock on Launch', style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text('Prompt for 4-digit PIN when opening app', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
                  value: tempPinLock,
                  onChanged: (val) {
                    setModalState(() => tempPinLock = val);
                  },
                ),
                const SizedBox(height: 12),
                Text('SESSION INACTIVITY TIMEOUT', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.outline)),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: tempTimeout,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    filled: true,
                    fillColor: AppTheme.surfaceContainerLow,
                  ),
                  items: const [
                    DropdownMenuItem(value: 15, child: Text('15 Minutes')),
                    DropdownMenuItem(value: 30, child: Text('30 Minutes')),
                    DropdownMenuItem(value: 60, child: Text('1 Hour')),
                    DropdownMenuItem(value: 120, child: Text('2 Hours')),
                  ],
                  onChanged: (val) {
                    if (val != null) setModalState(() => tempTimeout = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCEL', style: TextStyle(color: AppTheme.outline)),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _pinLockEnabled = tempPinLock;
                  _sessionTimeoutMinutes = tempTimeout;
                });
                Navigator.pop(context);
                _saveSettings();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('SAVE'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 5. PRINTER & POS HARDWARE DIALOG ─────────────────────────────
  void _showPrinterDialog() {
    String tempPaper = _printerPaperSize;
    bool tempAutoPrint = _autoPrintReceipt;
    final headerCtrl = TextEditingController(text: _receiptHeader);
    final footerCtrl = TextEditingController(text: _receiptFooter);

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppTheme.outlineVariant),
          ),
          title: Row(
            children: [
              _buildIconBadge(Icons.print_rounded, AppTheme.primary),
              const SizedBox(width: 10),
              Text(
                'Printers & POS Hardware',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('RECEIPT PAPER SIZE', style: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.outline)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: '58mm', label: Text('58mm Thermal')),
                    ButtonSegment(value: '80mm', label: Text('80mm Thermal')),
                  ],
                  selected: {tempPaper},
                  onSelectionChanged: (set) {
                    setModalState(() => tempPaper = set.first);
                  },
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Auto-Print Receipt', style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text('Automatically print thermal receipt upon completed sale', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
                  value: tempAutoPrint,
                  onChanged: (val) {
                    setModalState(() => tempAutoPrint = val);
                  },
                ),
                const SizedBox(height: 12),
                _buildTextInput('Receipt Header', headerCtrl, icon: Icons.title),
                const SizedBox(height: 12),
                _buildTextInput('Receipt Footer Message', footerCtrl, icon: Icons.notes),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCEL', style: TextStyle(color: AppTheme.outline)),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _printerPaperSize = tempPaper;
                  _autoPrintReceipt = tempAutoPrint;
                  _receiptHeader = headerCtrl.text.trim();
                  _receiptFooter = footerCtrl.text.trim();
                });
                Navigator.pop(context);
                _saveSettings();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('SAVE'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── 6. BACKUP & RESTORE DIALOG ───────────────────────────────────
  void _showBackupRestoreDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.outlineVariant),
        ),
        title: Row(
          children: [
            _buildIconBadge(Icons.cloud_sync_rounded, AppTheme.secondary),
            const SizedBox(width: 10),
            Text(
              'Backup & System Data',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: const Icon(Icons.download_rounded, color: AppTheme.primary),
              title: Text('Export JSON Data Backup', style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 13)),
              subtitle: Text('Copy offline backup of store settings & cached records', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
              onTap: () async {
                Navigator.pop(dialogContext);
                final jsonStr = await DataRepository().exportBackupJson();
                if (!mounted) return;
                _showBackupPayloadDialog(jsonStr);
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.cleaning_services_rounded, color: AppTheme.error),
              title: Text('Purge Local Data Cache', style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.error)),
              subtitle: Text('Clear cached inventory & force resync from server', style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
              onTap: () async {
                Navigator.pop(dialogContext);
                await DataRepository().clearAllDiskCaches();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Local cache cleared! Resynchronizing...')),
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('CLOSE', style: TextStyle(color: AppTheme.outline)),
          ),
        ],
      ),
    );
  }

  void _showBackupPayloadDialog(String jsonStr) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.outlineVariant),
        ),
        title: Text(
          'Backup Payload Ready',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w700,
            color: AppTheme.primary,
          ),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                jsonStr,
                style: GoogleFonts.firaCode(fontSize: 11),
              ),
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: jsonStr));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Backup JSON copied to clipboard!')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('COPY TO CLIPBOARD'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('DONE'),
          ),
        ],
      ),
    );
  }

  // ─── 7. ABOUT DIALOG ──────────────────────────────────────────────
  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.outlineVariant),
        ),
        title: Row(
          children: [
            _buildIconBadge(
              Icons.info_outline_rounded,
              const Color(0xFF15803D),
            ),
            const SizedBox(width: 10),
            Text(
              'About Smart Counter',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipOval(
              child: Image.asset(
                'assets/images/app_icon.png',
                width: 64,
                height: 64,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Smart Counter POS',
              style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.primary),
            ),
            Text(
              'Version 1.2.0 (Build 20260804)',
              style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: Colors.green, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Database Service: Supabase Online',
                      style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Smart Counter is a modern retail POS and inventory system designed for high efficiency and seamless shop management.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 11, color: AppTheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // Helper Inputs
  Widget _buildTextInput(
    String label,
    TextEditingController controller, {
    int maxLines = 1,
    IconData? icon,
    bool isPhone = false,
  }) {
    final bool phoneMode = isPhone || label.toLowerCase().contains('phone');
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: phoneMode ? TextInputType.number : TextInputType.text,
      maxLength: phoneMode ? 10 : null,
      inputFormatters: phoneMode
          ? [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ]
          : null,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.inter(
          fontSize: 12.5,
          color: AppTheme.onSurfaceVariant,
        ),
        counterText: phoneMode ? '' : null,
        prefixIcon: icon != null ? Icon(icon, size: 19) : null,
        isDense: true,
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
        filled: true,
        fillColor: AppTheme.surfaceContainerLow,
      ),
    );
  }

  Widget _buildNumberInput(String label, TextEditingController controller, {String? suffix}) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.inter(
          fontSize: 12.5,
          color: AppTheme.onSurfaceVariant,
        ),
        suffixText: suffix,
        isDense: true,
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
        filled: true,
        fillColor: AppTheme.surfaceContainerLow,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[
      _buildSection(
        icon: Icons.storefront_rounded,
        title: 'Business Information',
        entries: [
          ListenableBuilder(
            listenable: BranchService(),
            builder: (context, _) {
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 58),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      _buildIconBadge(
                        Icons.store_rounded,
                        AppTheme.categoryBadgeText,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Active Branch',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                color: AppTheme.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Current outlet: ${BranchService().currentBranch}',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                color: AppTheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const BranchSelector(),
                    ],
                  ),
                ),
              );
            },
          ),
          _buildSettingItem(
            Icons.store_outlined,
            'Store Details',
            [
              _storeName,
              if (_ownerName.trim().isNotEmpty) _ownerName.trim(),
              if (_storePhone.trim().isNotEmpty) _storePhone.trim(),
            ].join(' • '),
            iconColor: AppTheme.categoryBadgeText,
            onTap: _showStoreDetailsDialog,
          ),
          _buildSettingItem(
            Icons.storefront_rounded,
            'Branch Management',
            'Add, Edit, or Switch store outlet locations',
            iconColor: AppTheme.primary,
            onTap: () => context.push('/settings/branches'),
          ),
        ],
      ),
      _buildSection(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Account & Payments',
        entries: [
          _buildSettingItem(
            Icons.qr_code_2_rounded,
            'Merchant UPI & Payment Gateway',
            'VPA: $_merchantUpiId • Default: $_defaultPaymentMethod',
            iconColor: const Color(0xFF15803D),
            badgeText: _gatewayStatus,
            badgePositive: _gatewayStatus.toUpperCase() == 'ACTIVE',
            onTap: _showAccountAndPaymentDialog,
          ),
          _buildSettingItem(
            Icons.account_balance_rounded,
            'Settlement Bank Account',
            '$_bankName (${_accountNumber.length > 4 ? "...${_accountNumber.substring(_accountNumber.length - 4)}" : _accountNumber}) • IFSC: $_ifscCode',
            iconColor: const Color(0xFF15803D),
            onTap: _showAccountAndPaymentDialog,
          ),
        ],
      ),
      _buildSection(
        icon: Icons.percent_rounded,
        title: 'Tax & Inventory Rules',
        entries: [
          _buildSettingItem(
            Icons.percent_rounded,
            'Tax Rates & Stock Thresholds',
            'SGST $_sgst%, CGST $_cgst%, IGST $_igst% • Low Stock: ${_lowStockThreshold.round()} units',
            iconColor: AppTheme.secondary,
            badgeText: _lowStockAlertEnabled ? 'ALERTS ON' : 'ALERTS OFF',
            badgePositive: _lowStockAlertEnabled,
            onTap: _showTaxAndStockDialog,
          ),
        ],
      ),
      _buildSection(
        icon: Icons.devices_other_rounded,
        title: 'Regional & POS Hardware',
        entries: [
          _buildSettingItem(
            Icons.language_rounded,
            'Currency & Format',
            'Currency: $_currencySymbol ($_currencyPosition) • Date: $_dateFormat',
            iconColor: AppTheme.categoryBadgeText,
            onTap: _showLocalizationDialog,
          ),
          _buildSettingItem(
            Icons.print_rounded,
            'Printers & POS Hardware',
            'Thermal Paper: $_printerPaperSize • Auto-print: ${_autoPrintReceipt ? "ON" : "OFF"}',
            iconColor: AppTheme.primary,
            badgeText: _autoPrintReceipt ? 'AUTO ON' : 'MANUAL',
            badgePositive: _autoPrintReceipt,
            onTap: _showPrinterDialog,
          ),
        ],
      ),
      _buildSection(
        icon: Icons.shield_outlined,
        title: 'Users & Security',
        entries: [
          _buildSettingItem(
            Icons.people_rounded,
            'User Management & Access Control',
            'Verify staff, assign branch outlets, manage roles & audit logs',
            iconColor: AppTheme.categoryBadgeText,
            onTap: () => context.push('/settings/users'),
          ),
          _buildSettingItem(
            Icons.security_rounded,
            'Security & Access',
            'PIN Lock: ${_pinLockEnabled ? "ENABLED" : "DISABLED"} • Timeout: $_sessionTimeoutMinutes mins',
            iconColor: AppTheme.primary,
            badgeText: _pinLockEnabled ? 'PIN ON' : 'PIN OFF',
            badgePositive: _pinLockEnabled,
            onTap: _showSecurityDialog,
          ),
        ],
      ),
      _buildSection(
        icon: Icons.settings_suggest_outlined,
        title: 'System & Backup',
        entries: [
          _buildSettingItem(
            Icons.cloud_sync_rounded,
            'Backup & Data Export',
            'Export JSON backup payload and purge offline cache',
            iconColor: AppTheme.secondary,
            onTap: _showBackupRestoreDialog,
          ),
          _buildSettingItem(
            Icons.info_outline_rounded,
            'About & System Status',
            'Version 1.2.0 • Supabase Connection Active',
            iconColor: const Color(0xFF15803D),
            badgeText: 'ONLINE',
            badgePositive: true,
            onTap: _showAboutDialog,
          ),
        ],
      ),
    ];

    return Skeletonizer(
      enabled: _isLoading,
      containersColor: AppTheme.outline,
      effect: ShimmerEffect(
        baseColor: AppTheme.surfaceContainerHighest,
        highlightColor: AppTheme.surfaceContainer,
      ),
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
            tooltip: 'Back',
            onPressed: () => context.pop(),
          ),
          title: Text(
            'SETTINGS',
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: AppTheme.primary,
              letterSpacing: 2.0,
            ),
          ),
          actions: [
            IconButton(
              onPressed: _syncRemoteSettings,
              icon: const Icon(Icons.refresh_rounded, color: AppTheme.primary),
              tooltip: 'Refresh Settings',
            ),
            IconButton(
              onPressed: () => context.push('/settings/users'),
              icon: const Icon(Icons.people_alt_outlined, color: AppTheme.primary),
              tooltip: 'User Management',
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _syncRemoteSettings,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int i = 0; i < sections.length; i++) ...[
                  if (i > 0) const SizedBox(height: 18),
                  sections[i],
                ],
                const SizedBox(height: 24),
                _buildSignOutButton(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSignOutButton() {
    return InkWell(
      onTap: () {
        _cachedSettings = null;
        AuthProvider.of(context).logout();
        context.go('/login');
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF5F5),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFEE2E2)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.logout_rounded, color: AppTheme.error, size: 20),
            const SizedBox(width: 8),
            Text(
              'Sign Out',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppTheme.error,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconBadge(IconData icon, Color iconColor) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Icon(icon, color: iconColor, size: 19),
    );
  }

  Widget _buildSection({
    required IconData icon,
    required String title,
    required List<Widget> entries,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 19, color: AppTheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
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
          clipBehavior: Clip.antiAlias,
          child: Column(children: entries),
        ),
      ],
    );
  }

  Widget _buildSettingItem(
    IconData icon,
    String title,
    String subtitle, {
    Color iconColor = AppTheme.primary,
    String? badgeText,
    bool badgePositive = true,
    VoidCallback? onTap,
  }) {
    final Color pillBg = badgePositive
        ? const Color(0xFFDCFCE7)
        : AppTheme.surfaceContainerLow;
    final Color pillBorder = badgePositive
        ? const Color(0xFFBBF7D0)
        : AppTheme.outlineVariant;
    final Color pillFg = badgePositive
        ? const Color(0xFF15803D)
        : AppTheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              _buildIconBadge(icon, iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                        if (badgeText != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: pillBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: pillBorder),
                            ),
                            child: Text(
                              badgeText,
                              style: GoogleFonts.inter(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: pillFg,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppTheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/bill_attachment_viewer_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/ledger_header_bar.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_details_dialog.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_edit_dialog.dart';

class SupplierScreen extends StatefulWidget {
  const SupplierScreen({super.key});

  @override
  State<SupplierScreen> createState() => _SupplierScreenState();
}

class _SupplierScreenState extends State<SupplierScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {});
    });
    // Ensure both suppliers and purchases are fetched
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PurchaseBloc>().add(const FetchSuppliers());
      context.read<PurchaseBloc>().add(const FetchPurchases());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kLedgerHeaderColor,
      body: Column(
        children: [
          LedgerHeaderBar(
            title: 'Suppliers',
            icon: Icons.storefront_rounded,
            actions: [
              IconButton(
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: kLedgerHeaderActionColor,
                ),
                tooltip: 'Refresh',
                onPressed: () {
                  context.read<PurchaseBloc>().add(const FetchSuppliers());
                  context.read<PurchaseBloc>().add(const FetchPurchases());
                },
              ),
            ],
          ),
          LedgerRoundedBody(
            child: BlocBuilder<PurchaseBloc, PurchaseState>(
              builder: (context, state) {
                final allSuppliers = state.suppliers;
                final allPurchases = state.purchases;
                final query = _searchController.text.trim().toLowerCase();
                final filtered = query.isEmpty
                    ? List<dynamic>.from(allSuppliers)
                    : allSuppliers.where((s) {
                        final business = _supplierBusinessName(s).toLowerCase();
                        final name = (s['name'] ?? '').toString().toLowerCase();
                        final phone =
                            (s['phone'] ?? '').toString().toLowerCase();
                        final gstin =
                            (s['gstin'] ?? '').toString().toLowerCase();
                        final address =
                            (s['address'] ?? '').toString().toLowerCase();
                        final email =
                            (s['email'] ?? '').toString().toLowerCase();
                        return business.contains(query) ||
                            name.contains(query) ||
                            phone.contains(query) ||
                            gstin.contains(query) ||
                            address.contains(query) ||
                            email.contains(query);
                      }).toList();
                final suppliers = filtered
                  ..sort(
                    (a, b) => _supplierDisplayTitle(a)
                        .toLowerCase()
                        .compareTo(_supplierDisplayTitle(b).toLowerCase()),
                  );

                return RefreshIndicator(
                  onRefresh: () async {
                    context.read<PurchaseBloc>().add(const FetchSuppliers());
                    context.read<PurchaseBloc>().add(const FetchPurchases());
                  },
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20.0),
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHeader(context, allSuppliers.length),
                        const SizedBox(height: 20),
                        if (allSuppliers.isEmpty)
                          _buildEmptyState()
                        else if (suppliers.isEmpty)
                          _buildNoSearchResults()
                        else
                          _buildSupplierList(context, suppliers, allPurchases),
                        const SizedBox(height: 36),
                        _buildAnalysisSection(
                          context,
                          allSuppliers,
                          allPurchases,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoSearchResults() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(36),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 40, color: AppTheme.outline),
          const SizedBox(height: 12),
          Text(
            'No matching suppliers found',
            style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.onSurface),
          ),
          const SizedBox(height: 4),
          Text(
            'Try searching by business name, name, address, GSTIN, or phone.',
            style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _searchController.clear(),
            icon: const Icon(Icons.clear, size: 16),
            label: const Text('Clear Search'),
            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.primary),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(48),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(Icons.business_outlined, size: 56, color: AppTheme.outline),
          const SizedBox(height: 16),
          Text(
            'No suppliers yet',
            style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.onSurface),
          ),
          const SizedBox(height: 6),
          Text(
            'Onboard your first vendor partner to start procurement.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(color: AppTheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showSupplierFormDialog(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add Supplier'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
            ),
          ),
        ],
      ),
    );
  }

  void _showSupplierFormDialog(BuildContext context, {Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final nameController = TextEditingController(text: existing?['name']?.toString() ?? '');
    final businessNameController = TextEditingController(text: existing?['businessName'] ?? existing?['business_name'] ?? '');
    final contactPersonController = TextEditingController(text: existing?['contactPerson'] ?? existing?['contact_person'] ?? '');
    final phoneController = TextEditingController(text: existing?['phone']?.toString() ?? '');
    final emailController = TextEditingController(text: existing?['email']?.toString() ?? '');
    final gstinController = TextEditingController(text: existing?['gstin']?.toString() ?? '');
    final addressController = TextEditingController(text: existing?['address']?.toString() ?? '');
    final stateController = TextEditingController(text: existing?['state']?.toString() ?? '');
    final stateCodeController = TextEditingController(
      text: (existing?['stateCode'] ?? existing?['state_code'] ?? '').toString(),
    );
    final openingBalanceController = TextEditingController(text: existing?['openingBalance']?.toString() ?? '0');
    final paymentTermsController = TextEditingController(text: existing?['paymentTerms'] ?? existing?['payment_terms'] ?? '');
    final notesController = TextEditingController(text: existing?['notes']?.toString() ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isEdit ? 'Edit Supplier' : 'Add New Supplier',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: AppTheme.primary),
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Supplier Name *',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: businessNameController,
                  decoration: const InputDecoration(
                    labelText: 'Business / Company Name',
                    prefixIcon: Icon(Icons.business_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: contactPersonController,
                        decoration: const InputDecoration(
                          labelText: 'Contact Person',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Phone / Mobile',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Address',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: gstinController,
                        decoration: const InputDecoration(
                          labelText: 'GSTIN Number',
                          prefixIcon: Icon(Icons.receipt_long_outlined),
                          hintText: '07AAAAA0000A1Z5',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: addressController,
                  decoration: const InputDecoration(
                    labelText: 'Address / Market',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: stateController,
                        decoration: const InputDecoration(
                          labelText: 'State',
                          prefixIcon: Icon(Icons.map_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: stateCodeController,
                        decoration: const InputDecoration(
                          labelText: 'State Code',
                          hintText: 'e.g. 18',
                          prefixIcon: Icon(Icons.pin_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: openingBalanceController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Opening Balance (₹)',
                          prefixIcon: Icon(Icons.currency_rupee),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: paymentTermsController,
                        decoration: const InputDecoration(
                          labelText: 'Payment Terms',
                          hintText: 'e.g. Net 30, COD',
                          prefixIcon: Icon(Icons.handshake_outlined),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes / Remarks',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL', style: TextStyle(color: AppTheme.outline)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
            ),
            onPressed: () {
              if (nameController.text.trim().isNotEmpty) {
                final supplierData = {
                  'name': nameController.text.trim(),
                  'businessName': businessNameController.text.trim(),
                  'contactPerson': contactPersonController.text.trim(),
                  'phone': phoneController.text.trim(),
                  'email': emailController.text.trim(),
                  'gstin': gstinController.text.trim(),
                  'address': addressController.text.trim(),
                  'state': stateController.text.trim(),
                  'stateCode': stateCodeController.text.trim(),
                  'openingBalance': double.tryParse(openingBalanceController.text.trim()) ?? 0.0,
                  'paymentTerms': paymentTermsController.text.trim(),
                  'notes': notesController.text.trim(),
                };

                if (isEdit) {
                  context.read<PurchaseBloc>().add(
                        UpdateSupplierOrder(
                          id: existing['id'].toString(),
                          supplier: supplierData,
                        ),
                      );
                } else {
                  context.read<PurchaseBloc>().add(AddSupplier(supplier: supplierData));
                }

                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isEdit
                          ? 'Supplier "${nameController.text.trim()}" updated successfully.'
                          : 'Supplier "${nameController.text.trim()}" saved successfully.',
                    ),
                  ),
                );
              }
            },
            child: Text(isEdit ? 'UPDATE' : 'SAVE SUPPLIER'),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, int totalCount) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        final headerText = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'PARTNERS',
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.tertiary,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$totalCount Vendors',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Vendor Directory',
              style: GoogleFonts.rubik(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppTheme.primary,
              ),
            ),
          ],
        );

        final searchAndAdd = Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: TextField(
                  controller: _searchController,
                  style: GoogleFonts.inter(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search by Business, Name, GSTIN...',
                    hintStyle: GoogleFonts.inter(fontSize: 13, color: AppTheme.outline),
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 16),
                            onPressed: () => _searchController.clear(),
                          )
                        : null,
                    filled: true,
                    fillColor: AppTheme.surfaceContainerLowest,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppTheme.outlineVariant.withValues(alpha: 0.5)),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: () => _showSupplierFormDialog(context),
              icon: const Icon(Icons.add, size: 18),
              label: Text(
                'ADD Supplier',
                style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                padding: EdgeInsets.symmetric(horizontal: isMobile ? 12 : 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        );

        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              headerText,
              const SizedBox(height: 14),
              searchAndAdd,
            ],
          );
        } else {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: headerText),
              const SizedBox(width: 24),
              SizedBox(width: 480, child: searchAndAdd),
            ],
          );
        }
      },
    );
  }

  Widget _buildSupplierList(BuildContext context, List<dynamic> suppliers, List<dynamic> allPurchases) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: suppliers.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final s = suppliers[index];
        return _buildCompactSupplierListItem(context, s, allPurchases);
      },
    );
  }

  String _supplierBusinessName(dynamic s) {
    return (s?['businessName'] ?? s?['business_name'] ?? '').toString().trim();
  }

  String _supplierDisplayTitle(dynamic s) {
    final business = _supplierBusinessName(s);
    if (business.isNotEmpty) return business;
    final name = (s?['name'] ?? '').toString().trim();
    return name.isNotEmpty ? name : 'Unnamed Supplier';
  }

  Widget _buildCompactSupplierListItem(BuildContext context, dynamic s, List<dynamic> allPurchases) {
    final String name = (s['name'] ?? '').toString().trim();
    final String businessName = _supplierBusinessName(s);
    final String displayTitle = _supplierDisplayTitle(s);
    final bool showContactSubline = businessName.isNotEmpty &&
        name.isNotEmpty &&
        name.toLowerCase() != businessName.toLowerCase();
    final String address = (s['address'] != null && s['address'].toString().trim().isNotEmpty)
        ? s['address'].toString().trim()
        : '';
    final String gstin = (s['gstin'] != null && s['gstin'].toString().trim().isNotEmpty)
        ? s['gstin'].toString().trim()
        : 'N/A';
    final String balance = '₹ 0.00';

    // Find purchase orders associated with this supplier
    final supplierPurchases = _purchasesForSupplier(s, allPurchases);

    return Material(
      color: AppTheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showSupplierDetailsSheet(context, s, supplierPurchases),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              // Icon Avatar
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Center(
                  child: Icon(
                    _getSupplierIcon(displayTitle),
                    size: 22,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              // Business/Company Name, Contact, Address, GSTIN
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Row 1: Business/Company Name + Active chip
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayTitle,
                            style: GoogleFonts.manrope(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.tertiaryFixed,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'ACTIVE',
                            style: GoogleFonts.inter(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.onTertiaryFixed,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (showContactSubline) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.person_outline, size: 13, color: AppTheme.outline),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              name,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 3),
                    // Row 2: Address & GSTIN
                    Row(
                      children: [
                        if (address.isNotEmpty) ...[
                          const Icon(Icons.location_on_outlined, size: 13, color: AppTheme.outline),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              address,
                              style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('•', style: TextStyle(color: AppTheme.outline, fontSize: 10)),
                          const SizedBox(width: 8),
                        ],
                        const Icon(Icons.badge_outlined, size: 13, color: AppTheme.outline),
                        const SizedBox(width: 3),
                        Text(
                          'GSTIN: $gstin',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: AppTheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Balance
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'BALANCE',
                    style: GoogleFonts.inter(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.outline,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    balance,
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, size: 18, color: AppTheme.outline),
            ],
          ),
        ),
      ),
    );
  }

  List<dynamic> _purchasesForSupplier(dynamic supplier, List<dynamic> allPurchases) {
    final String id = supplier?['id']?.toString() ?? '';
    final String name = (supplier?['name'] ?? '').toString().trim().toLowerCase();
    final String businessName = _supplierBusinessName(supplier).toLowerCase();
    return allPurchases.where((p) {
      final pSuppId = p['supplierId']?.toString();
      final pSuppName = p['supplierName']?.toString().toLowerCase().trim();
      return (id.isNotEmpty && pSuppId == id) ||
          (pSuppName != null &&
              ((name.isNotEmpty && pSuppName == name) ||
                  (businessName.isNotEmpty && pSuppName == businessName)));
    }).toList();
  }

  void _showSupplierDetailsSheet(BuildContext context, dynamic s, List<dynamic> purchases) {
    final purchaseBloc = context.read<PurchaseBloc>();
    final router = GoRouter.maybeOf(context);
    final supplierId = s['id']?.toString();

    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (pageContext) => BlocProvider<PurchaseBloc>.value(
          value: purchaseBloc,
          child: BlocBuilder<PurchaseBloc, PurchaseState>(
            builder: (blocContext, state) {
              dynamic currentSupplier = s;
              if (supplierId != null) {
                for (final item in state.suppliers) {
                  if (item['id']?.toString() == supplierId) {
                    currentSupplier = item;
                    break;
                  }
                }
              }
              final currentPurchases = state.purchases.isNotEmpty
                  ? _purchasesForSupplier(currentSupplier, state.purchases)
                  : purchases;

              final String name = currentSupplier['name']?.toString() ?? 'Supplier';
              final String businessName = _supplierBusinessName(currentSupplier);
              final String displayTitle = _supplierDisplayTitle(currentSupplier);
              final String phone = currentSupplier['phone']?.toString() ?? '';
              final String email = currentSupplier['email']?.toString() ?? '';
              final String address = currentSupplier['address']?.toString() ?? '';
              final String stateName = currentSupplier['state']?.toString() ?? '';
              final String stateCode =
                  (currentSupplier['stateCode'] ?? currentSupplier['state_code'] ?? '')
                      .toString()
                      .trim();
              final String gstin = currentSupplier['gstin']?.toString() ?? '';
              final String notes = (currentSupplier['notes'] ?? '').toString().trim();
              final String? notesLink = RegExp(r'https?://\S+', caseSensitive: false)
                  .firstMatch(notes)
                  ?.group(0);
              final double totalPurchasesAmount = currentPurchases.fold<double>(
                0.0,
                (sum, p) =>
                    sum + (double.tryParse(p['grandTotal']?.toString() ?? '0') ?? 0.0),
              );

              return Scaffold(
                backgroundColor: AppTheme.background,
                body: SafeArea(
                  child: Column(
                    children: [
                      // Header matching supplier detail style
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        color: AppTheme.surfaceContainerLowest,
                        child: Row(
                          children: [
                            IconButton(
                              icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.primary),
                              tooltip: 'Back to Suppliers',
                              onPressed: () => Navigator.of(pageContext).pop(),
                            ),
                            const SizedBox(width: 4),
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                _getSupplierIcon(displayTitle),
                                color: AppTheme.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayTitle,
                                    style: GoogleFonts.manrope(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    businessName.isNotEmpty &&
                                            name.isNotEmpty &&
                                            name.toLowerCase() != businessName.toLowerCase()
                                        ? 'Supplier: $name'
                                        : 'Supplier Overview',
                                    style: GoogleFonts.inter(
                                      fontSize: 11,
                                      color: AppTheme.outline,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, color: AppTheme.onSurfaceVariant),
                              tooltip: 'Close',
                              onPressed: () => Navigator.of(pageContext).pop(),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            // Top Quick Summary Cards
                            Row(
                              children: [
                                Expanded(
                                  child: _buildMetricTile(
                                    'Balance Due',
                                    '₹ 0.00',
                                    AppTheme.primary,
                                    Icons.account_balance_wallet_outlined,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildMetricTile(
                                    'Total Orders',
                                    '${currentPurchases.length}',
                                    AppTheme.secondary,
                                    Icons.receipt_long_outlined,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildMetricTile(
                                    'Total Spend',
                                    '₹${NumberFormat('#,###').format(totalPurchasesAmount)}',
                                    AppTheme.primary,
                                    Icons.payments_outlined,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            // Business & Contact Details Card
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceContainerLowest,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppTheme.outlineVariant.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Business & Contact Info',
                                        style: GoogleFonts.manrope(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.onSurface,
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _showSupplierFormDialog(
                                          blocContext,
                                          existing: currentSupplier,
                                        ),
                                        icon: const Icon(Icons.edit_outlined, size: 14),
                                        label: const Text('Edit'),
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 20),
                                  if (businessName.isNotEmpty) ...[
                                    _buildInfoRow(
                                      Icons.business_outlined,
                                      'Business / Company',
                                      businessName,
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  _buildInfoRow(
                                    Icons.person_outline,
                                    'Supplier Name',
                                    name.isNotEmpty ? name : 'Not specified',
                                  ),
                                  const SizedBox(height: 10),
                                  _buildInfoRow(
                                    Icons.location_on_outlined,
                                    'Address',
                                    address.isNotEmpty ? address : 'No address provided',
                                  ),
                                  if (stateName.isNotEmpty || stateCode.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    _buildInfoRow(
                                      Icons.map_outlined,
                                      'State & State Code',
                                      [
                                        if (stateName.isNotEmpty) stateName,
                                        if (stateCode.isNotEmpty) 'Code: $stateCode',
                                      ].join(' • '),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  _buildInfoRow(
                                    Icons.badge_outlined,
                                    'GSTIN',
                                    gstin.isNotEmpty ? gstin : 'Not registered',
                                    copyable: gstin.isNotEmpty,
                                    rowContext: blocContext,
                                  ),
                                  const SizedBox(height: 10),
                                  _buildInfoRow(
                                    Icons.phone_outlined,
                                    'Phone',
                                    phone.isNotEmpty ? phone : 'No phone provided',
                                    copyable: phone.isNotEmpty,
                                    rowContext: blocContext,
                                  ),
                                  if (email.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    _buildInfoRow(
                                      Icons.email_outlined,
                                      'Email',
                                      email,
                                      copyable: true,
                                      rowContext: blocContext,
                                    ),
                                  ],
                                  if (notes.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    _buildInfoRow(
                                      Icons.notes_outlined,
                                      'Notes / Remarks',
                                      notes,
                                      copyable: true,
                                      linkUrl: notesLink,
                                      rowContext: blocContext,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),

                            // Actions Button Row
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.of(pageContext).pop();
                                      router?.push('/purchase/new');
                                    },
                                    icon: const Icon(Icons.add_shopping_cart, size: 18),
                                    label: const Text('New Purchase Order'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.primary,
                                      foregroundColor: AppTheme.onPrimary,
                                      padding: const EdgeInsets.symmetric(vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                  ),
                                ),
                                if (phone.isNotEmpty) ...[
                                  const SizedBox(width: 12),
                                  IconButton.filled(
                                    style: IconButton.styleFrom(
                                      backgroundColor: AppTheme.surfaceContainerHigh,
                                      foregroundColor: AppTheme.primary,
                                      padding: const EdgeInsets.all(14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(Icons.phone),
                                    tooltip: 'Copy Phone Number',
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: phone));
                                      ScaffoldMessenger.of(blocContext).showSnackBar(
                                        SnackBar(
                                          content: Text('Copied $phone to clipboard'),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 24),

                            // Purchase Orders & Bills Section
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Purchase Orders & Bills (${currentPurchases.length})',
                                  style: GoogleFonts.manrope(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            if (currentPurchases.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(32),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceContainerLowest,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppTheme.outlineVariant.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.receipt_long_outlined,
                                      size: 44,
                                      color: AppTheme.outline,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'No purchase orders recorded yet',
                                      style: GoogleFonts.manrope(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Create your first purchase order to track inventory acquisition and bills.',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.inter(
                                        fontSize: 12,
                                        color: AppTheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: currentPurchases.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, idx) {
                                  final p = currentPurchases[idx];
                                  return _buildPurchaseOrderCard(
                                    blocContext,
                                    p,
                                    onInitiateReturn: (purchaseId) {
                                      Navigator.of(pageContext).pop();
                                      router?.push(
                                        '/purchase/returns/new/$purchaseId',
                                      );
                                    },
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMetricTile(String title, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.outline),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 16, color: color),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    IconData icon,
    String label,
    String value, {
    bool copyable = false,
    String? linkUrl,
    BuildContext? rowContext,
  }) {
    final targetContext = rowContext ?? context;

    void copyValue() {
      Clipboard.setData(ClipboardData(text: value));
      ScaffoldMessenger.maybeOf(targetContext)?.showSnackBar(
        SnackBar(content: Text('Copied $value to clipboard')),
      );
    }

    Future<void> openOrCopy() async {
      if (linkUrl != null) {
        final uri = Uri.tryParse(linkUrl);
        if (uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return;
        }
      }
      copyValue();
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppTheme.outline),
        const SizedBox(width: 10),
        SizedBox(
          width: 92,
          child: Text(label, style: GoogleFonts.inter(fontSize: 12, color: AppTheme.outline, fontWeight: FontWeight.w500)),
        ),
        Expanded(
          child: (linkUrl != null || copyable)
              ? InkWell(
                  onTap: linkUrl != null ? openOrCopy : copyValue,
                  borderRadius: BorderRadius.circular(4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        child: Text(
                          value,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: linkUrl != null ? const Color(0xFF1D4ED8) : AppTheme.onSurface,
                            fontWeight: FontWeight.w600,
                            decoration: linkUrl != null ? TextDecoration.underline : null,
                          ),
                        ),
                      ),
                      if (linkUrl != null) ...[
                        const SizedBox(width: 4),
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Icon(
                            Icons.open_in_new_rounded,
                            size: 13,
                            color: Color(0xFF1D4ED8),
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              : Text(
                  value,
                  style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurface, fontWeight: FontWeight.w600),
                ),
        ),
        if (copyable)
          InkWell(
            onTap: copyValue,
            borderRadius: BorderRadius.circular(4),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Icon(Icons.copy_rounded, size: 14, color: AppTheme.outline),
            ),
          ),
      ],
    );
  }

  Widget _buildPurchaseOrderCard(
    BuildContext context,
    dynamic p, {
    ValueChanged<String>? onInitiateReturn,
  }) {
    final purchaseMap = p is Map
        ? Map<String, dynamic>.from(p)
        : <String, dynamic>{};
    final String poNumber = purchaseMap['purchaseNumber']?.toString() ?? 'PO-Unknown';
    final rawDate = purchaseMap['date'] ?? purchaseMap['createdAt'];
    final date = rawDate != null ? (DateTime.tryParse(rawDate.toString())?.toLocal() ?? DateTime.now()) : DateTime.now();
    final String formattedDate = DateFormat('dd MMM yyyy, hh:mm a').format(date);
    final String grandTotal = '₹${NumberFormat('#,###.00').format(double.tryParse(purchaseMap['grandTotal']?.toString() ?? '0') ?? 0.0)}';
    final String status = purchaseMap['status']?.toString() ?? 'Received';
    final String paymentMethod = purchaseMap['paymentMethod']?.toString() ?? 'Cash';
    final String billUrl = purchaseMap['billUrl']?.toString() ?? '';
    final bool isPdf = billUrl.isNotEmpty && isPdfAttachment(billUrl);
    final List<dynamic> items = purchaseMap['items'] as List<dynamic>? ?? [];

    return Material(
      color: AppTheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showPurchaseDetailsDialog(
          context,
          purchaseMap,
          onInitiateReturn: onInitiateReturn,
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.outlineVariant.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.receipt_outlined, size: 16, color: AppTheme.primary),
                      const SizedBox(width: 6),
                      Text(poNumber, style: GoogleFonts.manrope(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.primary)),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _getStatusBg(status),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          status.toUpperCase(),
                          style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: _getStatusText(status)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.outline),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(formattedDate, style: GoogleFonts.inter(fontSize: 11, color: AppTheme.outline)),
                  Text(grandTotal, style: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.primary)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Mode: $paymentMethod • ${items.length} items',
                      style: GoogleFonts.inter(fontSize: 12, color: AppTheme.onSurfaceVariant),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (billUrl.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => showBillAttachmentViewerDialog(
                            context,
                            url: billUrl,
                            title: 'Bill / Invoice ($poNumber)',
                          ),
                          icon: Icon(
                            isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                            size: 14,
                            color: isPdf ? Colors.red.shade700 : AppTheme.secondary,
                          ),
                          label: Text(
                            isPdf ? 'View PDF' : 'View Bill',
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.secondary,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      TextButton.icon(
                        onPressed: () => showPurchaseEditDialog(context, purchaseMap),
                        icon: const Icon(Icons.edit_outlined, size: 14),
                        label: const Text('Edit', style: TextStyle(fontSize: 12)),
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getStatusBg(String status) {
    switch (status.toLowerCase()) {
      case 'received':
        return AppTheme.tertiaryFixed;
      case 'in transit':
        return AppTheme.secondaryContainer;
      case 'pending':
        return AppTheme.surfaceContainerHigh;
      default:
        return AppTheme.surfaceContainerLow;
    }
  }

  Color _getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'received':
        return AppTheme.onTertiaryFixed;
      case 'in transit':
        return AppTheme.onSecondaryContainer;
      default:
        return AppTheme.onSurfaceVariant;
    }
  }

  IconData _getSupplierIcon(String name) {
    if (name.contains('Textile')) return Icons.factory;
    if (name.contains('Hub')) return Icons.precision_manufacturing;
    if (name.contains('Ltd')) return Icons.style;
    return Icons.business;
  }

  Widget _buildAnalysisSection(BuildContext context, List<dynamic> suppliers, List<dynamic> purchases) {
    final double totalSpend = purchases.fold<double>(
      0.0,
      (sum, p) => sum + (double.tryParse(p['grandTotal']?.toString() ?? '0') ?? 0.0),
    );

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isMobile = constraints.maxWidth < 800;
          Widget left = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Supply Chain Insight', style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.primary)),
              const SizedBox(height: 8),
              Text('Visual breakdown of vendor activity and procurement performance.', style: GoogleFonts.inter(fontSize: 13, color: AppTheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              _buildInsightRow(AppTheme.primary, '${suppliers.length} Total Registered Vendors'),
              const SizedBox(height: 10),
              _buildInsightRow(AppTheme.secondary, '₹${NumberFormat('#,###').format(totalSpend)} Total Procurement Volume'),
            ],
          );

          Widget right = Row(
            children: [
              Expanded(child: _buildMetricCard('Vendors', suppliers.length.toString(), AppTheme.primary)),
              const SizedBox(width: 10),
              Expanded(child: _buildMetricCard('Orders', purchases.length.toString(), AppTheme.secondary)),
              const SizedBox(width: 10),
              Expanded(child: _buildMetricCard('Dues', '₹ 0', AppTheme.onSurfaceVariant)),
            ],
          );

          if (isMobile) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [left, const SizedBox(height: 20), right]);
          } else {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 1, child: left),
                const SizedBox(width: 32),
                Expanded(flex: 1, child: right),
              ],
            );
          }
        },
      ),
    );
  }

  Widget _buildInsightRow(Color color, String text) {
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600))),
      ],
    );
  }

  Widget _buildMetricCard(String title, String value, Color valueColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(title.toUpperCase(), style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.outline, letterSpacing: 0.8)),
          const SizedBox(height: 4),
          Text(value, style: GoogleFonts.manrope(fontSize: 18, fontWeight: FontWeight.w900, color: valueColor)),
        ],
      ),
    );
  }
}

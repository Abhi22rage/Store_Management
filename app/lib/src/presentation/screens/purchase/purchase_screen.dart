import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_bloc.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_event.dart';
import 'package:smart_store/src/presentation/screens/purchase/bloc/purchase_state.dart';
import 'package:smart_store/src/presentation/screens/purchase/widgets/purchase_stat_card.dart';

class PurchaseScreen extends StatefulWidget {
  const PurchaseScreen({super.key});

  @override
  State<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends State<PurchaseScreen> {
  @override
  void initState() {
    super.initState();
    _refreshData();
  }

  void _refreshData() {
    context.read<PurchaseBloc>().add(const FetchPurchases(forceRefresh: true));
    context.read<PurchaseBloc>().add(const FetchSuppliers(forceRefresh: true));
    context.read<PurchaseBloc>().add(const FetchPurchaseDashboardStatsEvent());
    context.read<PurchaseBloc>().add(
      const FetchStockMovementsEvent(forceRefresh: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: Text(
          'PURCHASE & INVENTORY',
          style: GoogleFonts.inter(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: AppTheme.primary,
            letterSpacing: 1.5,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.primary),
            tooltip: 'Refresh Dashboard',
            onPressed: _refreshData,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: AppTheme.primary),
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/purchase/new'),
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.onPrimary,
        icon: const Icon(Icons.add),
        label: Text(
          'New Purchase',
          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () async => _refreshData(),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderBanner(),
              const SizedBox(height: 14),
              _buildSummaryCards(),
              const SizedBox(height: 18),
              _buildSectionHeader(
                icon: Icons.grid_view_rounded,
                title: 'Purchase Module Sections',
                countLabel: '7 sections',
              ),
              const SizedBox(height: 10),
              _buildSectionNavigationGrid(context),
              const SizedBox(height: 20),
              _buildRecentOrdersSection(context),
              const SizedBox(height: 88),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String countLabel,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: AppTheme.primary),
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
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.outlineVariant),
          ),
          child: Text(
            countLabel,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderBanner() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 850;

        final textColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Purchase & Stock Operations',
              style: GoogleFonts.outfit(
                fontSize: isDesktop ? 21 : 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Manage supplier orders, manual adjustments, returns, and inventory audit logs.',
              style: GoogleFonts.inter(
                fontSize: 12.5,
                color: AppTheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        );

        final actionButtons = Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: isDesktop ? WrapAlignment.end : WrapAlignment.start,
          children: [
            _QuickActionPill(
              icon: Icons.document_scanner_rounded,
              label: 'Upload Bill (AI OCR)',
              backgroundColor: const Color(0xFFFFFBEB),
              borderColor: const Color(0xFFFDE68A),
              iconColor: AppTheme.secondary,
              textColor: const Color(0xFF92400E),
              onTap: () => context.push('/purchase/bill-upload'),
            ),
            _QuickActionPill(
              icon: Icons.tune_rounded,
              label: 'Manual Stock',
              backgroundColor: AppTheme.surfaceContainerLow,
              borderColor: AppTheme.outlineVariant,
              iconColor: const Color(0xFF0F766E),
              textColor: AppTheme.primary,
              onTap: () => context.push('/purchase/manual-stock'),
            ),
            _QuickActionPill(
              icon: Icons.swap_horiz_rounded,
              label: 'Branch Transfer',
              backgroundColor: AppTheme.surfaceContainerLow,
              borderColor: AppTheme.outlineVariant,
              iconColor: AppTheme.categoryBadgeText,
              textColor: AppTheme.primary,
              onTap: () => context.push('/purchase/stock-transfer'),
            ),
            _QuickActionPill(
              icon: Icons.add_shopping_cart_rounded,
              label: 'Add Purchase',
              backgroundColor: AppTheme.primary,
              borderColor: AppTheme.primary,
              iconColor: Colors.white,
              textColor: Colors.white,
              onTap: () => context.push('/purchase/new'),
            ),
          ],
        );

        return Container(
          padding: EdgeInsets.all(isDesktop ? 20 : 16),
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
          child: isDesktop
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 2, child: textColumn),
                    const SizedBox(width: 20),
                    Flexible(flex: 3, child: actionButtons),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    textColumn,
                    const SizedBox(height: 14),
                    actionButtons,
                  ],
                ),
        );
      },
    );
  }

  Widget _buildSummaryCards() {
    return BlocBuilder<PurchaseBloc, PurchaseState>(
      builder: (context, state) {
        final stats = state.dashboardStats;
        final totalPurchases =
            (stats['totalPurchases'] as num?)?.toDouble() ?? 0.0;
        final todayPurchases =
            (stats['todayPurchases'] as num?)?.toDouble() ?? 0.0;
        final monthlyPurchases =
            (stats['monthlyPurchases'] as num?)?.toDouble() ?? 0.0;
        final pendingBills = (stats['pendingBills'] as num?)?.toInt() ?? 0;
        final numberFmt = NumberFormat('#,##0');

        final cards = [
          PurchaseStatCard(
            title: 'Total Purchases',
            value: '₹${numberFmt.format(totalPurchases.round())}',
            subtitle: 'All-time gross',
            icon: Icons.payments_outlined,
            iconColor: AppTheme.categoryBadgeText,
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFBFDBFE),
            borderWidth: 2.0,
            valueColor: AppTheme.primary,
            subtitleColor: AppTheme.categoryBadgeText,
            centered: true,
            uppercaseTitle: false,
          ),
          PurchaseStatCard(
            title: "Today's Purchases",
            value: '₹${numberFmt.format(todayPurchases.round())}',
            subtitle: 'Recorded today',
            icon: Icons.today_outlined,
            iconColor: AppTheme.categoryBadgeText,
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFBBF7D0),
            borderWidth: 2.0,
            valueColor: const Color(0xFF15803D),
            subtitleColor: const Color(0xFF15803D),
            centered: true,
            uppercaseTitle: false,
          ),
          PurchaseStatCard(
            title: 'Monthly Purchases',
            value: '₹${numberFmt.format(monthlyPurchases.round())}',
            subtitle: DateFormat('MMMM yyyy').format(DateTime.now()),
            icon: Icons.calendar_month_outlined,
            iconColor: AppTheme.secondary,
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFFDE68A),
            borderWidth: 2.0,
            valueColor: const Color(0xFFB45309),
            subtitleColor: const Color(0xFFB45309),
            centered: true,
            uppercaseTitle: false,
            onTap: () => context.push('/purchase/monthly'),
          ),
          PurchaseStatCard(
            title: 'Pending Bills',
            value: numberFmt.format(pendingBills),
            subtitle: 'Payment pending',
            icon: Icons.pending_actions_outlined,
            iconColor: AppTheme.error,
            backgroundColor: Colors.white,
            borderColor: const Color(0xFFFEE2E2),
            borderWidth: 2.0,
            valueColor: AppTheme.error,
            subtitleColor: AppTheme.error,
            centered: true,
            uppercaseTitle: false,
            onTap: () => context.push('/purchase/pending-bills'),
          ),
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth > 900) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: cards[i]),
                    ],
                  ],
                ),
              );
            }

            return Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 10),
                      Expanded(child: cards[1]),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards[2]),
                      const SizedBox(width: 10),
                      Expanded(child: cards[3]),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSectionNavigationGrid(BuildContext context) {
    final sections = [
      {
        'title': '1. Manual Stock Entry',
        'desc':
            'Quick stock-in / stock-out with adjustment reasons, projected stock, and audit logs.',
        'icon': Icons.tune_rounded,
        'color': const Color(0xFF0F766E),
        'bg': const Color(0xFFCCFBF1),
        'route': '/purchase/manual-stock',
        'badge': null,
      },
      {
        'title': '2. Upload Purchase Bill',
        'desc':
            'Automated OCR & AI extraction for paper and PDF supplier invoices with smart inventory matching.',
        'icon': Icons.document_scanner_rounded,
        'color': const Color(0xFFD97706),
        'bg': const Color(0xFFFEF3C7),
        'route': '/purchase/bill-upload',
        'badge': 'AI OCR Active',
      },
      {
        'title': '3. Suppliers',
        'desc':
            'Supplier directory, contact person, payment terms, GSTIN duplicate check, and purchase records.',
        'icon': Icons.storefront_rounded,
        'color': const Color(0xFF475569),
        'bg': const Color(0xFFF1F5F9),
        'route': '/suppliers',
        'badge': null,
      },
      {
        'title': '4. Purchase Returns',
        'desc':
            'Return defective or excess merchandise to suppliers with automatic inventory deductions.',
        'icon': Icons.assignment_return_rounded,
        'color': const Color(0xFFC2410C),
        'bg': const Color(0xFFFFEDD5),
        'route': '/purchase/returns',
        'badge': null,
      },
      {
        'title': '5. Branch Stock Transfer',
        'desc':
            'Transfer items and quantities between branches (e.g. Main Store ⇄ Warehouse) with real-time audit ledger.',
        'icon': Icons.swap_horiz_rounded,
        'color': const Color(0xFF0F766E),
        'bg': const Color(0xFFCCFBF1),
        'route': '/purchase/stock-transfer',
        'badge': 'Multi-Branch',
      },
      {
        'title': '6. Stock Movement Ledger',
        'desc':
            'Complete chronological audit trail of every stock modification across the business.',
        'icon': Icons.menu_book_rounded,
        'color': const Color(0xFF15803D),
        'bg': const Color(0xFFDCFCE7),
        'route': '/purchase/stock-ledger',
        'badge': null,
      },
      {
        'title': '7. Purchase History',
        'desc':
            'Browse all purchase invoices, draft orders, payment statuses, and detailed items.',
        'icon': Icons.history_rounded,
        'color': const Color(0xFF0369A1),
        'bg': const Color(0xFFE0F2FE),
        'route': '/purchase/history',
        'badge': null,
      },
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 900;
        final isMobile = constraints.maxWidth <= 680;

        if (isMobile) {
          return Container(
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
            child: Column(
              children: [
                for (int i = 0; i < sections.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, color: AppTheme.outlineVariant),
                  _buildMobileSectionRow(context, sections[i]),
                ],
              ],
            ),
          );
        }

        final crossAxisCount = isDesktop ? 3 : 2;
        final rows = <Widget>[];
        for (int i = 0; i < sections.length; i += crossAxisCount) {
          final rowItems = <Widget>[];
          for (int j = 0; j < crossAxisCount; j++) {
            final idx = i + j;
            if (j > 0) rowItems.add(const SizedBox(width: 10));
            if (idx < sections.length) {
              rowItems.add(
                Expanded(child: _buildGridSectionCard(context, sections[idx])),
              );
            } else {
              rowItems.add(const Expanded(child: SizedBox.shrink()));
            }
          }
          if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rowItems,
              ),
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }

  Widget _buildMobileSectionRow(BuildContext context, Map<String, Object?> s) {
    final badge = s['badge'] as String?;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push(s['route'] as String),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: s['bg'] as Color,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    s['icon'] as IconData,
                    color: s['color'] as Color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s['title'] as String,
                              style: GoogleFonts.outfit(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (badge != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                badge,
                                style: GoogleFonts.inter(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s['desc'] as String,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          color: AppTheme.onSurfaceVariant,
                          height: 1.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppTheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridSectionCard(BuildContext context, Map<String, Object?> s) {
    final badge = s['badge'] as String?;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.push(s['route'] as String),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: s['bg'] as Color,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        s['icon'] as IconData,
                        color: s['color'] as Color,
                        size: 20,
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          badge,
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.onSecondaryContainer,
                          ),
                        ),
                      )
                    else
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppTheme.outline,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  s['title'] as String,
                  style: GoogleFonts.outfit(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  s['desc'] as String,
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: AppTheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TextStyle get _tableHeaderStyle => GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: AppTheme.primary,
  );

  Widget _buildRecentOrdersSection(BuildContext context) {
    return BlocBuilder<PurchaseBloc, PurchaseState>(
      builder: (context, state) {
        final recent = state.purchases.take(6).toList();
        final countLabel =
            '${recent.length} ${recent.length == 1 ? 'order' : 'orders'}';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSectionHeader(
              icon: Icons.format_list_bulleted_rounded,
              title: 'Recent Purchases',
              countLabel: countLabel,
              trailing: InkWell(
                onTap: () => context.push('/purchase/history'),
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View All',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.categoryBadgeText,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: AppTheme.categoryBadgeText,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (recent.isEmpty)
              _buildEmptyOrdersState()
            else
              _buildRecentOrdersTableCard(context, recent),
          ],
        );
      },
    );
  }

  Widget _buildEmptyOrdersState() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 38),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineVariant),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 54,
            color: AppTheme.outline,
          ),
          const SizedBox(height: 14),
          Text(
            'No purchase orders recorded yet',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'New supplier purchases and uploaded bills will appear here.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: AppTheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentOrdersTableCard(
    BuildContext context,
    List<dynamic> recent,
  ) {
    final amountFmt = NumberFormat('#,##0.00');

    return Container(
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
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: AppTheme.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(color: AppTheme.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text('Date & Ref', style: _tableHeaderStyle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: Text('Supplier', style: _tableHeaderStyle),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Amount',
                    textAlign: TextAlign.right,
                    style: _tableHeaderStyle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Status',
                    textAlign: TextAlign.right,
                    style: _tableHeaderStyle,
                  ),
                ),
              ],
            ),
          ),
          for (int i = 0; i < recent.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppTheme.outlineVariant),
            _buildRecentOrderRow(
              context,
              Map<String, dynamic>.from(recent[i] as Map),
              i,
              amountFmt,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentOrderRow(
    BuildContext context,
    Map<String, dynamic> p,
    int index,
    NumberFormat amountFmt,
  ) {
    final id = p['id']?.toString() ?? '';
    final invoiceNo = p['purchaseNumber']?.toString() ?? 'PO-$index';
    final supplier = p['supplierName']?.toString() ?? 'Supplier';
    final dateStr = p['date']?.toString() ?? '';
    DateTime? dt;
    try {
      dt = DateTime.parse(dateStr).toLocal();
    } catch (_) {}
    final formattedDate = dt != null
        ? DateFormat('dd MMM, yyyy').format(dt)
        : dateStr;
    final total = (p['grandTotal'] as num?)?.toDouble() ?? 0.0;
    final status = p['status']?.toString() ?? 'Confirmed';
    final isConfirmed = status.toLowerCase() == 'confirmed';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: id.isEmpty ? null : () => context.push('/purchase/detail/$id'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formattedDate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        invoiceNo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.categoryBadgeText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.receipt_outlined,
                        size: 16,
                        color: AppTheme.categoryBadgeText,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          supplier,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '₹${amountFmt.format(total)}',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isConfirmed
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isConfirmed
                                ? const Color(0xFFBBF7D0)
                                : const Color(0xFFFDE68A),
                          ),
                        ),
                        child: Text(
                          status.toUpperCase(),
                          style: GoogleFonts.inter(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: isConfirmed
                                ? const Color(0xFF15803D)
                                : const Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color iconColor;
  final Color textColor;
  final VoidCallback onTap;

  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.iconColor,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 7),
              Text(
                label,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

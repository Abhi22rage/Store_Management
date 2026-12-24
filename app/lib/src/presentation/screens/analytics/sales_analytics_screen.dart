import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smart_store/src/core/services/export_service.dart';
import 'package:smart_store/src/core/services/pdf_service.dart';
import 'package:smart_store/src/core/utils/csv_helper.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_bloc.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_event.dart';
import 'package:smart_store/src/presentation/screens/analytics/bloc/analytics_state.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/analytics_filter_bar.dart';
import 'package:smart_store/src/presentation/screens/analytics/widgets/extra_analytics_views.dart';
import 'package:smart_store/src/presentation/themes/app_theme.dart';

class SalesAnalyticsScreen extends StatefulWidget {
  const SalesAnalyticsScreen({super.key});

  @override
  State<SalesAnalyticsScreen> createState() => _SalesAnalyticsScreenState();
}

class _SalesAnalyticsScreenState extends State<SalesAnalyticsScreen> {
  @override
  void initState() {
    super.initState();
    final bloc = context.read<AnalyticsBloc>();
    final s = bloc.state;
    if (s is AnalyticsInitial) {
      bloc.add(const LoadAnalytics(loadExtraViews: true));
    } else if (s is AnalyticsLoaded && s.extraViews == null && !s.isLoadingExtra) {
      bloc.add(const LoadExtraAnalyticsViews());
    }
  }

  Future<void> _exportCsv(AnalyticsLoaded state) async {
    try {
      final csv = ExportService.analyticsReportToCsv(
        dashboard: state.dashboard,
        rankings: state.rankings,
        filter: state.filter,
      );
      final name =
          'sales_analytics_${state.dashboard.dateRange.startDate}_to_${state.dashboard.dateRange.endDate}.csv';
      downloadCSV(content: csv, filename: name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Analytics CSV exported')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('CSV export failed: $e')),
        );
      }
    }
  }

  Future<void> _exportPdf(AnalyticsLoaded state) async {
    await PdfService.generateAndShareAnalyticsReportPdf(
      dashboard: state.dashboard,
      rankings: state.rankings,
      extraViews: state.extraViews,
      filter: state.filter,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        title: Text(
          'Sales Analytics',
          style: GoogleFonts.rubik(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppTheme.primary,
          ),
        ),
        actions: [
          BlocBuilder<AnalyticsBloc, AnalyticsState>(
            builder: (context, state) {
              if (state is! AnalyticsLoaded) return const SizedBox.shrink();
              return PopupMenuButton<String>(
                icon: const Icon(Icons.ios_share_rounded, color: AppTheme.primary),
                tooltip: 'Export Report',
                onSelected: (val) {
                  final raw = context.read<AnalyticsBloc>().state;
                  final latest = raw is AnalyticsLoaded ? raw : state;
                  if (val == 'csv') _exportCsv(latest);
                  if (val == 'pdf') _exportPdf(latest);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                  PopupMenuItem(value: 'pdf', child: Text('Export PDF')),
                ],
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.primary),
            onPressed: () => context
                .read<AnalyticsBloc>()
                .add(const LoadAnalytics(forceRefresh: true, loadExtraViews: true)),
          ),
        ],
      ),
      body: BlocBuilder<AnalyticsBloc, AnalyticsState>(
        buildWhen: AnalyticsLoaded.shouldRebuildOuterPage,
        builder: (context, state) {
          if (state is AnalyticsInitial || state is AnalyticsLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is AnalyticsError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.message,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(color: AppTheme.error),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => context
                          .read<AnalyticsBloc>()
                          .add(const LoadAnalytics(forceRefresh: true, loadExtraViews: true)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final loaded = state as AnalyticsLoaded;

          return RefreshIndicator(
            onRefresh: () async {
              context.read<AnalyticsBloc>().add(
                    const LoadAnalytics(forceRefresh: true, loadExtraViews: true),
                  );
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AnalyticsFilterBar(
                  filter: loaded.filter,
                  isPrivileged: loaded.dashboard.isPrivileged,
                  branches: loaded.branches,
                  categories: loaded.categories,
                  staffMembers: loaded.staffMembers,
                  onFilterChanged: (f) => context
                      .read<AnalyticsBloc>()
                      .add(UpdateAnalyticsFilter(f, loadExtraViews: true)),
                ),
                if (loaded.isRefreshing)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                const SizedBox(height: 16),
                if (loaded.isLoadingExtra && loaded.extraViews == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (loaded.extraViews != null)
                  ExtraAnalyticsViews(
                    data: loaded.extraViews!,
                    onItemTap: (itemId) =>
                        context.push('/analytics/item/$itemId'),
                  ),
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:stok_anandam/core/errors/app_errors.dart';
import 'package:stok_anandam/core/network/file_download_service.dart';
import 'package:stok_anandam/core/widgets/app_feedback.dart';
import 'package:stok_anandam/features/servis/models/klaim_rekap.dart';
import 'package:stok_anandam/features/servis/repositories/servis_repository.dart';
import 'package:stok_anandam/injection.dart';

/// Sub-tab **Rekap Distributor** pada tab Klaim Distributor.
///
/// Sumber data: `GET /api/v1/transaksi-servis/klaim/rekap?mode=AKTIF|SEMUA`.
/// - AKTIF: hanya barang yang saat ini masih di distributor (`posisi SUPPLIER`).
/// - SEMUA: seluruh klaim historis per distributor.
///
/// Klik baris membuka halaman detail distributor yang terfilter
/// (`klaim_distributor_detail_page.dart`).
class KlaimRekapView extends StatefulWidget {
  const KlaimRekapView({super.key});

  @override
  State<KlaimRekapView> createState() => _KlaimRekapViewState();
}

class _KlaimRekapViewState extends State<KlaimRekapView> {
  final ServisRepository _repository = getIt<ServisRepository>();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  String _mode = 'AKTIF';
  String _search = '';
  bool _isLoading = true;
  bool _isExporting = false;
  String? _error;
  List<KlaimRekap> _aktifRows = const [];
  List<KlaimRekap> _semuaRows = const [];

  List<KlaimRekap> get _rows => _mode == 'AKTIF' ? _aktifRows : _semuaRows;

  int get _totalAktif =>
      _aktifRows.fold(0, (sum, row) => sum + row.diDistributor);

  int get _totalSemua =>
      _semuaRows.fold(0, (sum, row) => sum + row.totalKlaim);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _repository.getRekapKlaim(mode: 'AKTIF', search: _search),
        _repository.getRekapKlaim(mode: 'SEMUA', search: _search),
      ]);
      if (!mounted) return;
      setState(() {
        _aktifRows = results[0];
        _semuaRows = results[1];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrors.userMessageFromException(
          e,
          fallback: 'Gagal memuat rekap distributor.',
        );
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      final next = value.trim();
      if (next == _search) return;
      setState(() => _search = next);
      _load();
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    if (_search.isEmpty) return;
    setState(() => _search = '');
    _load();
  }

  Future<void> _exportCsv() async {
    final rows = _rows;
    if (rows.isEmpty) {
      AppFeedback.showError(context, 'Tidak ada data untuk diekspor.');
      return;
    }

    setState(() => _isExporting = true);
    try {
      final buffer = StringBuffer();
      buffer.writeln('Distributor;Normalisasi;Di Distributor;Total Klaim');
      for (final row in rows) {
        buffer.writeln([
          _csvCell(row.namaDistributor),
          _csvCell(row.namaDistributorNorm),
          row.diDistributor,
          row.totalKlaim,
        ].join(';'));
      }

      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final fileName =
          'rekap_klaim_${_mode.toLowerCase()}_$stamp.csv';
      await FileDownloadService.downloadFile(
        utf8.encode(buffer.toString()),
        fileName,
        'text/csv',
      );
      if (!mounted) return;
      AppFeedback.showSuccess(context, 'Rekap diekspor: $fileName');
    } catch (e) {
      if (!mounted) return;
      AppFeedback.showError(
        context,
        AppErrors.userMessageFromException(
          e,
          fallback: 'Gagal mengekspor rekap distributor.',
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  String _csvCell(String value) {
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  void _openDetail(KlaimRekap row) {
    final norm = row.namaDistributorNorm;
    if (norm.isEmpty) return;
    final nama = Uri.encodeComponent(row.namaDistributor);
    context.push(
      '/servis/klaim/distributor/${Uri.encodeComponent(norm)}'
      '?nama=$nama&mode=$_mode',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final segmented = SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'AKTIF',
                        label: Text('AKTIF ($_totalAktif)'),
                        icon: const Icon(Icons.local_shipping_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: 'SEMUA',
                        label: Text('SEMUA ($_totalSemua)'),
                        icon: const Icon(Icons.history_rounded, size: 16),
                      ),
                    ],
                    selected: {_mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) {
                      setState(() => _mode = selection.first);
                    },
                  );

                  final refresh = IconButton.outlined(
                    tooltip: 'Muat ulang',
                    onPressed: _isLoading ? null : _load,
                    icon: _isLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                  );

                  final export = OutlinedButton.icon(
                    onPressed: _isExporting ? null : _exportCsv,
                    icon: _isExporting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 16),
                    label: const Text('Export CSV'),
                  );

                  if (constraints.maxWidth < 560) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: segmented,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [refresh, export],
                        ),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      segmented,
                      const SizedBox(width: 8),
                      refresh,
                      const SizedBox(width: 8),
                      export,
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Cari nama distributor...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.4),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: _searchCtrl.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Hapus pencarian',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: _clearSearch,
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _mode == 'AKTIF'
                        ? '$_totalAktif barang masih di distributor'
                        : '$_totalSemua klaim historis',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '• ${_rows.length} distributor',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_search.isNotEmpty)
                    Text(
                      '• filter "$_search"',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (_isLoading) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: _buildBody(theme)),
      ],
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isLoading && _rows.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded,
                  size: 56, color: theme.colorScheme.outline),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }
    if (_rows.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.summarize_outlined,
                size: 64, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 12),
            Text(
              _search.isEmpty
                  ? 'Belum ada data klaim distributor.'
                  : 'Tidak ada distributor yang cocok dengan pencarian.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return constraints.maxWidth >= 900
            ? _buildDesktopTable(theme)
            : _buildMobileList(theme);
      },
    );
  }

  Widget _buildDesktopTable(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 780),
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: DataTable(
              showCheckboxColumn: false,
              headingRowColor:
                  WidgetStateProperty.all(theme.colorScheme.surfaceContainerLow),
              headingTextStyle: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
              columnSpacing: 18,
              dataRowMinHeight: 52,
              dataRowMaxHeight: 64,
              columns: const [
                DataColumn(
                  label: Text('Distributor'),
                  columnWidth: FlexColumnWidth(2.2),
                ),
                DataColumn(
                  label: Text('Di Distributor'),
                  numeric: true,
                  columnWidth: FlexColumnWidth(1.0),
                ),
                DataColumn(
                  label: Text('Total Klaim'),
                  numeric: true,
                  columnWidth: FlexColumnWidth(1.0),
                ),
                DataColumn(
                  label: Text(''),
                  columnWidth: FlexColumnWidth(0.8),
                ),
              ],
              rows: _rows.map((row) {
                return DataRow(
                  onSelectChanged: (_) => _openDetail(row),
                  cells: [
                    DataCell(
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.namaDistributor,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            row.namaDistributorNorm,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    DataCell(_CountBadge(
                      value: row.diDistributor,
                      color: const Color(0xFF1565C0),
                    )),
                    DataCell(_CountBadge(
                      value: row.totalKlaim,
                      color: const Color(0xFF2E7D32),
                    )),
                    DataCell(TextButton.icon(
                      onPressed: () => _openDetail(row),
                      icon: const Icon(Icons.chevron_right_rounded, size: 18),
                      label: const Text('Detail'),
                    )),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileList(ThemeData theme) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        itemCount: _rows.length,
        itemBuilder: (context, index) {
          final row = _rows[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _openDetail(row),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1565C0).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.local_shipping_rounded,
                          color: Color(0xFF1565C0), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row.namaDistributor,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            row.namaDistributorNorm,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              _MetaCount(
                                label: 'Di distributor',
                                value: row.diDistributor,
                                color: const Color(0xFF1565C0),
                              ),
                              _MetaCount(
                                label: 'Total klaim',
                                value: row.totalKlaim,
                                color: const Color(0xFF2E7D32),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded,
                        color: theme.colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int value;
  final Color color;

  const _CountBadge({required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        '$value',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _MetaCount extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _MetaCount({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label: ',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          '$value',
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

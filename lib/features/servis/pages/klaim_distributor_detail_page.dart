import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:stok_anandam/core/auth/current_user_store.dart';
import 'package:stok_anandam/core/errors/app_errors.dart';
import 'package:stok_anandam/core/network/file_download_service.dart';
import 'package:stok_anandam/core/routing/app_router.dart';
import 'package:stok_anandam/core/widgets/app_feedback.dart';
import 'package:stok_anandam/features/layout/dashboard_shell.dart';
import 'package:stok_anandam/features/servis/models/transaksi_servis.dart';
import 'package:stok_anandam/features/servis/repositories/servis_repository.dart';
import 'package:stok_anandam/features/servis/widgets/pagination_bar.dart';
import 'package:stok_anandam/injection.dart';
import 'package:stok_anandam/token_storage.dart';

/// Detail rekap per distributor klaim.
///
/// Sumber data: `GET /api/v1/transaksi-servis/klaim/rekap/{norm}?mode=...`.
/// Hanya menampilkan nota milik distributor tersebut; pagination & search
/// dilakukan server-side. `mode=AKTIF` membatasi ke barang yang masih di
/// distributor (`posisi SUPPLIER`).
class KlaimDistributorDetailPage extends StatefulWidget {
  final String norm;
  final String nama;
  final String mode;

  const KlaimDistributorDetailPage({
    super.key,
    required this.norm,
    this.nama = '',
    this.mode = 'SEMUA',
  });

  @override
  State<KlaimDistributorDetailPage> createState() =>
      _KlaimDistributorDetailPageState();
}

class _KlaimDistributorDetailPageState
    extends State<KlaimDistributorDetailPage> {
  static const int _pageSize = 20;

  final ServisRepository _repository = getIt<ServisRepository>();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  String _search = '';
  int _page = 0;
  bool _isLoading = true;
  bool _isExporting = false;
  String? _error;
  List<TransaksiServis> _items = const [];
  int _totalElements = 0;
  int _totalPages = 1;
  bool _hasNext = false;

  String get _mode => widget.mode.toUpperCase() == 'AKTIF' ? 'AKTIF' : 'SEMUA';

  /// GoRouter umumnya sudah men-decode path param; decode manual hanya jika
  /// masih ada escape `%xx` agar lookup backend tetap cocok.
  String get _norm {
    final raw = widget.norm;
    if (!raw.contains('%')) return raw;
    try {
      return Uri.decodeComponent(raw);
    } catch (_) {
      return raw;
    }
  }

  String get _title => widget.nama.trim().isNotEmpty
      ? widget.nama.trim()
      : (_norm.isEmpty ? 'Rekap Distributor' : _norm);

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
      final result = await _repository.getDetailRekapKlaim(
        _norm,
        search: _search,
        mode: _mode,
        page: _page,
        size: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items = result.content;
        _totalElements = result.totalElements;
        _totalPages = result.totalPages < 1 ? 1 : result.totalPages;
        _hasNext = result.hasNext;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrors.userMessageFromException(
          e,
          fallback: 'Gagal memuat detail distributor.',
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
      setState(() {
        _search = next;
        _page = 0;
      });
      _load();
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    if (_search.isEmpty) return;
    setState(() {
      _search = '';
      _page = 0;
    });
    _load();
  }

  void _previousPage() {
    if (_page <= 0) return;
    setState(() => _page -= 1);
    _load();
  }

  void _nextPage() {
    if (!_hasNext) return;
    setState(() => _page += 1);
    _load();
  }

  Future<void> _exportCsv() async {
    setState(() => _isExporting = true);
    try {
      final buffer = StringBuffer();
      buffer.writeln('No Servis;Tanggal;Pelanggan;Barang;Distributor;'
          'Status;Hari di Distributor;Estimasi Biaya');

      int page = 0;
      bool hasNext = true;
      int guard = 0;
      int exported = 0;
      while (hasNext && guard < 25) {
        final result = await _repository.getDetailRekapKlaim(
          _norm,
          search: _search,
          mode: _mode,
          page: page,
          size: 100,
        );
        for (final t in result.content) {
          buffer.writeln([
            _csv(t.noServis ?? ''),
            _csv(_fmtDate(t.tglTerima)),
            _csv(t.namaPelanggan ?? ''),
            _csv(t.namaBarang ??
                '${t.jenisBarang ?? ''} ${t.merek ?? ''}'.trim()),
            _csv(t.namaDistributor ?? ''),
            _csv(_statusLabel(t.statusTerkini ?? '')),
            t.hariDiDistributor ?? '',
            t.biayaFinal ?? t.estimasiBiaya ?? '',
          ].join(';'));
          exported++;
        }
        hasNext = result.hasNext;
        page++;
        guard++;
      }

      if (exported == 0) {
        if (!mounted) return;
        AppFeedback.showError(context, 'Tidak ada data untuk diekspor.');
        return;
      }

      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final safeNorm =
          _norm.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
      final fileName =
          'klaim_${safeNorm}_${_mode.toLowerCase()}_$stamp.csv';
      await FileDownloadService.downloadFile(
        utf8.encode(buffer.toString()),
        fileName,
        'text/csv',
      );
      if (!mounted) return;
      AppFeedback.showSuccess(
        context,
        'Detail distributor diekspor ($exported nota): $fileName',
      );
    } catch (e) {
      if (!mounted) return;
      AppFeedback.showError(
        context,
        AppErrors.userMessageFromException(
          e,
          fallback: 'Gagal mengekspor detail distributor.',
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  String _csv(String value) {
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final userStore = getIt<CurrentUserStore>();

    return DashboardShell(
      currentRoute: AppRoutes.servis,
      userName: userStore.displayName,
      userRole: userStore.userRole,
      title: 'Rekap Distributor',
      onNavigate: (route) => context.go(route),
      onLogout: () {
        getIt<TokenStorage>().clear();
        getIt<CurrentUserStore>().clear();
        context.go(AppRoutes.login);
      },
      child: Column(
        children: [
          _buildHeader(theme),
          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          if (_isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _buildBody(theme)),
          PaginationBar(
            currentPage: _page,
            totalPages: _totalPages,
            hasNext: _hasNext,
            isLoading: _isLoading,
            onPreviousPage: _previousPage,
            onNextPage: _nextPage,
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Container(
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BackButton(
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(AppRoutes.servis);
                  }
                },
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$_totalElements nota • ${_mode == 'AKTIF' ? 'AKTIF (masih di distributor)' : 'SEMUA klaim'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _isExporting ? null : _exportCsv,
                icon: _isExporting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 16),
                label: const Text('Export CSV'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Cari no servis, pelanggan, atau barang...',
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
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: 'Muat ulang',
                onPressed: _isLoading ? null : _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isLoading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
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
    if (_items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined,
                size: 64, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 12),
            Text(
              _search.isEmpty
                  ? 'Tidak ada nota untuk distributor ini.'
                  : 'Tidak ada nota yang cocok dengan pencarian.',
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
    final currencyFormat =
        NumberFormat.currency(symbol: 'Rp ', decimalDigits: 0);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 1080),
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
              dataRowMaxHeight: 70,
              columns: const [
                DataColumn(
                  label: Text('No Servis'),
                  columnWidth: FlexColumnWidth(1.25),
                ),
                DataColumn(
                  label: Text('Tanggal'),
                  columnWidth: FlexColumnWidth(0.95),
                ),
                DataColumn(
                  label: Text('Pelanggan'),
                  columnWidth: FlexColumnWidth(1.4),
                ),
                DataColumn(
                  label: Text('Barang'),
                  columnWidth: FlexColumnWidth(1.6),
                ),
                DataColumn(
                  label: Text('Distributor'),
                  columnWidth: FlexColumnWidth(1.3),
                ),
                DataColumn(
                  label: Text('Status'),
                  columnWidth: FlexColumnWidth(1.1),
                ),
                DataColumn(
                  label: Text('Di Distributor'),
                  columnWidth: FlexColumnWidth(0.9),
                ),
                DataColumn(
                  label: Text('Est. Biaya'),
                  numeric: true,
                  columnWidth: FlexColumnWidth(1.1),
                ),
              ],
              rows: _items.map((t) {
                return DataRow(
                  onSelectChanged: (_) {
                    if (t.id != null) {
                      context
                          .push('/servis/detail/${t.id}')
                          .then((_) => _load());
                    }
                  },
                  cells: [
                    DataCell(Text(
                      t.noServis ?? '—',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    )),
                    DataCell(Text(_fmtDate(t.tglTerima))),
                    DataCell(Text(
                      t.namaPelanggan ?? '—',
                      overflow: TextOverflow.ellipsis,
                    )),
                    DataCell(Text(
                      t.namaBarang ??
                          '${t.jenisBarang ?? ''} ${t.merek ?? ''}'.trim(),
                      overflow: TextOverflow.ellipsis,
                    )),
                    DataCell(Text(
                      (t.namaDistributor?.trim().isNotEmpty ?? false)
                          ? t.namaDistributor!.trim()
                          : '—',
                      overflow: TextOverflow.ellipsis,
                    )),
                    DataCell(_statusBadge(t.statusTerkini ?? '', theme)),
                    DataCell(_hariBadge(t.hariDiDistributor, theme)),
                    DataCell(Text(
                      currencyFormat.format(t.biayaFinal ?? t.estimasiBiaya ?? 0),
                      style: const TextStyle(fontWeight: FontWeight.w600),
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
    final currencyFormat =
        NumberFormat.currency(symbol: 'Rp ', decimalDigits: 0);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final t = _items[index];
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
              onTap: t.id == null
                  ? null
                  : () => context
                      .push('/servis/detail/${t.id}')
                      .then((_) => _load()),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.noServis ?? '—',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _statusBadge(t.statusTerkini ?? '', theme),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.namaPelanggan ?? '—',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.namaBarang ??
                                '${t.jenisBarang ?? ''} ${t.merek ?? ''}'.trim(),
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (t.hariDiDistributor != null) ...[
                          const SizedBox(width: 8),
                          _hariBadge(t.hariDiDistributor, theme),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _metaChip(
                          theme,
                          Icons.local_shipping_outlined,
                          (t.namaDistributor?.trim().isNotEmpty ?? false)
                              ? t.namaDistributor!.trim()
                              : 'Tanpa distributor',
                        ),
                        _metaChip(
                          theme,
                          Icons.calendar_today_rounded,
                          _fmtDate(t.tglTerima),
                        ),
                        _metaChip(
                          theme,
                          Icons.payments_outlined,
                          currencyFormat
                              .format(t.biayaFinal ?? t.estimasiBiaya ?? 0),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _metaChip(ThemeData theme, IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _statusBadge(String status, ThemeData theme) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _hariBadge(int? hari, ThemeData theme) {
    if (hari == null) {
      return Text('—', style: theme.textTheme.bodySmall);
    }
    final Color color;
    if (hari <= 7) {
      color = Colors.green;
    } else if (hari <= 14) {
      color = Colors.orange;
    } else {
      color = Colors.red;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$hari hari',
        style:
            TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }

  static String _statusLabel(String status) {
    switch (status) {
      case 'KLAIM_MENUNGGU_PENGIRIMAN':
        return 'MENUNGGU PENGIRIMAN';
      case 'KLAIM_DIKIRIM':
        return 'DIKIRIM';
      case 'KLAIM_SUDAH_DIKIRIM':
        return 'SUDAH DIKIRIM';
      case 'KLAIM_SUDAH_DIAMBIL':
        return 'SUDAH DIAMBIL';
      default:
        return status.replaceAll('KLAIM_', '').replaceAll('_', ' ');
    }
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'KLAIM_MENUNGGU_PENGIRIMAN':
        return Colors.orange;
      case 'KLAIM_DIKIRIM':
        return Colors.blue;
      case 'KLAIM_SUDAH_DIKIRIM':
        return Colors.indigo;
      case 'KLAIM_SUDAH_DIAMBIL':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  static String _fmtDate(String? value) {
    if (value == null || value.trim().isEmpty) return '—';
    final parsed = DateTime.tryParse(value);
    return parsed == null ? value : DateFormat('dd/MM/yy').format(parsed);
  }
}

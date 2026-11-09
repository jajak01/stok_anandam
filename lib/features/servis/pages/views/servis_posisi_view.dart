import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:stok_anandam/core/errors/app_errors.dart';
import 'package:stok_anandam/core/widgets/app_feedback.dart';
import 'package:stok_anandam/features/servis/models/transaksi_servis.dart';
import 'package:stok_anandam/features/servis/repositories/servis_repository.dart';
import 'package:stok_anandam/features/servis/widgets/pagination_bar.dart';
import 'package:stok_anandam/injection.dart';

/// Tab ke-6 halaman Servis: ringkasan + daftar barang per posisi.
///
/// Sumber data:
/// - `GET /api/v1/transaksi-servis/posisi` (paginasi & search server-side)
/// - `GET /api/v1/transaksi-servis/posisi/summary` (jumlah per posisi)
/// - `PUT /api/v1/transaksi-servis/{id}/posisi` (ubah manual + alasan)
class ServisPosisiView extends StatefulWidget {
  const ServisPosisiView({super.key});

  @override
  State<ServisPosisiView> createState() => _ServisPosisiViewState();
}

class _ServisPosisiViewState extends State<ServisPosisiView> {
  static const List<String> _posisiList = [
    'GUDANG_SERVIS',
    'SUPPLIER',
    'GUDANG_PUSAT',
  ];
  static const List<String> _opsiUbahPosisi = [
    'GUDANG_SERVIS',
    'SUPPLIER',
    'GUDANG_PUSAT',
    'KELUAR',
  ];
  static const int _pageSize = 20;

  final ServisRepository _repository = getIt<ServisRepository>();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  String _posisi = 'GUDANG_SERVIS';
  String _search = '';
  int _page = 0;
  bool _isLoading = true;
  String? _error;
  List<TransaksiServis> _items = const [];
  int _totalElements = 0;
  int _totalPages = 1;
  bool _hasNext = false;
  Map<String, int> _summary = const {
    'GUDANG_SERVIS': 0,
    'SUPPLIER': 0,
    'GUDANG_PUSAT': 0,
  };

  @override
  void initState() {
    super.initState();
    _loadSummary();
    _loadPage();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSummary() async {
    try {
      final summary = await _repository.getPosisiSummary();
      if (!mounted) return;
      setState(() {
        _summary = {
          for (final posisi in _posisiList)
            posisi: summary[posisi] ?? _summary[posisi] ?? 0,
        };
      });
    } catch (_) {
      // Ringkasan opsional: daftar utama tetap bisa dipakai.
    }
  }

  Future<void> _loadPage() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final result = await _repository.getTransaksiServisByPosisi(
        posisi: _posisi,
        search: _search,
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
          fallback: 'Gagal memuat data posisi barang.',
        );
        _isLoading = false;
      });
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([_loadSummary(), _loadPage()]);
  }

  void _pilihPosisi(String posisi) {
    if (posisi == _posisi) return;
    setState(() {
      _posisi = posisi;
      _page = 0;
    });
    _loadPage();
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
      _loadPage();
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
    _loadPage();
  }

  void _previousPage() {
    if (_page <= 0) return;
    setState(() => _page -= 1);
    _loadPage();
  }

  void _nextPage() {
    if (!_hasNext) return;
    setState(() => _page += 1);
    _loadPage();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _posisiList.map((posisi) {
                  return SizedBox(
                    width: 210,
                    child: _SummaryCard(
                      label: _posisiLabel(posisi),
                      count: _summary[posisi] ?? 0,
                      icon: _posisiIcon(posisi),
                      color: _posisiColor(posisi),
                      selected: posisi == _posisi,
                      onTap: () => _pilihPosisi(posisi),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        hintText:
                            'Cari no servis, pelanggan, nama barang, atau distributor...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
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
                  IconButton(
                    tooltip: 'Muat ulang',
                    onPressed: _isLoading ? null : _refreshAll,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'Menampilkan $_totalElements barang • '
                    '${_posisiLabel(_posisi)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_search.isNotEmpty)
                    Text(
                      '• hasil pencarian "$_search"',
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
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _refreshAll,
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
            Icon(Icons.inventory_2_outlined,
                size: 64, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 12),
            Text(
              _search.isEmpty
                  ? 'Tidak ada barang pada posisi ini.'
                  : 'Tidak ada barang yang cocok dengan pencarian.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (_isLoading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return constraints.maxWidth >= 900
                  ? _buildDesktopTable(theme)
                  : _buildMobileList(theme);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopTable(ThemeData theme) {
    final currencyFormat =
        NumberFormat.currency(symbol: 'Rp ', decimalDigits: 0);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 1120),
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
                  columnWidth: FlexColumnWidth(1.0),
                ),
                DataColumn(
                  label: Text('Pelanggan'),
                  columnWidth: FlexColumnWidth(1.4),
                ),
                DataColumn(
                  label: Text('Nama Barang'),
                  columnWidth: FlexColumnWidth(1.6),
                ),
                DataColumn(
                  label: Text('Distributor'),
                  columnWidth: FlexColumnWidth(1.2),
                ),
                DataColumn(
                  label: Text('Status'),
                  columnWidth: FlexColumnWidth(1.1),
                ),
                DataColumn(
                  label: Text('Posisi'),
                  columnWidth: FlexColumnWidth(1.15),
                ),
                DataColumn(
                  label: Text('Lama di Posisi'),
                  columnWidth: FlexColumnWidth(0.9),
                ),
                DataColumn(
                  label: Text('Est. Biaya'),
                  numeric: true,
                  columnWidth: FlexColumnWidth(1.1),
                ),
                DataColumn(
                  label: Text(''),
                  columnWidth: FlexColumnWidth(0.6),
                ),
              ],
              rows: _items.map((t) {
                return DataRow(
                  onSelectChanged: (selected) {
                    if (t.id != null) {
                      context.push('/servis/detail/${t.id}').then(
                          (_) => _refreshAll());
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
                    DataCell(Text(
                      (t.statusTerkini ?? '—').replaceAll('_', ' '),
                      overflow: TextOverflow.ellipsis,
                    )),
                    DataCell(_PosisiBadge(
                      posisi: t.posisiBarang,
                      sumber: t.posisiSumber,
                    )),
                    DataCell(Tooltip(
                      message: _fmtDateTime(t.posisiChangedAt),
                      child: Text(_lamaDiPosisi(t.posisiChangedAt)),
                    )),
                    DataCell(Text(
                      _displayBiaya(t, currencyFormat),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    )),
                    DataCell(TextButton.icon(
                      onPressed: () => _ubahPosisi(t),
                      icon: const Icon(Icons.edit_location_alt_outlined,
                          size: 16),
                      label: const Text('Ubah'),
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
      onRefresh: _refreshAll,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                      .then((_) => _refreshAll()),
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
                        _PosisiBadge(
                          posisi: t.posisiBarang,
                          sumber: t.posisiSumber,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t.namaBarang ??
                          '${t.jenisBarang ?? ''} ${t.merek ?? ''}'.trim(),
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${t.namaPelanggan ?? '—'} • ${_fmtDate(t.tglTerima)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _MetaChip(
                          icon: Icons.local_shipping_outlined,
                          label: (t.namaDistributor?.trim().isNotEmpty ?? false)
                              ? t.namaDistributor!.trim()
                              : 'Tanpa distributor',
                        ),
                        _MetaChip(
                          icon: Icons.schedule_rounded,
                          label: _lamaDiPosisi(t.posisiChangedAt),
                        ),
                        _MetaChip(
                          icon: Icons.payments_outlined,
                          label: _displayBiaya(t, currencyFormat),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            (t.statusTerkini ?? '—').replaceAll('_', ' '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _ubahPosisi(t),
                          icon: const Icon(Icons.edit_location_alt_outlined,
                              size: 16),
                          label: const Text('Ubah Posisi'),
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

  Future<void> _ubahPosisi(TransaksiServis transaksi) async {
    if (transaksi.id == null) return;

    final alasanCtrl = TextEditingController();
    String pilihan = _opsiUbahPosisi.contains(transaksi.posisiBarang)
        ? transaksi.posisiBarang!
        : _posisi;
    String? errorAlasan;

    final dikonfirmasi = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('Ubah Posisi Barang'),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${transaksi.noServis ?? '—'} • '
                      '${transaksi.namaBarang ?? transaksi.jenisBarang ?? '—'}',
                      style: Theme.of(dialogContext).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: pilihan,
                      decoration: const InputDecoration(
                        labelText: 'Posisi Baru',
                        border: OutlineInputBorder(),
                      ),
                      items: _opsiUbahPosisi
                          .map((posisi) => DropdownMenuItem(
                                value: posisi,
                                child: Text(_posisiLabel(posisi)),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => pilihan = value);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: alasanCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Alasan Perubahan *',
                        hintText:
                            'Contoh: barang dikembalikan ke gudang servis',
                        errorText: errorAlasan,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        if (errorAlasan != null) {
                          setDialogState(() => errorAlasan = null);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Perubahan manual akan tercatat di riwayat posisi '
                      '(AUTO/MANUAL) dan audit log.',
                      style: Theme.of(dialogContext).textTheme.bodySmall
                          ?.copyWith(
                        color: Theme.of(dialogContext)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () {
                    if (alasanCtrl.text.trim().isEmpty) {
                      setDialogState(
                          () => errorAlasan = 'Alasan wajib diisi');
                      return;
                    }
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Simpan'),
                ),
              ],
            );
          },
        );
      },
    );

    if (dikonfirmasi != true) {
      alasanCtrl.dispose();
      return;
    }

    final alasan = alasanCtrl.text.trim();
    alasanCtrl.dispose();

    try {
      await _repository.updatePosisiServis(transaksi.id!, pilihan, alasan);
      if (!mounted) return;
      AppFeedback.showSuccess(
        context,
        'Posisi ${transaksi.noServis ?? 'barang'} berhasil diperbarui.',
      );
      await _refreshAll();
    } catch (e) {
      if (!mounted) return;
      AppFeedback.showError(
        context,
        AppErrors.userMessageFromException(
          e,
          fallback: 'Gagal mengubah posisi barang.',
        ),
      );
    }
  }

  String _displayBiaya(TransaksiServis t, NumberFormat currencyFormat) {
    final biaya = t.biayaFinal ?? t.estimasiBiaya;
    return biaya == null ? '—' : currencyFormat.format(biaya);
  }

  String _fmtDate(String? value) {
    if (value == null || value.trim().isEmpty) return '—';
    final parsed = DateTime.tryParse(value);
    return parsed == null ? value : DateFormat('dd/MM/yyyy').format(parsed);
  }

  String _fmtDateTime(String? value) {
    if (value == null || value.trim().isEmpty) return 'Belum ada perubahan';
    final parsed = DateTime.tryParse(value);
    return parsed == null
        ? value
        : DateFormat('dd/MM/yyyy HH:mm').format(parsed);
  }

  String _lamaDiPosisi(String? value) {
    if (value == null || value.trim().isEmpty) return '—';
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return '—';
    final days = DateTime.now().difference(parsed).inDays;
    if (days <= 0) return 'Hari ini';
    return days == 1 ? '1 hari' : '$days hari';
  }

  String _posisiLabel(String? posisi) {
    switch ((posisi ?? '').trim().toUpperCase()) {
      case 'GUDANG_SERVIS':
        return 'Gudang Servis';
      case 'SUPPLIER':
        return 'Supplier';
      case 'GUDANG_PUSAT':
        return 'Gudang Pusat';
      case 'KELUAR':
        return 'Keluar';
      default:
        return (posisi?.trim().isNotEmpty ?? false) ? posisi!.trim() : '—';
    }
  }

  Color _posisiColor(String? posisi) {
    switch ((posisi ?? '').trim().toUpperCase()) {
      case 'SUPPLIER':
        return const Color(0xFFEF6C00);
      case 'GUDANG_PUSAT':
        return const Color(0xFF2E7D32);
      case 'GUDANG_SERVIS':
        return const Color(0xFF1565C0);
      default:
        return const Color(0xFF616161);
    }
  }

  IconData _posisiIcon(String? posisi) {
    switch ((posisi ?? '').trim().toUpperCase()) {
      case 'SUPPLIER':
        return Icons.local_shipping_rounded;
      case 'GUDANG_PUSAT':
        return Icons.warehouse_rounded;
      case 'GUDANG_SERVIS':
        return Icons.build_circle_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _SummaryCard({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? color.withValues(alpha: 0.10) : theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? color
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$count',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: selected ? color : theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PosisiBadge extends StatelessWidget {
  final String? posisi;
  final String? sumber;

  const _PosisiBadge({required this.posisi, required this.sumber});

  @override
  Widget build(BuildContext context) {
    final manual = (sumber ?? '').trim().toUpperCase() == 'MANUAL';
    final color = manual ? const Color(0xFF6A1B9A) : const Color(0xFF1565C0);
    final label = manual
        ? 'MANUAL'
        : 'AUTO';

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _SmallBadge(
          text: _label(posisi),
          foreground: color,
          background: color.withValues(alpha: 0.10),
        ),
        _SmallBadge(
          text: label,
          foreground: manual ? color : Colors.grey.shade700,
          background:
              manual ? color.withValues(alpha: 0.10) : Colors.grey.shade100,
        ),
      ],
    );
  }

  String _label(String? value) {
    switch ((value ?? '').trim().toUpperCase()) {
      case 'GUDANG_SERVIS':
        return 'Gudang Servis';
      case 'SUPPLIER':
        return 'Supplier';
      case 'GUDANG_PUSAT':
        return 'Gudang Pusat';
      case 'KELUAR':
        return 'Keluar';
      default:
        return (value?.trim().isNotEmpty ?? false) ? value!.trim() : '—';
    }
  }
}

class _SmallBadge extends StatelessWidget {
  final String text;
  final Color foreground;
  final Color background;

  const _SmallBadge({
    required this.text,
    required this.foreground,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

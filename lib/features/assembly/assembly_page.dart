// ignore_for_file: unused_import

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:my_api_client/my_api_client.dart';
import 'package:stok_anandam/core/auth/current_user_store.dart';
import 'package:stok_anandam/core/network/response_utils.dart';
import 'package:stok_anandam/core/routing/app_router.dart';
import 'package:stok_anandam/core/theme/app_spacing.dart';
import 'package:stok_anandam/features/layout/dashboard_shell.dart';
import 'package:stok_anandam/features/shared/modern_filter.dart';
import 'package:stok_anandam/features/shared/responsive_padding.dart';
import 'package:stok_anandam/core/auth/auth_service.dart';
import 'package:stok_anandam/core/auth/global_state_resetter.dart';
import 'package:stok_anandam/core/widgets/app_feedback.dart';
import 'package:stok_anandam/features/shared/migration_sync_mixin.dart';
import 'package:stok_anandam/injection.dart';
import 'package:stok_anandam/token_storage.dart';
import 'package:stok_anandam/features/presence/mixins/presence_action_mixin.dart';

class AssemblyItem {
  final String label;
  final String? categoryCode;
  Stock? selectedStock;
  double modalValue;
  int quantity;
  double discount;
  List<Stock> availableOptions;
  bool isLoading;
  final Map<String, double> _modalMap = {};
  final Map<String, double> _hargaButtomMap = {};
  String? _searchText;
  String get searchText => _searchText ?? '';
  set searchText(String value) => _searchText = value;

  AssemblyItem({
    required this.label,
    this.categoryCode,
    this.selectedStock,
    this.modalValue = 0.0,
    this.quantity = 1,
    this.discount = 0.0,
    this.availableOptions = const [],
    this.isLoading = false,
    String searchText = '',
  }) : _searchText = searchText;

  double get price =>
      double.tryParse(
          (selectedStock as dynamic)?.finalPricelist?.toString() ?? '0') ??
      0.0;
  double get total => (price - discount) * quantity;

  double get hpp {
    final val = double.tryParse(
            (selectedStock as dynamic)?.hargaHpp?.toString() ?? '0') ??
        0.0;
    if (val > 0) return val;
    return modal;
  }
  double get modal {
    final id = selectedStock?.id?.toString() ?? '';
    return _modalMap[id] ?? 0.0;
  }

  /// Harga Bottom dari API (Modal Final + persen). Dipakai sebagai harga
  /// acuan yang tampil di sebelah stok; margin tetap memakai [modal].
  double get hargaButtom {
    final id = selectedStock?.id?.toString() ?? '';
    return _hargaButtomMap[id] ?? 0.0;
  }
}

class AssemblyPage extends StatefulWidget {
  const AssemblyPage({super.key});

  @override
  State<AssemblyPage> createState() => _AssemblyPageState();
}

/// Helper model for parsed rakitan lines
class _ParsedRakitanLine {
  final String itemName;
  final int quantity;
  _ParsedRakitanLine({required this.itemName, required this.quantity});
}

/// Global state for Assembly to persist items across navigation
class _AssemblyState {
  _AssemblyState._();
  static List<AssemblyItem> items = [
    AssemblyItem(label: 'Processor', categoryCode: 'PROC'),
    AssemblyItem(label: 'Motherboard', categoryCode: 'MB'),
    AssemblyItem(label: 'VGA', categoryCode: 'VGA'),
    AssemblyItem(label: 'RAM', categoryCode: 'RAM'),
    AssemblyItem(label: 'SSD', categoryCode: 'SSD'),
    AssemblyItem(label: 'Harddisk', categoryCode: 'HDIN3'),
    AssemblyItem(label: 'Power Supply', categoryCode: 'PSU'),
    AssemblyItem(label: 'Casing', categoryCode: 'CS'),
    AssemblyItem(label: 'CPU COOLER', categoryCode: 'CLR'),
    AssemblyItem(label: 'FAN', categoryCode: 'FAN'),
    AssemblyItem(label: 'Keyboard Mouse', categoryCode: 'KB,MS,KBM'),
    AssemblyItem(label: 'LCD', categoryCode: 'LCD'),
  ];
  static bool initialized = false;

  static void reset() {
    items = [
      AssemblyItem(label: 'Processor', categoryCode: 'PROC'),
      AssemblyItem(label: 'Motherboard', categoryCode: 'MB'),
      AssemblyItem(label: 'VGA', categoryCode: 'VGA'),
      AssemblyItem(label: 'RAM', categoryCode: 'RAM'),
      AssemblyItem(label: 'SSD', categoryCode: 'SSD'),
      AssemblyItem(label: 'Harddisk', categoryCode: 'HDIN3'),
      AssemblyItem(label: 'Power Supply', categoryCode: 'PSU'),
      AssemblyItem(label: 'Casing', categoryCode: 'CS'),
      AssemblyItem(label: 'CPU COOLER', categoryCode: 'CLR'),
      AssemblyItem(label: 'FAN', categoryCode: 'FAN'),
      AssemblyItem(label: 'Keyboard Mouse', categoryCode: 'KB,MS,KBM'),
      AssemblyItem(label: 'LCD', categoryCode: 'LCD'),
    ];
    initialized = false;
  }
}

class _AssemblyPageState extends State<AssemblyPage> with MigrationSyncMixin, PresenceActionMixin {
  bool _loadingAll = false;
  bool _cekRakitanLoading = false;

  @override
  void initState() {
    super.initState();
    GlobalStateResetter.register(_AssemblyState.reset);

    // Ensure items are populated even if reset hasn't been called
    if (_AssemblyState.items.isEmpty) {
      _AssemblyState.reset();
    }

    if (!_AssemblyState.initialized) {
      _loadAllCategories();
      _AssemblyState.initialized = true;
    }
    fetchLastSync();
  }

  Future<void> _loadAllCategories() async {
    setState(() => _loadingAll = true);
    final futures = <Future>[];
    for (var item in _AssemblyState.items) {
      futures.add(_loadCategoryOptions(item));
    }
    await Future.wait(futures);
    if (mounted) setState(() => _loadingAll = false);
  }

  Future<void> _onRefresh() async {
    await _loadAllCategories();
  }

  void _clearItems() {
    setState(() {
      _AssemblyState.items = [
        AssemblyItem(label: 'Processor', categoryCode: 'PROC'),
        AssemblyItem(label: 'Motherboard', categoryCode: 'MB'),
        AssemblyItem(label: 'VGA', categoryCode: 'VGA'),
        AssemblyItem(label: 'RAM', categoryCode: 'RAM'),
        AssemblyItem(label: 'SSD', categoryCode: 'SSD'),
        AssemblyItem(label: 'Harddisk', categoryCode: 'HDIN3'),
        AssemblyItem(label: 'Power Supply', categoryCode: 'PSU'),
        AssemblyItem(label: 'Casing', categoryCode: 'CS'),
        AssemblyItem(label: 'CPU COOLER', categoryCode: 'CLR'),
        AssemblyItem(label: 'FAN', categoryCode: 'FAN'),
        AssemblyItem(label: 'Keyboard Mouse', categoryCode: 'KB,MS,KBM'),
        AssemblyItem(label: 'LCD', categoryCode: 'LCD'),
      ];
      _loadAllCategories();
    });
  }

  Future<void> _loadCategoryOptions(AssemblyItem item) async {
    setState(() => item.isLoading = true);
    try {
      final dio = getIt<MyApiClient>().dio;
      final List<String?> categoriesToFetch =
          item.categoryCode?.split(',') ?? <String?>[null];

      final futures =
          categoriesToFetch.map((cat) => dio.get<Map<String, dynamic>>(
                '/api/v1/stock',
                queryParameters: {
                  'size': 5000,
                  if (cat != null) 'categories': [cat],
                  if (cat == null && item.label != 'Lain-lain')
                    'search': item.label,
                  'sortBy': 'itemName',
                  'direction': 'asc',
                },
              ));

      final responses = await Future.wait(futures);
      final List<dynamic> allContent = [];

      for (var response in responses) {
        final data = response.data;
        if (data != null && isResponseSuccess(data['status'])) {
          final content =
              data['data'] is List ? data['data'] : data['data']?['content'];
          if (content is List) {
            allContent.addAll(content);
          }
        }
      }

      setState(() {
        final rawOptions = allContent.map((e) {
          final map = Map<String, dynamic>.from(e as Map);
          // API returns totalStok for lists, but Stock model expects finalStok
          if (map['finalStok'] == null && map['totalStok'] != null) {
            map['finalStok'] = map['totalStok'];
          }
          final stock = Stock.fromJson(map);
          final id = stock.id?.toString() ?? '';
          if (id.isNotEmpty) {
            item._modalMap[id] =
                double.tryParse(map['modal']?.toString() ?? '0') ?? 0.0;
            item._hargaButtomMap[id] =
                double.tryParse(map['hargaButtom']?.toString() ?? '0') ?? 0.0;
          }
          return stock;
        }).where((s) {
          // Strict category filtering if categoryCode is specified
          if (item.categoryCode != null) {
            final validCats = item.categoryCode!.split(',');
            return validCats.contains(s.kategoriItemcode?.toString());
          }
          return true;
        }).toList();

        // deduplicate options by id just in case
        final uniqueOptions = <String, Stock>{};
        for (var opt in rawOptions) {
          final id = opt.id?.toString() ?? '';
          if (id.isNotEmpty) {
            uniqueOptions[id] = opt;
          } else {
            // fallback if id is somehow empty
            final String code =
                opt.itemCode?.toString() ?? opt.hashCode.toString();
            uniqueOptions[code] = opt;
          }
        }

        item.availableOptions = uniqueOptions.values.toList();
        item.availableOptions.sort((a, b) => (a.itemName?.toString() ?? '')
            .compareTo(b.itemName?.toString() ?? ''));
      });
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(
            context, 'Terjadi kesalahan koneksi saat memuat ${item.label}.');
      }
    } finally {
      if (mounted) setState(() => item.isLoading = false);
    }
  }

  void _copyDataToClipboard() {
    final buffer = StringBuffer();

    for (var item in _AssemblyState.items) {
      if (item.selectedStock != null) {
        final name = ((item.selectedStock?.itemName ??
                item.selectedStock?.itemCode ??
                'Unnamed') as String)
            .toUpperCase();
        final qty = item.quantity;
        final totalRow = _formatCurrency(item.total).replaceAll('Rp ', '');
        buffer.writeln('- |x$qty| $name *@$totalRow*');
      }
    }

    buffer.writeln('');
    buffer.writeln(
        'TOTAL : ${_formatCurrency(_grandTotal).replaceAll('Rp ', '')}');

    Clipboard.setData(ClipboardData(text: buffer.toString()));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle_outline, color: Colors.white),
              SizedBox(width: 12),
              Text('Data rakitan berhasil disalin!'),
            ],
          ),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          backgroundColor: Theme.of(context).colorScheme.primary,
        ),
      );
    }
  }

  void _addItem() {
    setState(() {
      final newItem = AssemblyItem(label: 'Lain-lain');
      _AssemblyState.items.add(newItem);
      _loadCategoryOptions(newItem);
    });
  }

  // ── Cek Rakitan: parse pasted data, lookup stock, auto-fill ──

  void _showCekRakitanDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.find_in_page_rounded, size: 22),
              SizedBox(width: 8),
              Text('Cek Rakitan', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Paste data rakitan dari format "Salin Data Rakitan" di bawah ini:',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: controller,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText:
                        '- |x1| I3 12100 BOX *@3.200.000*\n- |x1| ASUS H510M-K R2.0 PRIME *@1.300.000*\n\nTOTAL : 169.500.000',
                    hintStyle: TextStyle(fontSize: 11),
                    contentPadding: EdgeInsets.all(12),
                  ),
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                _processCekRakitan(controller.text);
              },
              icon: const Icon(Icons.search_rounded, size: 16),
              label: const Text('Cek'),
            ),
          ],
        );
      },
    );
  }

  /// Parse pasted rakitan text and auto-fill matching stocks into categories.
  ///
  /// Format per line: `- |x{qty}| {ITEM_NAME} *@{price}*`
  /// Ignores blank lines and the TOTAL line.
  void _processCekRakitan(String raw) async {
    final lines = raw.split('\n').where((l) => l.trim().isNotEmpty).toList();

    // Regex to match: - |x1| ITEM NAME HERE *@1.300.000*
    final lineRegex = RegExp(
      r'^\s*-\s*\|x(\d+)\|\s+(.+?)\s+\*@([\d.]+)\*\s*$',
    );

    final List<_ParsedRakitanLine> parsed = [];

    for (final line in lines) {
      // Skip TOTAL line
      if (line.trim().toUpperCase().startsWith('TOTAL')) continue;

      final match = lineRegex.firstMatch(line.trim());
      if (match != null) {
        final qty = int.tryParse(match.group(1) ?? '1') ?? 1;
        final itemName = match.group(2)?.trim() ?? '';
        parsed.add(_ParsedRakitanLine(itemName: itemName, quantity: qty));
      }
    }

    if (parsed.isEmpty) {
      if (mounted) {
        AppFeedback.showError(context, 'Tidak ada data rakitan yang valid untuk di-decode.');
      }
      return;
    }

    // Ensure all categories are loaded before matching
    setState(() => _cekRakitanLoading = true);
    if (!_AssemblyState.initialized) {
      await _loadAllCategories();
      _AssemblyState.initialized = true;
    }

    // Reset all selections first
    _clearItems();
    // Wait for categories to reload
    await _loadAllCategories();

    int matchedCount = 0;
    int notFoundCount = 0;
    final List<String> notFoundItems = [];

    for (final p in parsed) {
      final searchName = p.itemName.toUpperCase();
      bool found = false;

      // Search across ALL assembly categories for a matching stock
      for (final assemblyItem in _AssemblyState.items) {
        if (assemblyItem.selectedStock != null) continue; // already filled

        for (final stock in assemblyItem.availableOptions) {
          final stockName =
              (stock.itemName ?? stock.itemCode ?? '').toString().toUpperCase();
          if (stockName == searchName) {
            assemblyItem.selectedStock = stock;
            assemblyItem.quantity = p.quantity;
            found = true;
            matchedCount++;
            break;
          }
        }
        if (found) break;
      }

      // If not found in predefined categories, search ALL categories and add as 'Lain-lain'
      if (!found) {
        for (final assemblyItem in _AssemblyState.items) {
          for (final stock in assemblyItem.availableOptions) {
            final stockName =
                (stock.itemName ?? stock.itemCode ?? '').toString().toUpperCase();
            // Try partial/contains match as fallback
            if (stockName.contains(searchName) || searchName.contains(stockName)) {
              if (assemblyItem.selectedStock == null) {
                assemblyItem.selectedStock = stock;
                assemblyItem.quantity = p.quantity;
                found = true;
                matchedCount++;
                break;
              }
            }
          }
          if (found) break;
        }
      }

      if (!found) {
        notFoundCount++;
        notFoundItems.add(p.itemName);
      }
    }

    setState(() => _cekRakitanLoading = false);

    if (mounted) {
      // Show result summary
      final theme = Theme.of(context);
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(
                notFoundCount == 0
                    ? Icons.check_circle_rounded
                    : Icons.info_outline_rounded,
                color: notFoundCount == 0 ? const Color(0xFF10B981) : Colors.orange,
                size: 22,
              ),
              const SizedBox(width: 8),
              const Text('Hasil Cek Rakitan',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '✅ Ditemukan: $matchedCount item',
                style: const TextStyle(
                    fontSize: 13, color: Color(0xFF10B981), fontWeight: FontWeight.w600),
              ),
              if (notFoundCount > 0) ...[
                const SizedBox(height: 6),
                Text(
                  '❌ Tidak ditemukan: $notFoundCount item',
                  style: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                const Text('Item tidak ditemukan (stok 0 / tidak tersedia):',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                ...notFoundItems.map(
                  (name) => Padding(
                    padding: const EdgeInsets.only(left: 8, bottom: 2),
                    child: Text(
                      '• $name',
                      style: TextStyle(
                          fontSize: 11, color: theme.colorScheme.error),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Data telah di-autofill ke masing-masing kategori.\nSilakan cek ringkasan biaya di bawah.',
                style: TextStyle(
                    fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  double get _grandTotal =>
      _AssemblyState.items.fold(0.0, (sum, item) => sum + item.total);

  double get _totalModal => _AssemblyState.items
      .fold(0.0, (sum, item) => sum + (item.modal * item.quantity));

  double get _totalBottom => _AssemblyState.items
      .fold(0.0, (sum, item) => sum + (item.hargaButtom * item.quantity));

  /// Untuk ADMIN, MANAGER, SPV: dasar biaya adalah Modal Final.
  /// Untuk selain itu: dasar biaya adalah Harga Bottom.
  double get _effectiveCost => _canSeeCost ? _totalModal : _totalBottom;

  double get _totalLaba => _grandTotal - _effectiveCost;

  /// Persentase Margin = Margin / Dasar Biaya * 100
  double get _marginPct =>
      _effectiveCost <= 0 ? 0.0 : (_totalLaba / _effectiveCost) * 100;

  /// HPP & Modal Final hanya untuk SPV, ADMIN, dan MANAGER.
  bool get _canSeeCost {
    final role = getIt<CurrentUserStore>().userRole?.toUpperCase() ?? '';
    return role == 'ADMIN' || role == 'MANAGER' || role.contains('SPV');
  }

  String _formatCurrency(double value) {
    final bool isNegative = value < 0;
    final double absVal = value.abs();
    final String s = absVal.toStringAsFixed(0);
    final reversed = s.split('').reversed.join();
    final chunks = <String>[];
    for (int i = 0; i < reversed.length; i += 3) {
      final end = (i + 3 < reversed.length) ? i + 3 : reversed.length;
      chunks.add(reversed.substring(i, end));
    }
    final formatted = chunks.join('.').split('').reversed.join();
    return isNegative ? '-Rp $formatted' : 'Rp $formatted';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DashboardShell(
      currentRoute: AppRoutes.rakitan,
      onScan: () => context.pushNamed(AppRoutes.scanner),
      userName: getIt<CurrentUserStore>().displayName,
      userRole: getIt<CurrentUserStore>().userRole,
      headerActionLabel: 'Sync Migrasi',
      headerActionIcon: Icons.sync_rounded,
      onHeaderAction: () =>
          showSyncMigrationDialog(onCustomSuccess: _loadAllCategories),
      onRefresh: _loadingAll ? null : _onRefresh,
      lastSync: lastSyncFormatted,
      onNavigate: (route) => context.go(route),
      onLogout: () async {
        await getIt<AuthService>().logout();
        if (context.mounted) {
          context.go(AppRoutes.login);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: RefreshIndicator(
          onRefresh: _onRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: ResponsivePadding.all(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Rakitan PC',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (_loadingAll)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  elevation: 0,
                  color: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      ..._AssemblyState.items.asMap().entries.map((entry) {
                        final index = entry.key;
                        final item = entry.value;
                        return _buildCategoryRow(item, index);
                      }),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: _addItem,
                            icon: const Icon(Icons.add_circle_outline_rounded),
                            label: const Text('Tambah Komponen'),
                            style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _clearItems,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Reset'),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ],
                      ),
                      if (_canSeeCost) ...[
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _cekRakitanLoading ? null : _showCekRakitanDialog,
                          icon: _cekRakitanLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.find_in_page_rounded, size: 18),
                          label: Text(
                            _cekRakitanLoading ? 'Memproses...' : 'Cek Rakitan',
                            style: const TextStyle(fontSize: 13),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.teal,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _buildSummarySection(theme),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryRow(AssemblyItem item, int index) {
    final theme = Theme.of(context);

    // --- LOGIKA KONDISI KRITIS ---
    // ADMIN, MANAGER, SPV: peringatan jika harga di bawah/sama dengan modal final.
    // Role lainnya: peringatan jika harga di bawah/sama dengan harga bottom.
    final double itemCost = _canSeeCost ? item.modal : item.hargaButtom;
    final bool isCriticalMargin = item.selectedStock != null &&
        itemCost > 0 &&
        item.total <= (itemCost * item.quantity);
    // -----------------------------

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        // --- PERUBAHAN 1: BORDER & GLOW EFFECT ---
        border: Border.all(
          color: isCriticalMargin
              ? theme.colorScheme.error // Merah tegas jika kritis
              : (item.selectedStock != null
                  ? theme.colorScheme.primary.withValues(alpha: 0.2)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
          width:
              isCriticalMargin ? 1.5 : 1.0, // Sedikit lebih tebal jika kritis
        ),
        boxShadow: isCriticalMargin
            ? [
                BoxShadow(
                  color: theme.colorScheme.error.withValues(alpha: 0.25),
                  blurRadius: 12,
                  spreadRadius: 1,
                )
              ]
            : null, // Beri efek glow merah jika kritis
        // ------------------------------------------
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // HEADER CONTAINER
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              // --- PERUBAHAN 2: WARNA HEADER SOLID ---
              color: isCriticalMargin
                  ? theme
                      .colorScheme.errorContainer // Background merah muda solid
                  : (item.selectedStock != null
                      ? theme.colorScheme.primary.withValues(alpha: 0.05)
                      : theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.3)),
              // ---------------------------------------
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                Icon(
                  _getCategoryIcon(item.label),
                  size: 16,
                  // --- PERUBAHAN 3: WARNA ICON HEADER ---
                  color: isCriticalMargin
                      ? theme.colorScheme.onErrorContainer
                      : (item.selectedStock != null
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant),
                  // --------------------------------------
                ),
                const SizedBox(width: 8),
                Text(
                  item.label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    // --- PERUBAHAN 4: WARNA TEKS HEADER ---
                    color: isCriticalMargin
                        ? theme.colorScheme.onErrorContainer
                        : (item.selectedStock != null
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant),
                    // --------------------------------------
                  ),
                ),
                const Spacer(),
                if (item.categoryCode == null && item.label == 'Lain-lain')
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      // Sesuaikan warna hapus agar tetap kelihatan di header merah
                      color: isCriticalMargin
                          ? theme.colorScheme.onErrorContainer
                              .withValues(alpha: 0.8)
                          : theme.colorScheme.error.withValues(alpha: 0.8),
                    ),
                    onPressed: () {
                      setState(() {
                        _AssemblyState.items.removeAt(index);
                      });
                    },
                  ),

                // --- BAGIAN HARGA & WARNING ICON (REVISI) ---
                if (item.isLoading)
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (item.selectedStock != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isCriticalMargin) ...[
                        // --- PERUBAHAN 5: ICON LEBIH BESAR & MENCOLOK ---
                        Tooltip(
                          message: _canSeeCost
                              ? 'PERINGATAN: Harga jual di bawah atau sama dengan modal!'
                              : 'PERINGATAN: Harga jual di bawah atau sama dengan harga bottom!',
                          triggerMode: TooltipTriggerMode.tap,
                          showDuration: const Duration(seconds: 4),
                          child: Icon(
                            Icons
                                .warning_amber_rounded, // Gunakan icon warning yang lebih tegas
                            size: 20, // Perbesar sedikit
                            color: theme.colorScheme.error,
                          ),
                        ),
                        // ------------------------------------------------
                        const SizedBox(width: 6),
                      ],
                      Text(
                        _formatCurrency(item.total),
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: isCriticalMargin
                              ? 16
                              : null, // Perbesar font jika kritis
                          color: isCriticalMargin
                              ? theme.colorScheme.error
                              : theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                // -----------------------------------
              ],
            ),
          ),

          // CONTENT AREA
          Container(
            // --- PERUBAHAN 6: BACKDROP TINT PADA KONTEN ---
            decoration: BoxDecoration(
              color: isCriticalMargin
                  ? theme.colorScheme.error
                      .withValues(alpha: 0.02) // Tint merah sangat tipis
                  : null,
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(12)),
            ),
            // ----------------------------------------------
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSearchableDropdown(item),
                if (item.selectedStock != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _canSeeCost
                                  ? 'Stok: ${item.selectedStock?.finalStok ?? 0} | Hpp: ${item.hpp > 0 ? _formatCurrency(item.hpp) : '—'} | Bottom: ${item.hargaButtom > 0 ? _formatCurrency(item.hargaButtom) : '—'}'
                                  : 'Stok: ${item.selectedStock?.finalStok ?? 0} | Bottom: ${item.hargaButtom > 0 ? _formatCurrency(item.hargaButtom) : '—'}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _QuantitySelector(
                              value: item.quantity,
                              onChanged: (val) {
                                setState(() => item.quantity = val);
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Potongan Harga',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildDiscountInput(item),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _getCategoryIcon(String label) {
    switch (label.toLowerCase()) {
      case 'processor':
        return Icons.memory_rounded;
      case 'motherboard':
        return Icons.developer_board_rounded;
      case 'vga':
        return Icons.videogame_asset_rounded;
      case 'ram':
        return Icons.storage_rounded;
      case 'ssd':
      case 'harddisk':
        return Icons.save_rounded;
      case 'power supply':
        return Icons.power_rounded;
      case 'casing':
        return Icons.inventory_2_rounded;
      case 'cpu cooler':
      case 'fan':
        return Icons.air_rounded;
      case 'keyboard mouse':
      case 'keyboard':
        return Icons.keyboard_rounded;
      case 'lcd':
        return Icons.monitor_rounded;
      default:
        return Icons.extension_rounded;
    }
  }

  Widget _buildSearchableDropdown(AssemblyItem item) {
    return SearchableDropdown<Stock>(
      label: item.label,
      hintText: 'Pilih ${item.label}',
      value: item.selectedStock,
      options: item.availableOptions,
      displayText: (s) {
        final name = s.itemName ?? s.itemCode ?? 'Unnamed';
        final stok = s.finalStok ?? 0;
        final pricelist = _formatCurrency(
            double.tryParse((s as dynamic).finalPricelist?.toString() ?? '0') ??
                0);
        return '$name | $stok | $pricelist';
      },
      selectedDisplayText: (s) {
        final name = s.itemName ?? s.itemCode ?? 'Unnamed';
        final stok = s.finalStok ?? 0;
        final finalPricelist = _formatCurrency(
            double.tryParse((s as dynamic).finalPricelist?.toString() ?? '0') ??
                0);
        return '$name | $stok | $finalPricelist';
      },
      onChanged: (val) {
        setState(() {
          item.selectedStock = val;
        });
      },
      initialSearchText: item.searchText,
      onSearchChanged: (val) {
        item.searchText = val;
      },
      width: double.infinity,
    );
  }

  Widget _buildDiscountInput(AssemblyItem item) {
    // Format angka awal untuk mengisi controller, pastikan memakai pemisah ribuan
    final formattedDiscount = item.discount == 0
        ? '0'
        : item.discount.toInt().toString().replaceAllMapped(
            RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]}.');

    return TextField(
      decoration: const InputDecoration(
        labelText: 'Potongan',
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        isDense: true,
        prefixText: 'Rp ',
      ),
      keyboardType: TextInputType.number,
      // Fitur 1: Memaksa input angka dan menambahkan titik separator secara live
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        TextInputFormatter.withFunction((oldValue, newValue) {
          if (newValue.text.isEmpty) return newValue;

          // Hapus titik sebelum format ulang agar tidak error
          final intValue = int.tryParse(newValue.text.replaceAll('.', '')) ?? 0;
          final formatted = intValue.toString().replaceAllMapped(
              RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]}.');

          return TextEditingValue(
            text: formatted,
            selection: TextSelection.collapsed(offset: formatted.length),
          );
        }),
      ],
      onChanged: (val) {
        setState(() {
          // Bersihkan titik sebelum mengubah ke double untuk dimasukkan ke state
          item.discount = double.tryParse(val.replaceAll('.', '')) ?? 0.0;
        });
      },
      controller: TextEditingController(text: formattedDiscount)
        ..selection = TextSelection.collapsed(offset: formattedDiscount.length),
    );
  }

  Widget _buildSummarySection(ThemeData theme) {
    final bool hasItems =
        _AssemblyState.items.any((i) => i.selectedStock != null);
    final bool isProfit = _totalLaba >= 0;
    final Color profitColor =
        isProfit ? const Color(0xFF10B981) : theme.colorScheme.error;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _totalLaba < 0 && hasItems
              ? theme.colorScheme.error.withValues(alpha: 0.5)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header / Title
          Row(
            children: [
              Icon(Icons.calculate_outlined,
                  size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Text(
                _canSeeCost ? 'Ringkasan Biaya & Margin' : 'Ringkasan Jual & Margin',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Ultra Compact Metrics (2 rows x 2 columns on mobile, 1 row on desktop)
          LayoutBuilder(builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 600;
            final costMobileTitle = _canSeeCost ? 'Modal' : 'Bottom';
            final costDesktopTitle =
                _canSeeCost ? 'Total Modal' : 'Total Bottom';
            final marginPctTitle =
                _canSeeCost ? 'Margin (% Modal)' : 'Margin (% Bottom)';

            if (isMobile) {
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricTile(
                          title: costMobileTitle,
                          value: _formatCurrency(_effectiveCost),
                          icon: Icons.account_balance_wallet_outlined,
                          color: Colors.blueGrey.shade700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricTile(
                          title: 'Jual',
                          value: _formatCurrency(_grandTotal),
                          icon: Icons.shopping_cart_outlined,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricTile(
                          title: _canSeeCost ? 'Laba' : 'Margin',
                          value: _formatCurrency(_totalLaba),
                          icon: isProfit
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          color: profitColor,
                          isBold: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildMetricTile(
                          title: 'Margin',
                          value:
                              '${_totalLaba >= 0 ? '+' : ''}${_marginPct.toStringAsFixed(1)}%',
                          icon: Icons.percent_rounded,
                          color: profitColor,
                          isBold: true,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            } else {
              return Row(
                children: [
                  Expanded(
                    child: _buildMetricTile(
                      title: costDesktopTitle,
                      value: _formatCurrency(_effectiveCost),
                      icon: Icons.account_balance_wallet_outlined,
                      color: Colors.blueGrey.shade700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricTile(
                      title: 'Total Jual',
                      value: _formatCurrency(_grandTotal),
                      icon: Icons.shopping_cart_outlined,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricTile(
                      title: 'Margin',
                      value: _formatCurrency(_totalLaba),
                      icon: isProfit
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      color: profitColor,
                      isBold: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricTile(
                      title: marginPctTitle,
                      value:
                          '${_totalLaba >= 0 ? '+' : ''}${_marginPct.toStringAsFixed(1)}%',
                      icon: Icons.percent_rounded,
                      color: profitColor,
                      isBold: true,
                    ),
                  ),
                ],
              );
            }
          }),

          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Text(
            'Detail Item Rakitan:',
            style: theme.textTheme.labelSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          ..._AssemblyState.items
              .where((i) => i.selectedStock != null)
              .map((i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${i.label}: ${i.selectedStock?.itemName ?? i.selectedStock?.itemCode}',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(fontSize: 11),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'x${i.quantity}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  )),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _copyDataToClipboard,
            icon: const Icon(Icons.copy_all_rounded, size: 16),
            label: const Text('Salin Data Rakitan',
                style: TextStyle(fontSize: 13)),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    bool isBold = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                    height: 1.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isBold ? FontWeight.w900 : FontWeight.bold,
                      color: color,
                      height: 1.15,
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
}

class _QuantitySelector extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _QuantitySelector({
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove, size: 18),
            onPressed: value > 1 ? () => onChanged(value - 1) : null,
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              value.toString(),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add, size: 18),
            onPressed: () => onChanged(value + 1),
          ),
        ],
      ),
    );
  }
}

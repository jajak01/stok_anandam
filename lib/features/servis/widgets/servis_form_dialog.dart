import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stok_anandam/core/auth/current_user_store.dart';
import 'package:stok_anandam/core/errors/app_errors.dart';
import 'package:stok_anandam/core/widgets/app_feedback.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/pelanggan_servis.dart';
import '../models/klaim_distributor.dart';
import '../models/transaksi_servis.dart';
import '../repositories/servis_repository.dart';
import '../utils/servis_mask_utils.dart';
import '../utils/servis_print_utils.dart';
import '../api/servis_api.dart';
import 'package:stok_anandam/injection.dart';
import 'package:stok_anandam/data/api_new_endpoints.dart';

class ServisFormDialog extends StatefulWidget {
  const ServisFormDialog({super.key});

  @override
  State<ServisFormDialog> createState() => _ServisFormDialogState();
}

// 1. Tambahkan SingleTickerProviderStateMixin untuk Animasi
class _ServisFormDialogState extends State<ServisFormDialog>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final ServisRepository _repository = getIt<ServisRepository>();
  final ApiNewEndpoints _api = getIt<ApiNewEndpoints>();
  final ServisApi _servisApi = getIt<ServisApi>();

  // --- STATE VARIABLES ---
  bool _isLoadingPelanggan = true;
  bool _isLoading = false;
  bool _isCheckingSn = false;
  bool _isSnLocked = false;
  bool _isSupplierLocked = false;

  List<PelangganServis> _pelangganList = [];
  PelangganServis? _selectedPelanggan;

  String _tipeNota = 'SERVIS';

  // --- SN Check State ---
  String? _snCheckResult; // 'found', 'not_found', 'error'
  String? _snCheckDetail;
  List<ItemSerialNumberResponse>? _snBlItems; // BL (SN Masuk + Old Data)
  List<ItemSerialNumberResponse>? _snJlItems; // JL (SN Keluar)

  // --- FORM CONTROLLERS ---
  final _jenisBarangCtrl = TextEditingController();
  final _merekCtrl = TextEditingController();
  final _supplierPembelianCtrl = TextEditingController();
  final _noNotaSupplierCtrl = TextEditingController();
  final _modelSeriCtrl = TextEditingController();
  final _kelengkapanCtrl = TextEditingController();
  final _kerusakanCtrl = TextEditingController();
  final _dpCtrl = TextEditingController();
  final _estimasiBiayaCtrl = TextEditingController();
  final _snCtrl = TextEditingController();

  // --- PELANGGAN SEARCH ---
  Timer? _pelangganDebounce;

  // --- KLAIM DISTRIBUTOR CONTROLLERS ---
  final _namaDistributorCtrl = TextEditingController();
  final _alamatDistributorCtrl = TextEditingController();
  final _resiPengirimanCtrl = TextEditingController();
  final _biayaKlaimCtrl = TextEditingController();

  Timer? _snDebounce;

  // --- VARIABEL ANIMASI ---
  late AnimationController _animController;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _loadPelanggan();

    // Setup Animasi Meluncur & Pudar (400ms untuk kehalusan premium)
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeIn,
    );

    // Jalankan animasi saat dialog dibuka
    _animController.forward();
  }

  void _onPelangganSearchChanged(String query) {
    _pelangganDebounce?.cancel();
    _pelangganDebounce = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      final q = query.trim();
      if (q.isNotEmpty) {
        _searchPelanggan(q);
      } else {
        _loadPelanggan();
      }
    });
  }

  Future<void> _searchPelanggan(String query) async {
    if (query.isEmpty) {
      _loadPelanggan();
      return;
    }

    try {
      final parsedList = await _repository.getPelangganServis(
        search: query,
        size: 100,
      );
      if (mounted) {
        setState(() {
          _pelangganList = parsedList.content;
        });
      }
    } catch (e) {
      debugPrint('Gagal search pelanggan: $e');
    }
  }

  Future<void> _loadPelanggan() async {
    setState(() => _isLoadingPelanggan = true);
    try {
      final parsedList = await _repository.getPelangganServis(size: 200);
      if (mounted) {
        setState(() {
          _pelangganList = parsedList.content;
          _isLoadingPelanggan = false;
        });
      }
    } catch (e) {
      debugPrint('Gagal load pelanggan: $e');
      if (mounted) {
        setState(() => _isLoadingPelanggan = false);
      }
    }
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$day/$month/$year';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedPelanggan == null) {
      AppFeedback.showError(context, 'Pilih Pelanggan terlebih dahulu!');
      return;
    }

    // Validasi tambahan untuk klaim
    final isKlaim = _tipeNota == 'KLAIM';
    if (isKlaim && _namaDistributorCtrl.text.trim().isEmpty) {
      AppFeedback.showError(context, 'Nama Distributor wajib diisi untuk klaim garansi!');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final payload = {
        "pelangganId": _selectedPelanggan!.id,
        "jenisBarang": _jenisBarangCtrl.text.trim(),
        "namaBarang": _jenisBarangCtrl.text.trim(),
        "supplierPembelian": _supplierPembelianCtrl.text.trim(),
        "namaDistributor": _namaDistributorCtrl.text.trim(),
        "noNotaSupplier": _noNotaSupplierCtrl.text.trim(),
        "merek": _merekCtrl.text.trim(),
        "modelSeri": _modelSeriCtrl.text.trim(),
        "kerusakan": _kerusakanCtrl.text.trim(),
        "kelengkapan": _kelengkapanCtrl.text.trim(),
        "dp": double.tryParse(_dpCtrl.text.trim()) ?? 0.0,
        "estimasiBiaya": double.tryParse(_estimasiBiayaCtrl.text.trim()) ?? 0.0,
        "tipeNota": _tipeNota,
      };

      final response = await _repository.createTransaksiServis(payload);

      if (mounted) {
        if (isKlaim) {
          // Langsung buat klaim distributor dengan data dari form
          try {
            final cleanedBiaya = _biayaKlaimCtrl.text
                .replaceAll('.', '')
                .replaceAll(',', '')
                .trim();
            final klaim = KlaimDistributor(
              namaDistributor: _namaDistributorCtrl.text.trim(),
              alamatDistributor: _alamatDistributorCtrl.text.trim(),
              resiPengiriman: _resiPengirimanCtrl.text.trim(),
              biayaKlaim: double.tryParse(cleanedBiaya) ?? 0.0,
            );
            await _repository.createKlaimDistributor(
                response.id ?? '', klaim.toJsonCreate());
          } catch (e) {
            debugPrint('Gagal membuat klaim: $e');
          }

          if (mounted) {
            // Modal 1: Print options
            await _showPrintOptions(response);
            // Modal 2: WA notification
            await _showWaNotificationOption(response);
            Navigator.of(context).pop(response);
          }
        } else {
          if (mounted) {
            // Modal 1: Print tanda terima
            await _showPrintOptions(response);
            // Modal 2: WA notification
            await _showWaNotificationOption(response);
            Navigator.of(context).pop(response);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, AppErrors.userMessageFromException(
          e,
          fallback: 'Gagal membuat nota servis. Coba lagi.',
        ));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Modal 1: Tanya apakah ingin cetak nota sekarang?
  Future<void> _showPrintOptions(TransaksiServis servis) async {
    final isKlaim = servis.statusTerkini?.startsWith('KLAIM') == true;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.print_rounded, color: Colors.blue),
            SizedBox(width: 8),
            Expanded(child: Text('Cetak Dokumen')),
          ],
        ),
        content: Text(
          isKlaim
              ? 'Nota klaim berhasil dibuat. Pilih dokumen yang ingin dicetak:'
              : 'Servis berhasil dibuat. Apakah Anda ingin mencetak Tanda Terima Servis sekarang?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Nanti Saja'),
          ),
          if (isKlaim) ...[
            OutlinedButton.icon(
              onPressed: () => Navigator.of(ctx).pop('pengantar'),
              icon: const Icon(Icons.local_shipping, size: 18),
              label: const Text('Label Pengantar'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.orange.shade700,
              ),
            ),
            const SizedBox(width: 8),
          ],
          ElevatedButton.icon(
            onPressed: () => Navigator.of(ctx).pop('servis'),
            icon: const Icon(Icons.receipt_long, size: 18),
            label: Text(isKlaim ? 'Nota Servis' : 'Cetak'),
          ),
        ],
      ),
    );

    if (result == 'servis') {
      ServisPrintUtils.printNotaServis(servis);
    } else if (result == 'pengantar') {
      ServisPrintUtils.printNotaPengantarKlaim(servis.id ?? '');
    }
  }

  /// Modal 2: Tanya apakah ingin kirim notifikasi WA ke pelanggan?
  Future<void> _showWaNotificationOption(TransaksiServis servis) async {
    if (servis.noTelepon == null || servis.noTelepon!.isEmpty) return;

    final shouldSend = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.chat_rounded, color: Colors.green),
            SizedBox(width: 8),
            Expanded(child: Text('Kirim Notifikasi WA?')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ingin mengirim notifikasi WhatsApp ke pelanggan?',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade800),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.phone_android, size: 16, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      servis.noTelepon!,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Pesan: Barang dengan No. Servis *${servis.noServis ?? '-'}* telah diterima di toko kami.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Nanti Saja'),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Kirim WA'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
          ),
        ],
      ),
    );

    if (shouldSend == true) {
      _sendWaNotification(servis);
    }
  }

  /// Kirim notifikasi WA via API backend (menggunakan template dari server)
  Future<void> _sendWaNotification(TransaksiServis servis) async {
    try {
      final link = await _repository.getWaLink(
          servis.id ?? '', 'DITERIMA');
      if (link != null && link.isNotEmpty) {
        final uri = Uri.parse(link);
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        // Fallback: kirim langsung jika link tidak tersedia
        final phone = servis.noTelepon?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
        if (phone.isEmpty) return;
        final message = Uri.encodeComponent(
          'Halo *${servis.namaPelanggan ?? 'Pelanggan'}*, '
          'barang Anda dengan No. Servis *${servis.noServis ?? '-'}* telah *DITERIMA* di Anandam.ID.\n\n'
          'Barang: *${servis.namaBarang ?? servis.jenisBarang ?? '-'}*\n'
          'Kerusakan: ${servis.kerusakan ?? '-'}\n\n'
          'Silahkan simpan No. Servis ini untuk tracking status servis.\n'
          'Terima kasih 🙏',
        );
        final url = 'https://wa.me/$phone?text=$message';
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('Gagal kirim WA via API, fallback ke direct: $e');
      // Fallback jika API gagal
      final phone = servis.noTelepon?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
      if (phone.isEmpty) return;
      final message = Uri.encodeComponent(
        'Halo *${servis.namaPelanggan ?? 'Pelanggan'}*, '
        'barang Anda dengan No. Servis *${servis.noServis ?? '-'}* telah *DITERIMA* di Anandam.ID.\n\n'
        'Barang: *${servis.namaBarang ?? servis.jenisBarang ?? '-'}*\n'
        'Kerusakan: ${servis.kerusakan ?? '-'}\n\n'
        'Silahkan simpan No. Servis ini untuk tracking status servis.\n'
        'Terima kasih 🙏',
      );
      final url = 'https://wa.me/$phone?text=$message';
      try {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      } catch (e2) {
        debugPrint('Gagal buka WA: $e2');
      }
    }
  }

  /// Mengecek Serial Number di 3 endpoint: SN Masuk (BL), SN Keluar (JL), dan Old Data Item SN (BL).
  Future<void> _checkSn() async {
    final sn = _snCtrl.text.trim();
    if (sn.isEmpty) {
      AppFeedback.showError(context, 'Masukkan Serial Number terlebih dahulu!');
      return;
    }

    setState(() {
      _isCheckingSn = true;
      _snCheckResult = null;
      _snCheckDetail = null;
      _snBlItems = null;
      _snJlItems = null;
    });

    try {
      final blItems = <ItemSerialNumberResponse>[];
      final jlItems = <ItemSerialNumberResponse>[];

      // P1: satu request exact-match ke /api/sn/verify (BL + JL + old sekaligus).
      final verifyResponse = await _api.verifySn(sn: sn);
      if (verifyResponse['status'] == 200 && verifyResponse['data'] is Map) {
        final data = Map<String, dynamic>.from(verifyResponse['data'] as Map);

        List<ItemSerialNumberResponse> parseList(Object? raw) {
          if (raw is! List) return const [];
          return raw
              .map((e) => ItemSerialNumberResponse.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ))
              .toList();
        }

        blItems.addAll(parseList(data['masuk']));
        blItems.addAll(parseList(data['old'])); // BL lama
        jlItems.addAll(parseList(data['keluar']));
      }

      if (!mounted) return;

      final totalFound = blItems.length + jlItems.length;
      if (totalFound > 0) {
        setState(() {
          _snCheckResult = 'found';
          _snBlItems = blItems;
          _snJlItems = jlItems;
          _snCheckDetail =
              'Ditemukan $totalFound data: ${blItems.length} BL, ${jlItems.length} JL';
          _applySnData(blItems, jlItems, sn);
        });
      } else {
        setState(() {
          _snCheckResult = 'not_found';
          _snCheckDetail =
              'Serial Number "$sn" tidak ditemukan di data pembelian.';
          _isSnLocked = false;
          _isSupplierLocked = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _snCheckResult = 'error';
        _snCheckDetail = AppErrors.userMessageFromException(
          e,
          fallback: 'Gagal mengecek Serial Number. Periksa koneksi lalu coba lagi.',
        );
      });
    } finally {
      if (mounted) setState(() => _isCheckingSn = false);
    }
  }

  void _clearSnCheck() {
    setState(() {
      _snCtrl.clear();
      _snCheckResult = null;
      _snCheckDetail = null;
      _snBlItems = null;
      _snJlItems = null;
      _isSnLocked = false;
      _isSupplierLocked = false;
    });
  }

  void _applySnData(List<ItemSerialNumberResponse> blItems, List<ItemSerialNumberResponse> jlItems, String sn) {
    String foundItem = '';
    String foundSupplier = '';

    // Prioritas itemName: JL -> BL
    if (jlItems.isNotEmpty && jlItems.first.itemName != null && jlItems.first.itemName!.isNotEmpty) {
      foundItem = jlItems.first.itemName!;
    } else if (blItems.isNotEmpty && blItems.first.itemName != null && blItems.first.itemName!.isNotEmpty) {
      foundItem = blItems.first.itemName!;
    }

    // Supplier pembelian = par_name dari dokumen MASUK (BL), fallback JL.
    final blSupplier = blItems
        .map((e) => e.supplier?.trim() ?? '')
        .firstWhere((s) => s.isNotEmpty, orElse: () => '');
    final jlSupplier = jlItems
        .map((e) => e.supplier?.trim() ?? '')
        .firstWhere((s) => s.isNotEmpty, orElse: () => '');
    foundSupplier = blSupplier.isNotEmpty ? blSupplier : jlSupplier;

    if (foundItem.isNotEmpty) {
      _jenisBarangCtrl.text = foundItem;
      _isSnLocked = true;
    }
    if (foundSupplier.isNotEmpty) {
      _supplierPembelianCtrl.text = foundSupplier;
      _isSupplierLocked = true;
    } else {
      _isSupplierLocked = false;
      // SN ditemukan tetapi histori pembelian tidak punya par_name:
      // beri peringatan eksplisit agar teknisi mengisi supplier manual.
      if (foundItem.isNotEmpty) {
        final base = _snCheckDetail ?? '';
        _snCheckDetail = base.isEmpty
            ? 'Supplier pembelian tidak ditemukan; isi manual.'
            : '$base — Supplier pembelian tidak ditemukan; isi manual.';
      }
    }
    if (_modelSeriCtrl.text.trim().isEmpty) {
      _modelSeriCtrl.text = sn;
    }
  }

  bool get _canUnlock => getIt<CurrentUserStore>()
      .hasAnyPermission(['ADMIN', 'MANAGER']);

  /// Build card item for BL (kiri - biru) or JL (kanan - orange).
  Widget _buildSnItemCard(
    ItemSerialNumberResponse item,
    ThemeData theme, {
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accentColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Doc ID - value only, copyable
          _snValueRow(
            icon: Icons.copy_rounded,
            iconColor: accentColor,
            value: item.docId,
            theme: theme,
          ),
          const SizedBox(height: 4),
          // User - value only, bold, copyable
          _snValueRow(
            icon: Icons.copy_rounded,
            iconColor: accentColor,
            value: item.user,
            theme: theme,
            boldValue: true,
          ),
          // Tanggal
          if (item.tanggal != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.calendar_today_outlined,
                    size: 14, color: accentColor.withValues(alpha: 0.7)),
                const SizedBox(width: 6),
                Text(
                  _formatDate(item.tanggal!),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// A row with icon + value (copyable on tap).
  Widget _snValueRow({
    required IconData icon,
    required Color iconColor,
    required String? value,
    required ThemeData theme,
    bool boldValue = false,
  }) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () {
        Clipboard.setData(ClipboardData(text: value));
        AppFeedback.showSuccess(context, 'Disalin: $value');
      },
      child: Row(
        children: [
          Flexible(
            child: Text(
              value,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: boldValue ? FontWeight.bold : FontWeight.normal,
                color: theme.colorScheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          Icon(icon, size: 12, color: iconColor.withValues(alpha: 0.5)),
        ],
      ),
    );
  }

  String get _snFoundItemName {
    if (_snBlItems != null && _snBlItems!.isNotEmpty) {
      return _snBlItems!.first.itemName ?? '';
    }
    if (_snJlItems != null && _snJlItems!.isNotEmpty) {
      return _snJlItems!.first.itemName ?? '';
    }
    return '';
  }

  String get _snFoundSupplier {
    for (final list in [_snBlItems, _snJlItems]) {
      if (list == null) continue;
      for (final item in list) {
        final s = item.supplier?.trim() ?? '';
        if (s.isNotEmpty) return s;
      }
    }
    return '';
  }

  Widget _buildSnCheckResult(ThemeData theme) {
    final isFound = _snCheckResult == 'found';
    final isError = _snCheckResult == 'error';
    final color = isFound
        ? Colors.green
        : isError
            ? Colors.red
            : Colors.orange;
    final icon = isFound
        ? Icons.check_circle_outline
        : isError
            ? Icons.error_outline
            : Icons.warning_amber_rounded;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isFound
                          ? 'SN Ditemukan!'
                          : isError
                              ? 'Gagal Mengecek'
                              : 'SN Tidak Ditemukan',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: color,
                        fontSize: 14,
                      ),
                    ),
                    if (isFound) ...[
                      const SizedBox(height: 4),
                      Text(
                        _snFoundItemName,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (_snCheckDetail != null) ...[
            const SizedBox(height: 4),
            Text(
              _snCheckDetail!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
          if (isFound && _snFoundSupplier.isEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded,
                      size: 16, color: Colors.orange[800]),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Supplier pembelian tidak ditemukan pada histori SN. Isi manual atau biarkan kosong.',
                      style: TextStyle(fontSize: 11, color: Colors.orange[900]),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Layout kiri-kanan: BL | JL
          if (isFound) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Kolom BL (kiri) - biru
                Expanded(
                  child: _buildSnColumn(
                    title: 'BL (Masuk)',
                    icon: Icons.arrow_downward_rounded,
                    accentColor: Colors.blue.shade700,
                    bgAccentColor: Colors.blue,
                    items: _snBlItems,
                    theme: theme,
                  ),
                ),
                const SizedBox(width: 12),
                // Kolom JL (kanan) - merah orange
                Expanded(
                  child: _buildSnColumn(
                    title: 'JL (Keluar)',
                    icon: Icons.arrow_upward_rounded,
                    accentColor: Colors.deepOrange.shade700,
                    bgAccentColor: Colors.deepOrange,
                    items: _snJlItems,
                    theme: theme,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSnColumn({
    required String title,
    required IconData icon,
    required Color accentColor,
    required Color bgAccentColor,
    required List<ItemSerialNumberResponse>? items,
    required ThemeData theme,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header kolom
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: bgAccentColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: accentColor),
              const SizedBox(width: 4),
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: accentColor,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${items?.length ?? 0}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (items != null && items.isNotEmpty)
          ...items.take(3).map((item) =>
              _buildSnItemCard(item, theme, accentColor: bgAccentColor))
        else
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Tidak ada data',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
      ],
    );
  }

  // --- Helper untuk Input Decoration Modern ---
  InputDecoration _modernInputDecoration(
      ThemeData theme, String label, IconData icon,
      {String? hint, String? helper, Widget? suffixIcon}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      prefixIcon: Icon(icon, size: 20, color: theme.colorScheme.primary),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor:
          theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: TextStyle(color: theme.colorScheme.onSurfaceVariant),
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    _snDebounce?.cancel();
    _pelangganDebounce?.cancel();
    _jenisBarangCtrl.dispose();
    _merekCtrl.dispose();
    _supplierPembelianCtrl.dispose();
    _noNotaSupplierCtrl.dispose();
    _modelSeriCtrl.dispose();
    _kelengkapanCtrl.dispose();
    _kerusakanCtrl.dispose();
    _dpCtrl.dispose();
    _estimasiBiayaCtrl.dispose();
    _snCtrl.dispose();
    _namaDistributorCtrl.dispose();
    _alamatDistributorCtrl.dispose();
    _resiPengirimanCtrl.dispose();
    _biayaKlaimCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isKlaim = _tipeNota == 'KLAIM';
    // Dapatkan lebar layar untuk responsive
    final screenWidth = MediaQuery.of(context).size.width;

    // Tentukan maxWidth dialog berdasarkan lebar layar
    double dialogMaxWidth;
    if (screenWidth > 900) {
      dialogMaxWidth = 720; // Desktop lebar
    } else if (screenWidth > 600) {
      dialogMaxWidth = 640; // Setengah layar / tablet
    } else {
      dialogMaxWidth = screenWidth - 32; // Mobile, hampir full width
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _slideAnimation,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: dialogMaxWidth,
              maxHeight: screenWidth > 900 ? 900 : 800,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius:
                  BorderRadius.circular(16), // Dibuat lebih tegas (16 bukan 24)
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                )
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header (Dibuat lebih rapi dan clean)
                Container(
                  padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
                  decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(
                            color: theme.colorScheme.outlineVariant
                                .withValues(alpha: 0.4))),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isKlaim
                              ? Colors.orange.withValues(alpha: 0.15)
                              : theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          isKlaim
                              ? Icons.local_shipping_rounded
                              : Icons.receipt_long_rounded,
                          color: isKlaim
                              ? Colors.orange[800]
                              : theme.colorScheme.onPrimaryContainer,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                isKlaim
                                    ? 'Buat Nota Klaim Garansi'
                                    : 'Buat Nota Servis',
                                style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.2)),
                            const SizedBox(height: 2),
                            Text(
                                isKlaim
                                    ? 'Distribusi barang ke pihak prinsipal/pabrik'
                                    : 'Pencatatan barang masuk untuk reparasi teknisi',
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.pop(context),
                        splashRadius: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),

                // Body
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // --- PELANGGAN SECTION ---
                          Text('Data Pelanggan',
                              style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary)),
                          const SizedBox(height: 12),
                          if (_isLoadingPelanggan)
                            const Padding(
                              padding: EdgeInsets.all(8.0),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else
                            Autocomplete<PelangganServis>(
                              displayStringForOption: (PelangganServis
                                      option) =>
                                  '${option.namaPelanggan} (${maskPhoneNumber(option.noTelepon)})',
                              optionsBuilder:
                                  (TextEditingValue textEditingValue) {
                                if (textEditingValue.text.isEmpty) {
                                  return const Iterable<
                                      PelangganServis>.empty(); // Lebih baik return kosong jika belum ngetik
                                }
                                return _pelangganList
                                    .where((PelangganServis p) {
                                  final query =
                                      textEditingValue.text.toLowerCase();
                                  final nama =
                                      (p.namaPelanggan ?? "").toLowerCase();
                                  final telepon =
                                      (p.noTelepon ?? "").toLowerCase();
                                  return nama.contains(query) ||
                                      telepon.contains(query);
                                });
                              },
                              onSelected: (PelangganServis selection) {
                                // PERBAIKAN BUGS: Harus pakai setState agar info Kategori di bawahnya muncul
                                setState(() {
                                  _selectedPelanggan = selection;
                                });
                                FocusScope.of(context).unfocus();
                              },
                              fieldViewBuilder: (context, textEditingController,
                                  focusNode, onFieldSubmitted) {
                                return TextFormField(
                                  controller: textEditingController,
                                  focusNode: focusNode,
                                  decoration: _modernInputDecoration(
                                    theme,
                                    'Pencarian Pelanggan...',
                                    Icons.search_rounded,
                                    hint: 'Ketik Nama atau Nomor WA',
                                    suffixIcon: _selectedPelanggan != null ||
                                            textEditingController
                                                .text.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(
                                                Icons.clear_rounded,
                                                size: 20),
                                            onPressed: () {
                                              // PERBAIKAN BUGS: Hapus menggunakan setState
                                              setState(() {
                                                textEditingController.clear();
                                                _selectedPelanggan = null;
                                                _pelangganList
                                                    .clear(); // Bersihkan list jika perlu
                                              });
                                            },
                                          )
                                        : null,
                                  ),
                                  onChanged: (value) {
                                    _onPelangganSearchChanged(value);
                                  },
                                );
                              },
                              optionsViewBuilder:
                                  (context, onSelected, options) {
                                return Align(
                                  alignment: Alignment.topLeft,
                                  child: Material(
                                    elevation: 4.0, // Dibuat lebih flat
                                    borderRadius: BorderRadius.circular(8),
                                    clipBehavior: Clip.antiAlias,
                                    color: theme.colorScheme.surface,
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                          maxHeight: 250, maxWidth: 400),
                                      child: ListView.separated(
                                        padding: EdgeInsets.zero,
                                        shrinkWrap: true,
                                        itemCount: options.length,
                                        separatorBuilder: (context, index) =>
                                            Divider(
                                                height: 1,
                                                color: theme
                                                    .colorScheme.outlineVariant
                                                    .withValues(alpha: 0.2)),
                                        itemBuilder:
                                            (BuildContext context, int index) {
                                          final PelangganServis option =
                                              options.elementAt(index);
                                          return ListTile(
                                            dense:
                                                true, // Enterprise style lebih padat
                                            title: Text(
                                                option.namaPelanggan ??
                                                    "Tanpa Nama",
                                            style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            subtitle:
                                                Text(maskPhoneNumber(option.noTelepon)),
                                            onTap: () => onSelected(option),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          if (_selectedPelanggan != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8, left: 4),
                              child: Row(
                                children: [
                                  Icon(Icons.check_circle_rounded,
                                      size: 14,
                                      color: theme.colorScheme.primary),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Pelanggan terpilih: ${_selectedPelanggan!.kategori ?? "-"} | WA: ${maskPhoneNumber(_selectedPelanggan!.noTelepon)}',
                                    style: TextStyle(
                                        color: theme.colorScheme.primary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            ),

                          const SizedBox(height: 24),
                          Divider(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.3)),
                          const SizedBox(height: 16),

                          // --- DATA BARANG SECTION ---
                          Text('Detail Barang',
                              style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary)),
                          const SizedBox(height: 12),

                          // --- SERIAL NUMBER CHECK ---
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isWide = constraints.maxWidth > 500;
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: isWide ? 3 : 2,
                                    child: TextFormField(
                                      controller: _snCtrl,
                                      decoration: _modernInputDecoration(
                                        theme,
                                        'Cek Serial Number (S/N)',
                                        Icons.qr_code_scanner_rounded,
                                        hint:
                                            'Masukkan SN untuk verifikasi sistem...',
                                        suffixIcon: _snCtrl.text.isNotEmpty
                                            ? IconButton(
                                                icon: const Icon(
                                                    Icons.clear_rounded,
                                                    size: 18),
                                                onPressed: _clearSnCheck,
                                              )
                                            : null,
                                      ),
                                      onChanged: (_) {
                                        if (_snCheckResult != null) {
                                          setState(() {
                                            _snCheckResult = null;
                                            _snCheckDetail = null;
                                            _snBlItems = null;
                                            _snJlItems = null;
                                            _isSnLocked = false;
                                            _isSupplierLocked = false;
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    height:
                                        48, // Standar tinggi enterprise input
                                    child: FilledButton.tonal(
                                      onPressed:
                                          _isCheckingSn ? null : _checkSn,
                                      style: FilledButton.styleFrom(
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                              8), // Lebih kotak
                                        ),
                                      ),
                                      child: _isCheckingSn
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2))
                                          : const Text('Verifikasi'),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),

                          if (_snCheckResult != null) ...[
                            const SizedBox(height: 12),
                            _buildSnCheckResult(theme),
                          ],

                          const SizedBox(height: 16),

                          // --- FORM FIELDS DALAM GRID 2 KOLOM ---
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isWide = constraints.maxWidth > 500;
                              return Column(
                                children: [
                                  _buildJenisBarangField(theme),
                                  const SizedBox(height: 16),
                                  if (isWide)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                            child: _buildModelSeriField(theme)),
                                        const SizedBox(width: 16),
                                        Expanded(
                                            child:
                                                _buildKelengkapanField(theme)),
                                      ],
                                    )
                                  else ...[
                                    _buildModelSeriField(theme),
                                    const SizedBox(height: 16),
                                    _buildKelengkapanField(theme),
                                  ],
                                  const SizedBox(height: 16),
                                  _buildKerusakanField(theme),

                                  const SizedBox(height: 24),
                                  Divider(
                                      color: theme.colorScheme.outlineVariant
                                          .withValues(alpha: 0.3)),
                                  const SizedBox(height: 16),

                                  // --- BIAYA SECTION ---
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text('Administrasi Biaya',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color:
                                                    theme.colorScheme.primary)),
                                  ),
                                  const SizedBox(height: 12),
                                  if (isWide)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(child: _buildDpField(theme)),
                                        const SizedBox(width: 16),
                                        Expanded(
                                            child: _buildEstimasiBiayaField(
                                                theme)),
                                      ],
                                    )
                                  else ...[
                                    _buildDpField(theme),
                                    const SizedBox(height: 16),
                                    _buildEstimasiBiayaField(theme),
                                  ],
                                ],
                              );
                            },
                          ),

                          const SizedBox(height: 24),
                          Divider(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.3)),
                          const SizedBox(height: 16),

                          // --- INFORMASI INTERNAL (SUPPLIER & NO NOTA) ---
                          Text('Informasi Internal',
                              style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary)),
                          const SizedBox(height: 4),
                          Text(
                            'Tidak dicetak pada nota pelanggan. Hanya dipakai untuk Surat Jalan Servis.',
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final isWide = constraints.maxWidth > 500;
                              return Column(
                                children: [
                                  if (isWide)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                            child: _buildSupplierPembelianField(
                                                theme)),
                                        const SizedBox(width: 16),
                                        Expanded(
                                            child:
                                                _buildNoNotaSupplierField(theme)),
                                      ],
                                    )
                                  else ...[
                                    _buildSupplierPembelianField(theme),
                                    const SizedBox(height: 16),
                                    _buildNoNotaSupplierField(theme),
                                  ],
                                ],
                              );
                            },
                          ),

                          const SizedBox(height: 32),

                          // ==========================================
                          // --- PERUBAHAN UI: PILIH TIPE NOTA (ENTERPRISE) ---
                          // ==========================================
                          Text('Klasifikasi Nota',
                              style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.primary)),
                          const SizedBox(height: 8),

                          // Segmented Control Style
                          Container(
                            height: 48,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () =>
                                        setState(() => _tipeNota = 'SERVIS'),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: !isKlaim
                                            ? theme.colorScheme.primary
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(6),
                                        boxShadow: !isKlaim
                                            ? [
                                                BoxShadow(
                                                    color: theme
                                                        .colorScheme.primary
                                                        .withValues(alpha: 0.3),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 1))
                                              ]
                                            : null,
                                      ),
                                      alignment: Alignment.center,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.build_rounded,
                                              size: 18,
                                              color: !isKlaim
                                                  ? theme.colorScheme.onPrimary
                                                  : theme.colorScheme
                                                      .onSurfaceVariant),
                                          const SizedBox(width: 8),
                                          Text('Servis Reguler',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                  color: !isKlaim
                                                      ? theme
                                                          .colorScheme.onPrimary
                                                      : theme.colorScheme
                                                          .onSurfaceVariant)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () =>
                                        setState(() => _tipeNota = 'KLAIM'),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: isKlaim
                                            ? Colors.orange[800]
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(6),
                                        boxShadow: isKlaim
                                            ? [
                                                BoxShadow(
                                                    color: Colors.orange
                                                        .withValues(alpha: 0.3),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 1))
                                              ]
                                            : null,
                                      ),
                                      alignment: Alignment.center,
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.local_shipping_rounded,
                                              size: 18,
                                              color: isKlaim
                                                  ? Colors.white
                                                  : theme.colorScheme
                                                      .onSurfaceVariant),
                                          const SizedBox(width: 8),
                                          Text('Klaim Garansi',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13,
                                                  color: isKlaim
                                                      ? Colors.white
                                                      : theme.colorScheme
                                                          .onSurfaceVariant)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Banner Notice untuk Admin (Hanya muncul jika Klaim Garansi dipilih)
                          AnimatedSize(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeInOut,
                            child: isKlaim
                                ? Container(
                                    margin: const EdgeInsets.only(top: 12),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.orange.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                          color: Colors.orange
                                              .withValues(alpha: 0.5)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(Icons.info_outline_rounded,
                                            size: 20,
                                            color: Colors.orange[800]),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text('Mode Klaim Garansi Aktif',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 12,
                                                      color:
                                                          Colors.orange[900])),
                                              const SizedBox(height: 2),
                                              Text(
                                                  'Pastikan detail data distributor (nama, alamat, dan resi pengiriman) diisi dengan lengkap untuk keperluan pelacakan.',
                                                  style: TextStyle(
                                                      fontSize: 11,
                                                      color:
                                                          Colors.orange[900])),
                                            ],
                                          ),
                                        )
                                      ],
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                          // ==========================================

                          if (isKlaim) ...[
                            const SizedBox(height: 24),
                            // --- DATA DISTRIBUTOR SECTION (untuk KLAIM) ---
                            Text('Detail Distributor',
                                style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary)),
                            const SizedBox(height: 12),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final isWide = constraints.maxWidth > 500;
                                return Column(
                                  children: [
                                    if (isWide)
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                              child: _buildNamaDistributorField(
                                                  theme)),
                                          const SizedBox(width: 16),
                                          Expanded(
                                              child:
                                                  _buildAlamatDistributorField(
                                                      theme)),
                                        ],
                                      )
                                    else ...[
                                      _buildNamaDistributorField(theme),
                                      const SizedBox(height: 16),
                                      _buildAlamatDistributorField(theme),
                                    ],
                                    const SizedBox(height: 16),
                                    if (isWide)
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                              child: _buildResiPengirimanField(
                                                  theme)),
                                          const SizedBox(width: 16),
                                          Expanded(
                                              child:
                                                  _buildBiayaKlaimField(theme)),
                                        ],
                                      )
                                    else ...[
                                      _buildResiPengirimanField(theme),
                                      const SizedBox(height: 16),
                                      _buildBiayaKlaimField(theme),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ],

                          const SizedBox(height: 32),

                          // Submit Button (Flat, Enterprise Style)
                          SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              onPressed: _isLoading ? null : _submit,
                              icon: _isLoading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.save_rounded, size: 20),
                              label: Text(
                                _isLoading
                                    ? 'Memproses Data...'
                                    : isKlaim
                                        ? 'Simpan Nota Klaim Garansi'
                                        : 'Simpan Nota Servis',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: isKlaim
                                    ? Colors.orange[800]
                                    : theme.colorScheme.primary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        ],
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

  // --- FIELD BUILDERS ---
  Widget _buildJenisBarangField(ThemeData theme) {
    if (_isSnLocked) {
      return TextFormField(
        controller: _jenisBarangCtrl,
        readOnly: true,
        decoration: _modernInputDecoration(
          theme,
          'Nama Barang (Terkunci dari SN)',
          Icons.lock_outline_rounded,
          hint: 'Contoh: EPSON L3210',
          suffixIcon: _canUnlock
              ? IconButton(
                  icon: const Icon(Icons.lock_open_rounded, size: 18),
                  tooltip: 'Buka Kunci Nama Barang',
                  onPressed: () => setState(() => _isSnLocked = false),
                )
              : const Icon(Icons.lock_outline_rounded, size: 18),
        ),
        validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Autocomplete<String>(
          optionsBuilder: (TextEditingValue textEditingValue) async {
            final query = textEditingValue.text.trim();
            if (query.length < 2) return const Iterable<String>.empty();
            try {
              final res = await _servisApi.suggestServisBarang(query);
              return res.map((e) => (e['nama'] ?? '').toString()).where((s) => s.isNotEmpty);
            } catch (_) {
              return const Iterable<String>.empty();
            }
          },
          initialValue: TextEditingValue(text: _jenisBarangCtrl.text),
          onSelected: (String selection) {
            _jenisBarangCtrl.text = selection;
          },
          fieldViewBuilder: (context, textEditingController, focusNode, onFieldSubmitted) {
            // Sinkronkan text controller jika ada perubahan manual dari SN
            if (_jenisBarangCtrl.text.isNotEmpty && textEditingController.text != _jenisBarangCtrl.text) {
              textEditingController.text = _jenisBarangCtrl.text;
            }
            return TextFormField(
              controller: textEditingController,
              focusNode: focusNode,
              decoration: _modernInputDecoration(
                theme,
                'Nama Barang',
                Icons.devices,
                hint: 'Ketik untuk saran master (cth: EPSON L3210)',
              ),
              onChanged: (v) => _jenisBarangCtrl.text = v,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4.0,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: 220, maxWidth: constraints.maxWidth),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final opt = options.elementAt(index);
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.inventory_2_outlined, size: 18),
                        title: Text(opt, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        onTap: () => onSelected(opt),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSupplierPembelianField(ThemeData theme) {
    if (_isSupplierLocked) {
      return TextFormField(
        controller: _supplierPembelianCtrl,
        readOnly: true,
        decoration: _modernInputDecoration(
          theme,
          'Supplier Pembelian (Terkunci dari SN)',
          Icons.lock_outline_rounded,
          hint: 'Dari dokumen pembelian SN',
          suffixIcon: _canUnlock
              ? IconButton(
                  icon: const Icon(Icons.lock_open_rounded, size: 18),
                  tooltip: 'Buka Kunci Supplier',
                  onPressed: () => setState(() => _isSupplierLocked = false),
                )
              : const Icon(Icons.lock_outline_rounded, size: 18),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Autocomplete<String>(
          optionsBuilder: (TextEditingValue textEditingValue) async {
            final query = textEditingValue.text.trim();
            final namaBarang = _jenisBarangCtrl.text.trim();
            if (query.isEmpty && namaBarang.isEmpty) return const Iterable<String>.empty();
            try {
              final res = await _servisApi.suggestSupplier(query, namaBarang);
              return res.map((e) => (e['nama'] ?? '').toString()).where((s) => s.isNotEmpty);
            } catch (_) {
              return const Iterable<String>.empty();
            }
          },
          initialValue: TextEditingValue(text: _supplierPembelianCtrl.text),
          onSelected: (String selection) {
            _supplierPembelianCtrl.text = selection;
          },
          fieldViewBuilder: (context, textEditingController, focusNode, onFieldSubmitted) {
            if (_supplierPembelianCtrl.text.isNotEmpty && textEditingController.text != _supplierPembelianCtrl.text) {
              textEditingController.text = _supplierPembelianCtrl.text;
            }
            return TextFormField(
              controller: textEditingController,
              focusNode: focusNode,
              decoration: _modernInputDecoration(
                theme,
                'Supplier Pembelian',
                Icons.local_shipping_outlined,
                hint: 'Internal (opsional, ketik saran)',
              ),
              onChanged: (v) => _supplierPembelianCtrl.text = v,
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4.0,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: 200, maxWidth: constraints.maxWidth),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final opt = options.elementAt(index);
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.store_outlined, size: 18),
                        title: Text(opt, style: const TextStyle(fontSize: 13)),
                        onTap: () => onSelected(opt),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildNoNotaSupplierField(ThemeData theme) => TextFormField(
    controller: _noNotaSupplierCtrl,
    decoration: _modernInputDecoration(theme, 'No. Nota Supplier', Icons.receipt_outlined,
        hint: 'Internal (opsional)'),
  );

  Widget _buildMerekField(ThemeData theme) {
    return TextFormField(
      controller: _merekCtrl,
      decoration: _modernInputDecoration(
          theme, 'Merek', Icons.branding_watermark,
          hint: 'Asus, Apple, Canon, dll.'),
      validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
    );
  }

  Widget _buildModelSeriField(ThemeData theme) {
    return TextFormField(
      controller: _modelSeriCtrl,
      decoration: _modernInputDecoration(
          theme, 'Item SN', Icons.qr_code_rounded,
          hint: 'OEV41111365836198'),
      validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
    );
  }

  Widget _buildKelengkapanField(ThemeData theme) {
    return TextFormField(
      controller: _kelengkapanCtrl,
      decoration: _modernInputDecoration(
          theme, 'Kelengkapan', Icons.inventory_2_rounded,
          hint: 'Charger, Box, Tas, dll.'),
    );
  }

  Widget _buildKerusakanField(ThemeData theme) {
    return TextFormField(
      controller: _kerusakanCtrl,
      decoration: _modernInputDecoration(
          theme, 'Kerusakan', Icons.bug_report_rounded,
          hint: 'Jelaskan kerusakan...'),
      maxLines: 3,
      validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
    );
  }

  Widget _buildDpField(ThemeData theme) {
    return TextFormField(
      controller: _dpCtrl,
      decoration: _modernInputDecoration(
          theme, 'DP (Down Payment)', Icons.monetization_on_outlined,
          hint: '0'),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
  }

  Widget _buildEstimasiBiayaField(ThemeData theme) {
    return TextFormField(
      controller: _estimasiBiayaCtrl,
      decoration: _modernInputDecoration(
          theme, 'Estimasi Biaya', Icons.receipt_long_rounded,
          hint: '0'),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
  }

  // --- KLAIM FIELDS ---
  Widget _buildNamaDistributorField(ThemeData theme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Autocomplete<String>(
          optionsBuilder: (TextEditingValue textEditingValue) async {
            final query = textEditingValue.text.trim();
            try {
              final res = await _servisApi.suggestDistributor(query);
              return res.map((e) => (e['nama'] ?? '').toString()).where((s) => s.isNotEmpty);
            } catch (_) {
              return const Iterable<String>.empty();
            }
          },
          initialValue: TextEditingValue(text: _namaDistributorCtrl.text),
          onSelected: (String selection) {
            _namaDistributorCtrl.text = selection;
          },
          fieldViewBuilder: (context, textEditingController, focusNode, onFieldSubmitted) {
            if (_namaDistributorCtrl.text.isNotEmpty && textEditingController.text != _namaDistributorCtrl.text) {
              textEditingController.text = _namaDistributorCtrl.text;
            }
            return TextFormField(
              controller: textEditingController,
              focusNode: focusNode,
              decoration: _modernInputDecoration(
                theme,
                'Nama Distributor (Tujuan Klaim) *',
                Icons.business_rounded,
                hint: 'Ketik untuk saran riwayat klaim (misal: AGS)',
              ),
              onChanged: (v) => _namaDistributorCtrl.text = v,
              validator: (v) {
                if (_tipeNota == 'KLAIM' && (v == null || v.trim().isEmpty)) {
                  return 'Wajib diisi';
                }
                return null;
              },
            );
          },
          optionsViewBuilder: (context, onSelected, options) {
            return Align(
              alignment: Alignment.topLeft,
              child: Material(
                elevation: 4.0,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: 200, maxWidth: constraints.maxWidth),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    itemCount: options.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final opt = options.elementAt(index);
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.apartment_outlined, size: 18),
                        title: Text(opt, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                        onTap: () => onSelected(opt),
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAlamatDistributorField(ThemeData theme) {
    return TextFormField(
      controller: _alamatDistributorCtrl,
      decoration: _modernInputDecoration(
          theme, 'Alamat Distributor', Icons.location_on_rounded,
          hint: 'Alamat distributor...'),
    );
  }

  Widget _buildResiPengirimanField(ThemeData theme) {
    return TextFormField(
      controller: _resiPengirimanCtrl,
      decoration: _modernInputDecoration(
          theme, 'Resi Pengiriman', Icons.receipt_long_rounded,
          hint: 'Nomor resi pengiriman...'),
    );
  }

  Widget _buildBiayaKlaimField(ThemeData theme) {
    return TextFormField(
      controller: _biayaKlaimCtrl,
      decoration: _modernInputDecoration(
          theme, 'Biaya Klaim', Icons.monetization_on_outlined,
          hint: 'Biaya klaim ke distributor...'),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
  }
}

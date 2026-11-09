/// Baris rekap klaim per distributor.
///
/// Sumber: `GET /api/v1/transaksi-servis/klaim/rekap?mode=AKTIF|SEMUA`.
/// `diDistributor` = jumlah barang yang saat ini masih di distributor
/// (`posisi_barang = SUPPLIER`), `totalKlaim` = seluruh klaim historis
/// distributor tersebut.
class KlaimRekap {
  final String namaDistributor;
  final String namaDistributorNorm;
  final int diDistributor;
  final int totalKlaim;

  const KlaimRekap({
    required this.namaDistributor,
    required this.namaDistributorNorm,
    required this.diDistributor,
    required this.totalKlaim,
  });

  factory KlaimRekap.fromJson(Map<String, dynamic> json) {
    int asInt(dynamic value) {
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    final nama = (json['namaDistributor'] ?? '').toString().trim();
    return KlaimRekap(
      namaDistributor: nama.isEmpty ? '—' : nama,
      namaDistributorNorm: (json['namaDistributorNorm'] ?? '').toString(),
      diDistributor: asInt(json['diDistributor']),
      totalKlaim: asInt(json['totalKlaim']),
    );
  }
}

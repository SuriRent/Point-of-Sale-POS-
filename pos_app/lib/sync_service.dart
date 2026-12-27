import 'dart:convert';
import 'package:http/http.dart' as http;
import 'db.dart';
import 'license_service.dart';

/// Stuurt openstaande verkopen naar de cloud. Veilig om vaak aan te roepen:
/// de server negeert verkoop-ID's die hij al kent.
class SyncService {
  final LicenseService lic;
  SyncService(this.lic);

  /// Geeft het aantal gesynchroniseerde verkopen terug, of gooit een fout bij geen verbinding.
  Future<int> sync() async {
    final token = lic.savedAccessToken;
    if (token == null) throw Exception('Niet ingelogd');
    var total = 0;
    while (true) {
      final rows = await Db.instance.unsyncedSales(limit: 200);
      if (rows.isEmpty) return total;
      final body = jsonEncode({
        'deviceId': lic.deviceId,
        'sales': rows
            .map((r) => {
                  'id': r['id'],
                  'total': r['total'],
                  'currency': r['currency'],
                  'soldAt': r['sold_at'],
                  'payload': jsonDecode(r['payload'] as String),
                })
            .toList(),
      });
      final res = await http
          .post(Uri.parse('$apiBase/sync/sales'),
              headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
              body: body)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 401) throw Exception('Sessie verlopen: log opnieuw in');
      if (res.statusCode >= 300) throw Exception('Sync mislukt (${res.statusCode})');
      final accepted = (jsonDecode(res.body)['accepted'] as List).cast<String>();
      await Db.instance.markSynced(accepted);
      total += accepted.length;
      if (accepted.isEmpty) return total;
    }
  }
}

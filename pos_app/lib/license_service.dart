import 'dart:convert';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

const apiBase = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:3000');

class LicenseState {
  final bool valid;
  final String message;
  const LicenseState(this.valid, this.message);
}

/// Verifieert het licentietoken offline met de publieke sleutel (RS256).
class LicenseService {
  late SharedPreferences _p;
  String? accessToken;

  Future<void> init() async => _p = await SharedPreferences.getInstance();

  String get deviceId {
    var id = _p.getString('deviceId');
    if (id == null) {
      id = const Uuid().v4();
      _p.setString('deviceId', id);
    }
    return id;
  }

  Future<void> login(String email, String password) async {
    final r = await http.post(Uri.parse('$apiBase/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password, 'device': true}));
    if (r.statusCode >= 300) throw Exception('Inloggen mislukt');
    accessToken = jsonDecode(r.body)['accessToken'];
    await _p.setString('accessToken', accessToken!);
  }

  String? get savedAccessToken => _p.getString('accessToken');

  /// Stil verversen van het licentietoken zodra er internet is; fouten (offline) worden genegeerd.
  Future<void> refresh() async {
    if (savedAccessToken == null) return;
    try {
      await activate();
    } catch (_) {}
  }

  /// Online: haal nieuw licentietoken + publieke sleutel op en bewaar ze.
  Future<LicenseState> activate({String name = 'Kassa'}) async {
    final auth = {'Authorization': 'Bearer ${accessToken ?? savedAccessToken}'};
    final key = await http.get(Uri.parse('$apiBase/license/public-key'));
    final r = await http.post(Uri.parse('$apiBase/license/activate'),
        headers: {...auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'deviceId': deviceId, 'name': name}));
    if (r.statusCode >= 300) {
      return LicenseState(false, jsonDecode(r.body)['message'].toString());
    }
    await _p.setString('licenseToken', jsonDecode(r.body)['token']);
    await _p.setString('publicKey', jsonDecode(key.body)['publicKey']);
    return check();
  }

  /// Offline controle bij elke start / voor elke verkoop.
  LicenseState check() {
    final token = _p.getString('licenseToken');
    final pub = _p.getString('publicKey');
    if (token == null || pub == null) {
      return const LicenseState(false, 'Niet geactiveerd');
    }
    try {
      final jwt = JWT.verify(token, RSAPublicKey(pub));
      if ((jwt.payload as Map)['did'] != deviceId) {
        return const LicenseState(false, 'Licentie hoort bij ander apparaat');
      }
      return const LicenseState(true, 'OK');
    } on JWTExpiredException {
      return const LicenseState(false, 'Licentie verlopen: verbind met internet');
    } catch (_) {
      return const LicenseState(false, 'Ongeldige licentie');
    }
  }
}

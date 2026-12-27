import 'package:flutter/material.dart';
import 'db.dart';
import 'kassa_screen.dart';
import 'license_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Db.instance.init();
  runApp(const PosApp());
}

class PosApp extends StatelessWidget {
  const PosApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'POS',
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.green),
        home: const Gate(),
      );
}

class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  final lic = LicenseService();
  final email = TextEditingController();
  final pass = TextEditingController();
  bool ready = false;
  LicenseState? state;

  @override
  void initState() {
    super.initState();
    lic.init().then((_) => setState(() {
          ready = true;
          state = lic.check();
        }));
  }

  Future<void> _activate() async {
    try {
      await lic.login(email.text.trim(), pass.text);
      final s = await lic.activate();
      setState(() => state = s);
    } catch (e) {
      setState(() => state = LicenseState(false, e.toString()));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (state?.valid == true) {
      return KassaScreen(lic: lic, onLicenseLost: () => setState(() => state = lic.check()));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Activeren')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          TextField(controller: email, decoration: const InputDecoration(labelText: 'E-mail')),
          TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Wachtwoord')),
          const SizedBox(height: 16),
          FilledButton(onPressed: _activate, child: const Text('Activeren')),
          if (state != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(state!.message)),
        ]),
      ),
    );
  }
}

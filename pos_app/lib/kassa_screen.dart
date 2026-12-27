import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'db.dart';
import 'license_service.dart';
import 'printer_service.dart';
import 'sync_service.dart';

String money(double v) => 'SRD ${v.toStringAsFixed(2)}';

class KassaScreen extends StatefulWidget {
  final LicenseService lic;
  final VoidCallback onLicenseLost;
  const KassaScreen({super.key, required this.lic, required this.onLicenseLost});
  @override
  State<KassaScreen> createState() => _KassaScreenState();
}

class _KassaScreenState extends State<KassaScreen> {
  late final SyncService syncSvc = SyncService(widget.lic);
  final printer = PrinterService();
  PrinterConfig? cfg;
  final scanCtl = TextEditingController();
  final scanFocus = FocusNode();
  List<Product> products = [];
  final Map<String, CartLine> cart = {};
  int pending = 0;
  double today = 0;
  String syncMsg = '';
  Timer? timer;

  @override
  void initState() {
    super.initState();
    printer.init().then((_) => cfg = printer.load());
    _reload();
    _sync();
    timer = Timer.periodic(const Duration(minutes: 2), (_) => _sync());
  }

  @override
  void dispose() {
    timer?.cancel();
    scanCtl.dispose();
    scanFocus.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // Een barcodescanner typt de code en sluit af met Enter.
  void _scan(String code) {
    final c = code.trim();
    scanCtl.clear();
    scanFocus.requestFocus();
    if (c.isEmpty) return;
    final hit = products.where((p) => p.barcode == c);
    if (hit.isEmpty) {
      _snack('Onbekende barcode: $c');
    } else {
      _add(hit.first);
    }
  }

  Future<void> _reload() async {
    final p = await Db.instance.products();
    final n = await Db.instance.unsyncedCount();
    final t = await Db.instance.todayTotal();
    if (mounted) setState(() { products = p; pending = n; today = t; });
  }

  Future<void> _sync() async {
    try {
      final n = await syncSvc.sync();
      // Vernieuw ook de licentie zodra we online zijn.
      await widget.lic.refresh();
      syncMsg = n > 0 ? '$n verkopen gesynchroniseerd' : 'Gesynchroniseerd';
    } catch (e) {
      syncMsg = 'Offline: ${e.toString().replaceFirst('Exception: ', '')}';
    }
    await _reload();
  }

  double get total => cart.values.fold(0, (s, l) => s + l.total);

  void _add(Product p) => setState(() {
        final l = cart[p.id];
        l == null ? cart[p.id] = CartLine(p, 1) : l.qty++;
      });

  void _dec(CartLine l) => setState(() {
        l.qty--;
        if (l.qty <= 0) cart.remove(l.product.id);
      });

  Future<void> _checkout() async {
    // Licentie opnieuw controleren vóór elke verkoop (werkt offline).
    if (!widget.lic.check().valid) {
      widget.onLicenseLost();
      return;
    }
    final lines = cart.values.toList();
    final paid = total;
    final when = DateTime.now();
    await Db.instance.saveSale(lines);
    setState(() => cart.clear());
    await _reload();
    _snack('Verkoop opgeslagen: ${money(paid)}');
    final c = cfg;
    if (c != null && c.type != PrinterType.none) {
      try {
        await printer.printBytes(c, printer.buildReceipt(c, lines, paid, when));
      } catch (e) {
        _snack('Bon printen mislukt: ${e.toString().replaceFirst('Exception: ', '')}');
      }
    }
    scanFocus.requestFocus();
    _sync();
  }

  Future<void> _printerDialog() async {
    final c = cfg ?? printer.load();
    var type = c.type;
    final address = TextEditingController(text: c.address);
    final shop = TextEditingController(text: c.shopName);
    var drawer = c.openDrawer;
    var width = c.width;
    List<dynamic> paired = [];
    if (Platform.isAndroid) {
      try { paired = await printer.pairedBluetooth(); } catch (_) {}
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Printer & winkel'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: shop, decoration: const InputDecoration(labelText: 'Winkelnaam op bon')),
              DropdownButtonFormField<PrinterType>(
                value: type,
                decoration: const InputDecoration(labelText: 'Printer'),
                items: const [
                  DropdownMenuItem(value: PrinterType.none, child: Text('Geen')),
                  DropdownMenuItem(value: PrinterType.network, child: Text('Netwerk (IP)')),
                  DropdownMenuItem(value: PrinterType.windows, child: Text('Windows (gedeelde printer)')),
                  DropdownMenuItem(value: PrinterType.bluetooth, child: Text('Bluetooth (Android)')),
                ],
                onChanged: (v) => setD(() => type = v ?? PrinterType.none),
              ),
              if (type == PrinterType.bluetooth && paired.isNotEmpty)
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'Gekoppelde printer'),
                  value: paired.any((b) => b.macAdress == address.text) ? address.text : null,
                  items: paired
                      .map<DropdownMenuItem<String>>((b) => DropdownMenuItem(value: b.macAdress as String, child: Text(b.name as String)))
                      .toList(),
                  onChanged: (v) => setD(() => address.text = v ?? ''),
                )
              else if (type != PrinterType.none)
                TextField(
                  controller: address,
                  decoration: InputDecoration(
                    labelText: switch (type) {
                      PrinterType.network => 'IP-adres (bv. 192.168.1.50 of 192.168.1.50:9100)',
                      PrinterType.windows => 'Gedeelde printernaam',
                      _ => 'Bluetooth MAC-adres',
                    },
                  ),
                ),
              DropdownButtonFormField<int>(
                value: width,
                decoration: const InputDecoration(labelText: 'Papierbreedte'),
                items: const [
                  DropdownMenuItem(value: 32, child: Text('58 mm')),
                  DropdownMenuItem(value: 42, child: Text('80 mm')),
                  DropdownMenuItem(value: 48, child: Text('80 mm (klein lettertype)')),
                ],
                onChanged: (v) => setD(() => width = v ?? 42),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kassalade openen'),
                value: drawer,
                onChanged: (v) => setD(() => drawer = v),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuleren')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Opslaan')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final next = PrinterConfig(type, address.text.trim(), shop.text.trim().isEmpty ? 'Mijn Winkel' : shop.text.trim(), drawer, width);
    await printer.save(next);
    cfg = next;
    if (type != PrinterType.none) {
      try {
        final t = [
          ...printer.buildReceipt(next, [CartLine(Product('t', 'Testbon', 1.0), 1)], 1.0, DateTime.now())
        ];
        await printer.printBytes(next, t);
        _snack('Testbon verzonden');
      } catch (e) {
        _snack('Printen mislukt: ${e.toString().replaceFirst('Exception: ', '')}');
      }
    }
  }

  Future<void> _addProductDialog() async {
    final name = TextEditingController();
    final price = TextEditingController();
    final barcode = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nieuw product'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Naam'), autofocus: true),
          TextField(
              controller: price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Prijs (SRD)')),
          TextField(controller: barcode, decoration: const InputDecoration(labelText: 'Barcode (optioneel, scan hier)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Opslaan')),
        ],
      ),
    );
    final v = double.tryParse(price.text.replaceAll(',', '.'));
    final code = barcode.text.trim();
    if (ok == true && name.text.trim().isNotEmpty && v != null && v >= 0) {
      await Db.instance.addProduct(name.text.trim(), v, code.isEmpty ? null : code);
      await _reload();
    }
    scanFocus.requestFocus();
  }

  Future<void> _deleteProduct(Product p) async {
    await Db.instance.deleteProduct(p.id);
    cart.remove(p.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: SizedBox(
          width: 260,
          child: TextField(
            controller: scanCtl,
            focusNode: scanFocus,
            autofocus: true,
            onSubmitted: _scan,
            decoration: const InputDecoration(
              hintText: 'Scan barcode…',
              prefixIcon: Icon(Icons.qr_code_scanner),
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('Vandaag: ${money(today)}'))),
          IconButton(tooltip: 'Printer & winkel', onPressed: _printerDialog, icon: const Icon(Icons.print)),
          IconButton(tooltip: 'Synchroniseren', onPressed: _sync, icon: Badge(isLabelVisible: pending > 0, label: Text('$pending'), child: const Icon(Icons.sync))),
          IconButton(tooltip: 'Product toevoegen', onPressed: _addProductDialog, icon: const Icon(Icons.add)),
        ],
      ),
      body: Row(children: [
        Expanded(
          flex: 3,
          child: products.isEmpty
              ? const Center(child: Text('Nog geen producten. Voeg er een toe met +'))
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180, childAspectRatio: 1.3, crossAxisSpacing: 8, mainAxisSpacing: 8),
                  itemCount: products.length,
                  itemBuilder: (_, i) {
                    final p = products[i];
                    return Card(
                      child: InkWell(
                        onTap: () => _add(p),
                        onLongPress: () => _deleteProduct(p),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Text(p.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text(money(p.price)),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Container(
          width: 320,
          decoration: BoxDecoration(border: Border(left: BorderSide(color: Theme.of(context).dividerColor))),
          child: Column(children: [
            Expanded(
              child: cart.isEmpty
                  ? const Center(child: Text('Winkelmand is leeg'))
                  : ListView(
                      children: cart.values
                          .map((l) => ListTile(
                                title: Text(l.product.name),
                                subtitle: Text('${l.qty} × ${money(l.product.price)}'),
                                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(money(l.total)),
                                  IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => _dec(l)),
                                ]),
                              ))
                          .toList(),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Totaal: ${money(total)}', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                FilledButton(onPressed: cart.isEmpty ? null : _checkout, child: const Padding(padding: EdgeInsets.all(12), child: Text('Afrekenen (contant)'))),
                TextButton(onPressed: cart.isEmpty ? null : () => setState(cart.clear), child: const Text('Leegmaken')),
                if (syncMsg.isNotEmpty) Text(syncMsg, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

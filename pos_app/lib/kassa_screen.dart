import 'dart:async';
import 'package:flutter/material.dart';
import 'db.dart';
import 'license_service.dart';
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
  List<Product> products = [];
  final Map<String, CartLine> cart = {};
  int pending = 0;
  double today = 0;
  String syncMsg = '';
  Timer? timer;

  @override
  void initState() {
    super.initState();
    _reload();
    _sync();
    timer = Timer.periodic(const Duration(minutes: 2), (_) => _sync());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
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
    await Db.instance.saveSale(lines);
    final paid = total;
    setState(() => cart.clear());
    await _reload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Verkoop opgeslagen: ${money(paid)}')));
    }
    _sync();
  }

  Future<void> _addProductDialog() async {
    final name = TextEditingController();
    final price = TextEditingController();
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
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Opslaan')),
        ],
      ),
    );
    final v = double.tryParse(price.text.replaceAll(',', '.'));
    if (ok == true && name.text.trim().isNotEmpty && v != null && v >= 0) {
      await Db.instance.addProduct(name.text.trim(), v);
      await _reload();
    }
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
        title: const Text('Kassa'),
        actions: [
          Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('Vandaag: ${money(today)}'))),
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

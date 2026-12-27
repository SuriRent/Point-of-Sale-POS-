import 'dart:io';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'db.dart';
import 'escpos.dart';

enum PrinterType { none, network, windows, bluetooth }

class PrinterConfig {
  PrinterType type;
  String address; // network: ip[:poort] | windows: gedeelde printernaam | bluetooth: MAC
  String shopName;
  bool openDrawer;
  int width;
  PrinterConfig(this.type, this.address, this.shopName, this.openDrawer, this.width);
}

class PrinterService {
  late SharedPreferences _p;
  Future<void> init() async => _p = await SharedPreferences.getInstance();

  PrinterConfig load() => PrinterConfig(
        PrinterType.values[_p.getInt('printerType') ?? 0],
        _p.getString('printerAddress') ?? '',
        _p.getString('shopName') ?? 'Mijn Winkel',
        _p.getBool('openDrawer') ?? false,
        _p.getInt('printerWidth') ?? 42,
      );

  Future<void> save(PrinterConfig c) async {
    await _p.setInt('printerType', c.type.index);
    await _p.setString('printerAddress', c.address);
    await _p.setString('shopName', c.shopName);
    await _p.setBool('openDrawer', c.openDrawer);
    await _p.setInt('printerWidth', c.width);
  }

  List<int> buildReceipt(PrinterConfig c, List<CartLine> lines, double total, DateTime when) {
    String money(double v) => v.toStringAsFixed(2);
    final r = EscPos(width: c.width);
    if (c.openDrawer) r.openDrawer();
    r.align(1);
    r.bold(true);
    r.big(true);
    r.text(c.shopName);
    r.big(false);
    r.bold(false);
    r.text('${when.day.toString().padLeft(2, '0')}-${when.month.toString().padLeft(2, '0')}-${when.year} '
        '${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}');
    r.align(0);
    r.line();
    for (final l in lines) {
      r.text(l.product.name);
      r.row('  ${l.qty} x ${money(l.product.price)}', money(l.total));
    }
    r.line();
    r.bold(true);
    r.row('TOTAAL SRD', money(total));
    r.bold(false);
    r.align(1);
    r.text('');
    r.text('Bedankt voor uw bezoek!');
    r.feedAndCut();
    return r.bytes;
  }

  /// Gooit een fout als printen mislukt; de verkoop zelf is dan al opgeslagen.
  Future<void> printBytes(PrinterConfig c, List<int> data) async {
    switch (c.type) {
      case PrinterType.none:
        return;
      case PrinterType.network:
        final parts = c.address.split(':');
        final port = parts.length > 1 ? int.tryParse(parts[1]) ?? 9100 : 9100;
        final s = await Socket.connect(parts[0], port, timeout: const Duration(seconds: 5));
        s.add(data);
        await s.flush();
        await s.close();
        return;
      case PrinterType.windows:
        // Printer moet gedeeld zijn op deze pc: \\localhost\<naam>
        await File('\\\\localhost\\${c.address}').writeAsBytes(data, mode: FileMode.writeOnly);
        return;
      case PrinterType.bluetooth:
        if (!await PrintBluetoothThermal.connectionStatus) {
          final ok = await PrintBluetoothThermal.connect(macPrinterAddress: c.address);
          if (!ok) throw Exception('Bluetooth-printer niet bereikbaar');
        }
        await PrintBluetoothThermal.writeBytes(data);
        return;
    }
  }

  Future<List<BluetoothInfo>> pairedBluetooth() => PrintBluetoothThermal.pairedBluetooths;
}

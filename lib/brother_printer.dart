import 'package:brother_printer/connection_type.dart';

import 'brother_device.dart';
import 'brother_printer_platform_interface.dart';

class BrotherPrinter {
  Future<List<BrotherDevice>> searchDevices({
    SearchConnectionType connectionType = SearchConnectionType.bluetooth,
  }) {
    return BrotherPrinterPlatform.instance.searchDevices(
      connectionType: connectionType,
    );
  }

  Future<void> bondDevice(BrotherDevice device) async {
    await BrotherPrinterPlatform.instance.bondDevice(device);
  }

  Future<void> printPdf({
    required String path,
    required BrotherDevice device,
    double? paperWidth,
    int copies = 1,
    bool widthOveride = false,
  }) async {
    await BrotherPrinterPlatform.instance.printPdf(
      path: path,
      device: device,
      paperWidth: paperWidth,
      widthOverride: widthOveride,
      copies: copies,
    );
  }
}

import 'package:brother_printer/brother_model.dart';
import 'package:brother_printer/connection_type.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'brother_device.dart';
import 'brother_printer_platform_interface.dart';

/// An implementation of [BrotherPrinterPlatform] that uses method channels.
class MethodChannelBrotherPrinter extends BrotherPrinterPlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('brother_printer');

  @override
  Future<List<BrotherDevice>> searchDevices({
    SearchConnectionType connectionType = SearchConnectionType.bluetooth,
  }) async {
    final rawDevices =
        await methodChannel.invokeMethod<List<dynamic>>('searchDevices', {
      'mode': connectionType.name,
    });

    final devices = rawDevices
            ?.map((x) => Map<String, String?>.from(x))
            .map((x) => BrotherDevice.fromJson(x))
            .whereType<BrotherDevice>()
            .toList() ??
        [];

    return devices;
  }

  @override
  Future<void> printPdf({
    required String path,
    required BrotherDevice device,
    double? paperWidth,
    int copies = 1,
    bool widthOverride = false,
  }) async {
    await methodChannel.invokeMethod('printPdf', {
      'path': path,
      'copies': copies,
      'macAddress': device.macAddress,
      'modelName': device.modelName,
      'paperWidth': paperWidth,
      'widthOverride': widthOverride,
      'bleAdvertiseLocalName': device.bleAdvertiseLocalName,
      'customPaperSizeFile': _getCustomPaperDirectory(device.model),
      'serialNumber': device.serialNumber,
    });
  }

  String? _getCustomPaperDirectory(BrotherModel model) {
    if (model.customPaperSizeFile != null) {
      return 'assets/bin/${model.customPaperSizeFile}';
    }

    return null;
  }

  @override
  Future<void> bondDevice(BrotherDevice device) async {
    await methodChannel.invokeMethod('bondDevice', {
      'deviceAddress': device.macAddress,
    });
  }
}

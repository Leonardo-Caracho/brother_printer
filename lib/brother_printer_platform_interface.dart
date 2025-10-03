import 'package:brother_printer/connection_type.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'brother_device.dart';
import 'brother_printer_method_channel.dart';

abstract class BrotherPrinterPlatform extends PlatformInterface {
  /// Constructs a BrotherPrinterPlatform.
  BrotherPrinterPlatform() : super(token: _token);

  static final Object _token = Object();

  static BrotherPrinterPlatform _instance = MethodChannelBrotherPrinter();

  /// The default instance of [BrotherPrinterPlatform] to use.
  ///
  /// Defaults to [MethodChannelBrotherPrinter].
  static BrotherPrinterPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [BrotherPrinterPlatform] when
  /// they register themselves.
  static set instance(BrotherPrinterPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<List<BrotherDevice>> searchDevices({
    SearchConnectionType connectionType = SearchConnectionType.bluetooth,
  });

  Future<void> bondDevice(BrotherDevice device);

  Future<void> printPdf({
    required String path,
    required BrotherDevice device,
    double? paperWidth,
    int copies = 1,
    bool widthOverride = false,
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:brother_printer/brother_printer_platform_interface.dart';
import 'package:brother_printer/brother_printer_method_channel.dart';

void main() {
  final BrotherPrinterPlatform initialPlatform =
      BrotherPrinterPlatform.instance;

  test('$MethodChannelBrotherPrinter is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelBrotherPrinter>());
  });
}

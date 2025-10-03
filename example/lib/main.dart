// ignore_for_file: use_key_in_widget_constructors, library_private_types_in_public_api

import 'dart:developer';
import 'dart:io';

import 'package:brother_printer/brother_device.dart';
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:brother_printer/brother_printer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  runApp(MyApp());
}

class MyApp extends StatefulWidget {
  @override
  _MyAppState createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _brotherPrinterPlugin = BrotherPrinter();
  List<BrotherDevice> _printers = [];
  BrotherDevice? _selectedPrinter;

  Future<void> _searchDevices() async {
    final devices = await _brotherPrinterPlugin.searchDevices();
    log('Devices found: ${devices.length}');
    setState(() {
      _printers = devices;
      _selectedPrinter = null; // Reset selection when searching again
    });
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.bluetoothScan,
      Permission.bluetooth,
      Permission.bluetoothConnect,
      Permission.location,
      Permission.accessMediaLocation,
      Permission.locationAlways,
    ].request();

    final bluetooth = await Permission.bluetooth.status;
    final bluetoothConnect = await Permission.bluetoothConnect.status;
    final bluetoothScan = await Permission.bluetoothScan.status;

    log('Bluetooth ${bluetooth.name}');
    log('bluetoothConnect ${bluetoothConnect.name}');
    log('bluetoothScan ${bluetoothScan.name}');
  }

  Future<void> _printPdf() async {
    if (_selectedPrinter != null) {
      final pdf = pw.Document();

      pdf.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) {
            // Changed from child to build
            return pw.Column(
              children: [
                pw.Text(
                  'Hello, PDF!',
                  style: pw.TextStyle(
                    fontSize: 20,
                  ),
                ),
                pw.Text(
                  'The cake is lie!',
                  style: pw.TextStyle(
                    fontSize: 12,
                  ),
                ),
                pw.Text(
                  'The cake is lie!',
                  style: pw.TextStyle(
                    fontSize: 20,
                  ),
                ),
                pw.Text(
                  'The cake is lie!',
                  style: pw.TextStyle(
                    fontSize: 20,
                  ),
                ),
                pw.Text(
                  'The cake is lie!',
                  style: pw.TextStyle(
                    fontSize: 20,
                  ),
                ),
                pw.Text(
                  'The cake is lie!',
                  style: pw.TextStyle(
                    fontSize: 20,
                  ),
                ),
              ],
            );
          }));

      final output =
          await getTemporaryDirectory(); // Or getApplicationDocumentsDirectory()
      final file = File("${output.path}/example.pdf");

      // Save the PDF to the file
      await file.writeAsBytes(await pdf.save());

      // Get the PDF file path
      final pdfPath = file.path;
      log("PDF Saved at: $pdfPath");

      try {
        await _brotherPrinterPlugin.printPdf(
          path: pdfPath,
          device: _selectedPrinter!,
          paperWidth: 4.0,
        );
      } catch (e) {
        log(e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Plugin Example App')),
        body: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  ElevatedButton(
                    onPressed: _searchDevices,
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                    child: Text('Search Devices'),
                  ),
                  ElevatedButton(
                    onPressed: _requestPermissions,
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.green),
                    child: Text('Ask Permissions'),
                  ),
                ],
              ),
              SizedBox(height: 20),
              if (_printers.isNotEmpty) ...[
                Text("Select a Printer:",
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Column(
                  children: _printers.map((printer) {
                    return ListTile(
                      title: Text(printer.model.nameAndroid),
                      leading: Radio<BrotherDevice>(
                        value: printer,
                        groupValue: _selectedPrinter,
                        onChanged: (value) {
                          setState(() {
                            _selectedPrinter = value;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ],
              SizedBox(height: 20),
              if (_selectedPrinter != null)
                Text("Selected Printer: $_selectedPrinter",
                    style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 20),
              ElevatedButton(
                onPressed: _selectedPrinter != null ? _printPdf : null,
                child: Text('Print PDF'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

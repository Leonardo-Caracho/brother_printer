// ignore_for_file: depend_on_referenced_packages

import 'package:equatable/equatable.dart';
import 'package:collection/collection.dart';
import 'brother_model.dart';

enum BrotherDeviceSource {
  network,
  bluetooth,
  ble,
  usb,
}

extension on BrotherDeviceSource {
  String toJsonString() {
    switch (this) {
      case BrotherDeviceSource.network:
        return 'network';
      case BrotherDeviceSource.bluetooth:
        return 'bluetooth';
      case BrotherDeviceSource.ble:
        return 'ble';
      case BrotherDeviceSource.usb:
        return 'usb';
    }
  }
}

class BrotherDevice extends Equatable {
  final String modelName;
  final String? macAddress;
  final String? bleAdvertiseLocalName;
  final BrotherDeviceSource source;
  final BrotherModel model;
  final String? serialNumber;

  const BrotherDevice({
    required this.source,
    required this.model,
    required this.modelName,
    this.macAddress,
    this.bleAdvertiseLocalName,
    this.serialNumber,
  });

  static BrotherDevice? fromJson(Map<String, String?> json) {
    if ((json['modelName'] == null &&
            json['printerName'] == null &&
            json['bleAdvertiseLocalName'] == null) ||
        json['source'] == null) {
      return null;
    }

    final modelFound = findModel(
      json['modelName'],
      json['bleAdvertiseLocalName'],
    );

    if (modelFound == null) {
      return null;
    }

    final sourceFound = _findSource(json['source']!);

    if (sourceFound == null) {
      return null;
    }

    return BrotherDevice(
      model: modelFound,
      modelName: modelFound.nameAndroid,
      macAddress: json['macAddress'],
      bleAdvertiseLocalName: json['bleAdvertiseLocalName'],
      source: sourceFound,
      serialNumber: json['serialNumber'],
    );
  }

  @override
  List<Object?> get props => [
        source,
        modelName,
        macAddress,
        bleAdvertiseLocalName,
        model,
        serialNumber,
      ];

  Map<String, String?> toJson() {
    return {
      'source': source.toJsonString(),
      'modelName': modelName,
      'macAddress': macAddress,
      'bleAdvertiseLocalName': bleAdvertiseLocalName,
      'serialNumber': serialNumber,
    };
  }

  String get name {
    return [
      modelName,
      bleAdvertiseLocalName,
      macAddress,
    ].whereType<String>().first;
  }

  static BrotherModel? findModel(
    String? modelName,
    String? bleAdvertiseLocalName,
  ) {
    final texts = [
      modelName,
      bleAdvertiseLocalName,
    ]
        .whereType<String>()
        .map((x) => x
            .replaceAll('_', '-')
            .replaceAll('Brother', '')
            .replaceAll(' ', ''))
        .toList();

    final sortedModels = [...brotherModels]..sort(
        (a, b) => b.nameAndroid.length.compareTo(a.nameAndroid.length),
      );

    return sortedModels.firstWhereOrNull(
        (model) => texts.any((x) => x.contains(model.nameAndroid)));
  }

  static BrotherDeviceSource? _findSource(String source) {
    switch (source) {
      case 'network':
        return BrotherDeviceSource.network;
      case 'bluetooth':
        return BrotherDeviceSource.bluetooth;
      case 'ble':
        return BrotherDeviceSource.ble;
      case 'usb':
        return BrotherDeviceSource.usb;
    }

    return null;
  }
}

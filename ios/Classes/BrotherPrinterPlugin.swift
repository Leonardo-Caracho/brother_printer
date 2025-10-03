import BRLMPrinterKit
import Flutter
import UIKit

public class BrotherPrinterPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "brother_printer", binaryMessenger: registrar.messenger())
    let instance = BrotherPrinterPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "searchDevices":
      Task {
        do {
          let printers = try await searchAllPrinters()
          result(printers)
        } catch {
          result(
            FlutterError(code: "SEARCH_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    case "printPdf":
      printPdf(call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func searchBLEPrinters() async throws -> [[String: Any]] {
    try await withCheckedThrowingContinuation { continuation in
      let option = BRLMBLESearchOption()
      option.searchDuration = 5

      var foundPrinters: [[String: Any]] = []

      let searcher = BRLMPrinterSearcher.startBLESearch(option) { channel in
        var printerInfo: [String: Any] = [:]
        printerInfo["source"] = "ble"
        printerInfo["modelName"] = channel.extraInfo?[BRLMChannelExtraInfoKeyModelName] as? String
        printerInfo["channelInfo"] = channel.channelInfo
        printerInfo["ipaddress"] = channel.extraInfo?[BRLMChannelExtraInfoKeyIpAddress] as? String
        printerInfo["bleAdvertiseLocalName"] =
          channel.extraInfo?[BRLMChannelExtraInfoKeyAdvertiseLocalName] as? String
        printerInfo["macAddress"] = channel.extraInfo?[BRLMChannelExtraInfoKeyMacAddress] as? String
        printerInfo["nodeName"] = channel.extraInfo?[BRLMChannelExtraInfoKeyNodeName] as? String
        printerInfo["location"] = channel.extraInfo?[BRLMChannelExtraInfoKeyLocation] as? String
        printerInfo["serialNumber"] =
          channel.extraInfo?[BRLMChannelExtraInfoKeySerialNumber] as? String

        foundPrinters.append(printerInfo)
      }

      DispatchQueue.main.asyncAfter(deadline: .now() + Double(option.searchDuration)) {
        if searcher.error.code != .noError {
          let nsError = NSError(
            domain: "com.brother.printersearch",
            code: searcher.error.code.rawValue,
            userInfo: [
              NSLocalizedDescriptionKey:
                "Printer search failed with code \(searcher.error.code.rawValue)"
            ]
          )
          continuation.resume(throwing: nsError)
        } else {
          continuation.resume(returning: foundPrinters)
        }
      }
    }
  }

  func searchBluetoothPrinters() async throws -> [[String: Any]] {
    try await withCheckedThrowingContinuation { continuation in
      var foundPrinters: [[String: Any]] = []

      let searcher = BRLMPrinterSearcher.startBluetoothSearch()

      // Map the discovered channels to the same structure as BLE printers
      let printerList = searcher.channels.map { channel -> [String: Any] in
        var printerInfo: [String: Any] = [:]
        printerInfo["source"] = "bluetooth"
        printerInfo["modelName"] = channel.extraInfo?[BRLMChannelExtraInfoKeyModelName] as? String
        printerInfo["channelInfo"] = channel.channelInfo
        printerInfo["ipaddress"] = channel.extraInfo?[BRLMChannelExtraInfoKeyIpAddress] as? String
        printerInfo["bleAdvertiseLocalName"] =
          channel.extraInfo?[BRLMChannelExtraInfoKeyAdvertiseLocalName] as? String
        printerInfo["macAddress"] = channel.extraInfo?[BRLMChannelExtraInfoKeyMacAddress] as? String
        printerInfo["nodeName"] = channel.extraInfo?[BRLMChannelExtraInfoKeyNodeName] as? String
        printerInfo["location"] = channel.extraInfo?[BRLMChannelExtraInfoKeyLocation] as? String
        printerInfo["serialNumber"] =
          channel.extraInfo?[BRLMChannelExtraInfoKeySerialNumber] as? String

        return printerInfo
      }

      foundPrinters.append(contentsOf: printerList)

      if searcher.error.code != .noError {
        let nsError = NSError(
          domain: "com.brother.printersearch",
          code: searcher.error.code.rawValue,
          userInfo: [
            NSLocalizedDescriptionKey:
              "Bluetooth printer search failed with code \(searcher.error.code.rawValue)"
          ]
        )
        continuation.resume(throwing: nsError)
      } else {
        continuation.resume(returning: foundPrinters)
      }
    }
  }

  func searchAllPrinters() async throws -> [[String: Any]] {
    var allPrinters: [[String: Any]] = []

    do {
      let bluetoothPrinters = try await searchBluetoothPrinters()
      allPrinters.append(contentsOf: bluetoothPrinters)
    } catch {
      print("Bluetooth search failed: \(error.localizedDescription)")
      // Continue with BLE search even if Bluetooth fails
    }

    do {
      let blePrinters = try await searchBLEPrinters()
      allPrinters.append(contentsOf: blePrinters)
    } catch {
      print("BLE search failed: \(error.localizedDescription)")
      if !allPrinters.isEmpty {
        return allPrinters
      }
      throw error
    }

    return allPrinters
  }

  func printPdf(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
      let path = args["path"] as? String,
      let modelName = args["modelName"] as? String,
      let paperWidth = args["paperWidth"] as? Double,
      let copies = args["copies"] as? Int,
      let customPaperSizeFile = args["customPaperSizeFile"] as? String
    else {
      result(
        FlutterError(code: "INVALID_ARGS", message: "Missing or invalid arguments", details: nil))
      return
    }

    // widthOverride is optional, default to false if not provided or not a Bool
    let widthOverride = args["widthOverride"] as? Bool ?? false
    let bleName = args["bleAdvertiseLocalName"] as? String
    let serialNumber = args["serialNumber"] as? String

    // Map the modelName string to BRLMPrinterModel
    print("Received modelName: \(modelName)")
    guard let model = getPrinterModel(from: modelName) else {
      result(
        FlutterError(
          code: "INVALID_MODEL", message: "Unsupported printer model: \(modelName)", details: nil))
      return
    }
    print("Mapped to BRLMPrinterModel: \(model.rawValue)")

    var channel: BRLMChannel

    if let bleName = bleName {
      channel = BRLMChannel(bleLocalName: bleName)
    } else if let serialNumber = serialNumber {
      channel = BRLMChannel(bluetoothSerialNumber: serialNumber)
    } else {
      result(
        FlutterError(
          code: "INVALID_ARGS",
          message: "Either bleAdvertiseLocalName or serialNumber must be provided", details: nil))
      return
    }

    let generateResult = BRLMPrinterDriverGenerator.open(channel)

    guard generateResult.error.code == BRLMOpenChannelErrorCode.noError,
      let printerDriver = generateResult.driver
    else {
      result(
        FlutterError(
          code: "OPEN_CHANNEL_FAILED", message: "Failed to open channel",
          details: generateResult.error.code.rawValue))
      return
    }

    defer {
      printerDriver.closeChannel()
    }

    let printSettings: BRLMPrintSettingsProtocol

    print("Received model: \(model.rawValue)")

    guard let settings = BRLMRJPrintSettings(defaultPrintSettingsWith: model) else {
      result(FlutterError(code: "SETTINGS_ERROR", message: "Printer not supported.", details: nil))
      return
    }
    settings.numCopies = UInt(copies)
    settings.halftone = .patternDither

    if let binPath = getCustomPaperSizeFile(customPaperSizeFile: customPaperSizeFile),
      !widthOverride
    {
      let binURL = URL(fileURLWithPath: binPath)
      settings.customPaperSize = BRLMCustomPaperSize(file: binURL)
    } else {
      settings.customPaperSize = BRLMCustomPaperSize(
        rollWithTapeWidth: CGFloat(paperWidth),
        margins: BRLMCustomPaperSizeMargins(
          top: CGFloat(0),
          left: CGFloat(0),
          bottom: CGFloat(0),
          right: CGFloat(0)
        ),
        unitOfLength: .inch
      )
    }

    printSettings = settings

    guard let pdfURL = URL(string: path) else {
      print("Invalid file path")
      result(
        FlutterError(
          code: "INVALID_PATH", message: "The provided path is not a valid URL.", details: nil))
      return
    }

    let printError = printerDriver.printPDF(with: pdfURL, settings: printSettings)

    if printError.code != BRLMPrintErrorCode.noError {
      result(
        FlutterError(
          code: "PRINT_FAILED", message: "Failed to print PDF", details: printError.code.rawValue))
    } else {
      result("Print command sent")
    }
  }

  private func getCustomPaperSizeFile(customPaperSizeFile: String) -> String? {
    // Get the plugin bundle, not the main bundle
    let pluginBundle = Bundle(for: type(of: self))

    do {
      let fileName = (customPaperSizeFile as NSString).lastPathComponent.replacingOccurrences(
        of: ".bin", with: "")

      guard let binPath = pluginBundle.path(forResource: fileName, ofType: "bin") else {
        print("Error: Could not find bin file: \(fileName).bin in plugin bundle")
        return nil
      }

      let tempDir = FileManager.default.temporaryDirectory
      let tempFile = tempDir.appendingPathComponent("rj-\(UUID().uuidString).bin")

      try FileManager.default.copyItem(atPath: binPath, toPath: tempFile.path)

      return tempFile.path
    } catch {
      print("Error reading bin file: \(error)")
      return nil
    }
  }

  /// Maps the model name string to the corresponding BRLMPrinterModel
  private func getPrinterModel(from modelName: String) -> BRLMPrinterModel? {
    switch modelName.lowercased() {
    // RJ series - 58mm
    case "brother rj-2050", "rj-2050", "rj2050":
      return .RJ_2050
    case "brother rj-2140", "rj-2140", "rj2140":
      return .RJ_2140
    case "brother rj-2150", "rj-2150", "rj2150":
      return .RJ_2150

    // RJ series - 76mm
    case "brother rj-3050", "rj-3050", "rj3050":
      return .RJ_3050
    case "brother rj-3050ai", "rj-3050ai", "rj3050ai":
      return .rj_3050Ai
    case "brother rj-3150", "rj-3150", "rj3150":
      return .RJ_3150
    case "brother rj-3150ai", "rj-3150ai", "rj3150ai":
      return .rj_3150Ai
    case "brother rj-3230b", "rj-3230b", "rj3230b":
      return .RJ_3230B

    // RJ series - 102mm
    case "brother rj-4030ai", "rj-4030ai", "rj4030ai":
      return .rj_4030Ai
    case "brother rj-4040", "rj-4040", "rj4040":
      return .RJ_4040
    case "brother rj-4230b", "rj-4230b", "rj4230b":
      return .RJ_4230B
    case "brother rj-4250wb", "rj-4250wb", "rj4250wb":
      return .RJ_4250WB

    // Add more models as needed
    default:
      print("Warning: Unknown printer model: \(modelName)")
      return nil
    }
  }
}

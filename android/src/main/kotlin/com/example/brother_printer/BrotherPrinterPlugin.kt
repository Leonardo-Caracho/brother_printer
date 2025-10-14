package com.example.brother_printer

import io.flutter.embedding.engine.plugins.FlutterPlugin
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.res.AssetManager
import java.io.IOException
import java.io.InputStream
import java.io.BufferedReader
import java.io.File 
import java.io.FileOutputStream 
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import android.util.Log
import com.brother.sdk.lmprinter.OpenChannelError
import com.brother.sdk.lmprinter.setting.*;
import com.brother.sdk.lmprinter.PrinterDriverGenerator
import com.brother.sdk.lmprinter.setting.CustomPaperSize

import android.content.Intent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

import com.brother.sdk.lmprinter.PrinterSearchError
import com.brother.sdk.lmprinter.BLESearchOption
import com.brother.sdk.lmprinter.Channel
import com.brother.sdk.lmprinter.Channel.ChannelType
import com.brother.sdk.lmprinter.PrinterSearcher
import kotlinx.coroutines.*
import kotlin.coroutines.CoroutineContext

import com.brother.sdk.lmprinter.setting.PrintSettings
import com.brother.sdk.lmprinter.PrinterModel;
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.bluetooth.BluetoothDevice
import android.os.Handler
import android.os.Looper

class BrotherPrinterPlugin : FlutterPlugin, MethodCallHandler, ActivityAware, CoroutineScope {
    private lateinit var channel: MethodChannel
    private var activity: Activity? = null
    private var context: Context? = null
    private lateinit var flutterPluginBinding: FlutterPlugin.FlutterPluginBinding

    private val REQUEST_ENABLE_BT = 1
    private val bluetoothAdapter: BluetoothAdapter?
        get() = BluetoothAdapter.getDefaultAdapter()

    override val coroutineContext: CoroutineContext = Dispatchers.Default + Job()
    private var cancelRoutine: (() -> Unit)? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        this.flutterPluginBinding = flutterPluginBinding
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "brother_printer")
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "searchDevices" -> searchDevices(call, result)
            "printPdf" -> printPdf(result, call)
            "bondDevice" -> bondDevice(call, result)
            else -> result.notImplemented()
        }
    }

    private fun getPrinterModel(name: String?): PrinterModel? {
        return PrinterModel.values().firstOrNull { it.name == name?.replace('-', '_') }
    } 

    private fun getCustomPaperSizeFile(customPaperSizeFile: String): String? {
        val assetManager = flutterPluginBinding.applicationContext.assets
        val key = flutterPluginBinding.flutterAssets.getAssetFilePathBySubpath(customPaperSizeFile, "brother_printer")

        return try {
            val inputStream = assetManager.open(key)
            val outputString = inputStream.bufferedReader().use { it.readText() }
            val outputDir = context?.cacheDir
            val outputFile = File.createTempFile("rj-", ".bin", outputDir)
            FileOutputStream(outputFile).use { it.write(outputString.toByteArray()) }
            inputStream.close()
            outputFile.toString()
        } catch (e: IOException) {
            Log.e("printPdf", "Error reading asset: ${e.message}", e)
            null
        }
    }

    private fun printPdf(result: Result, call: MethodCall) {
        val path = call.argument<String>("path")
        val macAddress = call.argument<String>("macAddress")
        val bleAdvertiseLocalName = call.argument<String>("bleAdvertiseLocalName")
        val modelName = call.argument<String>("modelName")
        val paperWidth = call.argument<Double>("paperWidth")?.toFloat() ?: 4.0f
        val copies = call.argument<Int>("copies")
        val customPaperSizeFile = call.argument<String>("customPaperSizeFile")
        var widthOverride: Boolean = call.argument<Boolean>("widthOverride") ?: false

        val printerModel = getPrinterModel(modelName)

        val channel = if (bleAdvertiseLocalName != null) {
            Log.d("PrintPDF", "BLE Advertise Local Name: $bleAdvertiseLocalName")
            Channel.newBluetoothLowEnergyChannel(bleAdvertiseLocalName, context, bluetoothAdapter)
        } else {
            Log.d("PrintPDF", "MAC Address: $macAddress")
            Channel.newBluetoothChannel(macAddress, bluetoothAdapter)
        }

        GlobalScope.launch(Dispatchers.IO) {
            val driverResult = PrinterDriverGenerator.openChannel(channel)

            withContext(Dispatchers.Main) {
                if (driverResult.error.code != OpenChannelError.ErrorCode.NoError) {
                    result.error(driverResult.error.code.toString(), "Error occurred while opening channel", null)
                    return@withContext
                }

                val settings = RJPrintSettings(printerModel).apply {
                    numCopies = copies ?: 1
                    workPath = context?.filesDir?.absolutePath ?: ""
                    setHalftone(com.brother.sdk.lmprinter.setting.PrintImageSettings.Halftone.PatternDither)
                }

                val fileContent = customPaperSizeFile?.let { getCustomPaperSizeFile(it) }
                if (fileContent != null && !widthOverride) {
                    val customSize = CustomPaperSize.newFile(fileContent)
                    settings.setCustomPaperSize(customSize)
                } else {
                    val margins = CustomPaperSize.Margins(0f, 0f, 0f, 0f)
                    val customSize = CustomPaperSize.newRollPaperSize(paperWidth, margins, CustomPaperSize.Unit.Inch)
                    settings.setCustomPaperSize(customSize)
                }

                val validation = ValidatePrintSettings.validate(settings)
                if (validation.errorCount > 0) {
                    result.error(
                        validation.issues[0].codeId.toString(),
                        validation.description(),
                        null
                    )
                    return@withContext
                }

                val driver = driverResult.driver ?: run {
                    result.error("DRIVER_NULL", "Printer driver is null after channel opened successfully.", null)
                    return@withContext
                }

                cancelRoutine = { driver.cancelPrinting() }

                val error = driver.printPDF(path, settings)
                driver.closeChannel()
                cancelRoutine = null

                val log = "EOF${error.code}\r\n${error.allLogs.joinToString("\r\n")}"
                Log.d("PrintPDF", log)
                result.success(log)
            }
        }
    }

    private fun searchDevices(call: MethodCall, result: Result) {
        when (call.argument<String>("mode")) {
            "ble" -> startBLESearch(result)
            "bluetooth" -> startBluetoothSearch(result)
            else -> result.error("INVALID_MODE", "Invalid mode specified", null)
        }
    }

    private fun startBLESearch(result: Result) {
        if (bluetoothAdapter?.isEnabled != true) {
            result.error("BLUETOOTH_DISABLED", "Bluetooth is not enabled", null)
            return
        }

        Log.d("FlutterBrotherBle", "Starting BLE search...")

        launch {
            val option = BLESearchOption(5.0)
            val printers = arrayListOf<Map<String, String?>>()

            val searchResult = PrinterSearcher.startBLESearch(context!!, option) { channel ->
                printers.add(
                    mapOf(
                        "source" to "ble",
                        "modelName" to (channel.extraInfo[Channel.ExtraInfoKey.ModelName] as? String ?: ""),
                        "bleAdvertiseLocalName" to (channel.extraInfo[Channel.ExtraInfoKey.AdvertiseLocalName] as? String ?: ""),
                        "macAddress" to null
                    )
                )
            }

            withContext(Dispatchers.Main) {
                if (searchResult.error.code == PrinterSearchError.ErrorCode.NoError) {
                    result.success(printers)
                } else {
                    result.error("SEARCH_ERROR", "Error searching for printers", null)
                }
            }
        }
    }

    private fun searchPairedDevices(result: Result) {
        if (bluetoothAdapter?.isEnabled != true) {
            result.error("BLUETOOTH_DISABLED", "Bluetooth is not enabled", null)
            return
        }

        Log.d("FlutterBrotherBluetooth", "Starting Bluetooth search...")

        launch {
            val printers = PrinterSearcher.startBluetoothSearch(context).channels.map { channel ->
                mapOf(
                    "source" to "bluetooth",
                    "modelName" to (channel.extraInfo[Channel.ExtraInfoKey.ModelName] as? String ?: ""),
                    "bleAdvertiseLocalName" to null,
                    "macAddress" to channel.channelInfo.toString()
                )
            }

            withContext(Dispatchers.Main) {
                result.success(printers)
            }
        }
    }

    //// BLUETOOTH SEARCH
    private fun startBluetoothSearch(result: Result) {
        val adapter = bluetoothAdapter
        if (adapter?.isEnabled != true) {
            result.error("BLUETOOTH_DISABLED", "Bluetooth is not enabled", null)
            return
        }

        // Use a more efficient data structure for tracking unique devices
        val uniqueDevices = mutableMapOf<String, Map<String, String?>>()
        var isSearchComplete = false
        val timeoutHandler = Handler(Looper.getMainLooper())

      
        val discoveryReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                when (intent.action) {
                    BluetoothDevice.ACTION_FOUND -> {
                        val device: BluetoothDevice? =
                            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                        
                        device?.let {
                            val address = it.address
                            // Only process if we haven't seen this device before
                            if (!uniqueDevices.containsKey(address)) {
                                val name = it.name ?: "Unknown"
                                uniqueDevices[address] = mapOf(
                                    "source" to "bluetooth",
                                    "modelName" to name,
                                    "bleAdvertiseLocalName" to null,
                                    "macAddress" to address
                                )
                                Log.d("BT", "Found new device: $name - $address")
                            }
                        }
                    }
                    BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
                        if (!isSearchComplete) {
                            isSearchComplete = true
                            timeoutHandler.removeCallbacksAndMessages(null)
                            context.unregisterReceiver(this)
                            result.success(uniqueDevices.values.toList())
                        }
                    }
                }
            }
        }

        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_FOUND)
            addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
        }

        context?.registerReceiver(discoveryReceiver, filter)

        // Set a 15-second timeout (Android's default discovery is ~12 seconds)
        timeoutHandler.postDelayed({
            if (!isSearchComplete) {
                isSearchComplete = true
                context?.unregisterReceiver(discoveryReceiver)
                result.success(uniqueDevices.values.toList())
            }
        }, 15000)

        // Cancel any ongoing discovery before starting a new one
        if (adapter.isDiscovering) {
            adapter.cancelDiscovery()
        }
        
        // Start discovery with a shorter scan interval
        adapter.startDiscovery()
    }

    private fun bondDevice(call: MethodCall, result: Result) {
        val adapter = bluetoothAdapter
        if (adapter?.isEnabled != true) {
            result.error("BLUETOOTH_DISABLED", "Bluetooth is not enabled", null)
            return
        }

        val deviceAddress = call.argument<String>("deviceAddress")
        if (deviceAddress == null) {
            result.error("INVALID_ADDRESS", "Device address is required", null)
            return
        }

        val currentContext = context
        if (currentContext == null) {
            result.error("CONTEXT_NULL", "Application context is not available", null)
            return
        }

        val timeoutHandler = android.os.Handler(currentContext.mainLooper)
        var resultSent = false

        // First check if device is already paired
        val pairedDevice = adapter.bondedDevices.find { it.address == deviceAddress }
        if (pairedDevice != null) {
            Log.d("BT", "Device already paired: ${pairedDevice.name}")
            result.success("ALREADY_BONDED")
            return
        }

        // Get the device directly using the MAC address
        val device = adapter.getRemoteDevice(deviceAddress)
        if (device == null) {
            result.error("DEVICE_NOT_FOUND", "Could not find device with address: $deviceAddress", null)
            return
        }

        // Create discoveryReceiver before defining timeoutRunnable
        lateinit var discoveryReceiver: BroadcastReceiver

        // Define the timeout runnable
        val timeoutRunnable = Runnable {
            if (!resultSent) {
                Log.d("BT", "Bonding timed out")
                result.error("TIMEOUT", "Bonding timed out", null)
                resultSent = true
                try {
                    currentContext.unregisterReceiver(discoveryReceiver)
                } catch (e: Exception) {
                    // Already unregistered
                }
            }
        }

        discoveryReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                when (intent.action) {
                    BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                        val device: BluetoothDevice? =
                            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                        val bondState = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, -1)
                        device?.let {
                            if (it.address == deviceAddress) {
                                when (bondState) {
                                    BluetoothDevice.BOND_BONDED -> {
                                        Log.d("BT", "Successfully bonded with: ${it.name}")
                                        if (!resultSent) {
                                            result.success("BONDED")
                                            resultSent = true
                                            timeoutHandler.removeCallbacks(timeoutRunnable)
                                            currentContext.unregisterReceiver(this)
                                        }
                                    }
                                    BluetoothDevice.BOND_NONE -> {
                                        Log.d("BT", "Bonding failed or was refused for: ${it.name}")
                                        if (!resultSent) {
                                            result.error("BOND_FAILED", "Bonding failed or was refused", null)
                                            resultSent = true
                                            timeoutHandler.removeCallbacks(timeoutRunnable)
                                            currentContext.unregisterReceiver(this)
                                        }
                                    }
                                    BluetoothDevice.BOND_BONDING -> {
                                        Log.d("BT", "Bonding in progress with: ${it.name}")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
        }

        currentContext.registerReceiver(discoveryReceiver, filter)
        timeoutHandler.postDelayed(timeoutRunnable, 20000)

        // Attempt to bond directly
        Log.d("BT", "Attempting to bond with device: ${device.name}")
        val bondResult = device.createBond()
        Log.d("BT", "Bond creation initiated: $bondResult")
        
        if (!bondResult) {
            result.error("BOND_FAILED", "Failed to initiate bonding", null)
            resultSent = true
            timeoutHandler.removeCallbacks(timeoutRunnable)
            currentContext.unregisterReceiver(discoveryReceiver)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        context = binding.activity.applicationContext
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }
}

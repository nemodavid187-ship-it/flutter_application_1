import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

void main() {
  runApp(const MyScooterApp());
}

class MyScooterApp extends StatelessWidget {
  const MyScooterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const ScooterDashboard(),
    );
  }
}

class ScooterDashboard extends StatefulWidget {
  const ScooterDashboard({super.key});

  @override
  State<ScooterDashboard> createState() => _ScooterDashboardState();
}

class _ScooterDashboardState extends State<ScooterDashboard> {
  bool isConnected = true;
  int speed = 25;
  double voltage = 54.2;
  int batteryPercentage = 88;
  BluetoothDevice? targetDevice;
  StreamSubscription? connectionSubscription;
  StreamSubscription? valueSubscription;

  // הכתובות המדויקות שפיצחנו מצילומי ה-LightBlue שלך
  final String serviceUUID = "fff0";
  final String characteristicUUID = "fff2";

  @override
  void initState() {
    super.initState();
   // startBluetoothScan();
  }

  void startBluetoothScan() async {
    // סורק קורקינטים באזור
    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
    
    FlutterBluePlus.scanResults.listen((results) async {
      for (ScanResult r in results) {
        // מחפש את המסך החדש שלך שנקרא G100
        if (r.device.platformName == "G100" && targetDevice == null) {
          targetDevice = r.device;
          await FlutterBluePlus.stopScan();
          connectToScooter();
        }
      }
    });
  }

  void connectToScooter() async {
    if (targetDevice == null) return;

    try {
      await targetDevice!.connect();
      setState(() { isConnected = true; });

      // גילוי השירותים של הקורקינט
      List<BluetoothService> services = await targetDevice!.discoverServices();
      for (BluetoothService service in services) {
        if (service.uuid.toString().toLowerCase().contains(serviceUUID)) {
          for (BluetoothCharacteristic characteristic in service.characteristics) {
            if (characteristic.uuid.toString().toLowerCase().contains(characteristicUUID)) {
              
              // הפעלת האזנה חיה לנתונים (Notify)
              await characteristic.setNotifyValue(true);
              
              valueSubscription = characteristic.lastValueStream.listen((value) {
                if (value.length >= 18) {
                  decodeScooterData(value);
                }
              });
            }
          }
        }
      }
    } catch (e) {
      targetDevice = null;
      startBluetoothScan();
    }
  }

  void decodeScooterData(List<int> bytes) {
    setState(() {
      // 1. פיענוח מהירות (בתאים 14 ו-15)
      int rawSpeedLow = bytes[14];
      int rawSpeedHigh = bytes[15];
      int combinedSpeedRaw = (rawSpeedHigh << 8) | rawSpeedLow;
      
      if (combinedSpeedRaw > 0) {
        speed = (combinedSpeedRaw * 0.0198).round();
      } else {
        speed = 0;
      }

      // 2. פיענוח סוללה ומתח (בתאים 16 ו-17)
      int batteryLow = bytes[16];
      int batteryHigh = bytes[17];
      int combinedBatteryRaw = (batteryHigh << 8) | batteryLow;

      voltage = combinedBatteryRaw / 50.0;

      // חישוב אחוזים ממתח מלא (54.6V) עד ריק (40V)
      double maxVolt = 54.6;
      double minVolt = 40.0;
      double percentage = ((voltage - minVolt) / (maxVolt - minVolt)) * 100;
      batteryPercentage = percentage.clamp(0, 100).toInt();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // סטטוס חיבור עליון
            Container(
              margin: const EdgeInsets.all(20),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: isConnected ? Colors.green : Colors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isConnected ? "מחובר לקורקינט" : "מחפש קורקינט G100...",
                    style:  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),

            // מד מהירות מרכזי ענק
            Column(
              children: [
                Text(
                  "$speed",
                  style: const TextStyle(fontSize: 120, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const Text(
                  "קמ\"ש",
                  style: TextStyle(fontSize: 24, color: Colors.grey, fontWeight: FontWeight.w500),
                ),
              ],
            ),

            // מד סוללה תחתון
            Padding(
              padding: const EdgeInsets.only(bottom: 40.0, left: 30, right: 30),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.battery_charging_full, color: Colors.green, size: 28),
                      const SizedBox(width: 8),
                      Text(
                        "$batteryPercentage%",
                        style: const TextStyle(fontSize: 50, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    "${voltage.toStringAsFixed(1)} V",
                    style: const TextStyle(fontSize: 18, color: Colors.grey, fontFamily: 'monospace'),
                  ),
                  const SizedBox(height: 20),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: batteryPercentage / 100,
                      minHeight: 12,
                      backgroundColor: Colors.white10,
                      valueColor: const AlwaysStoppedAnimation<Color>(Colors.green),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    connectionSubscription?.cancel();
    valueSubscription?.cancel();
    super.dispose();
  }
}
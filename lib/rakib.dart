import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:io';

const String serverIp = "18.141.164.166";
const int serverPort = 8080;

const int deviceId = 11;
const List<int> key = [0x41, 0x42, 0x43]; // 'A', 'B', 'C'

class MainPage extends StatefulWidget {
  @override
  _MainPageState createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  String connectionStatus = "Connecting to server...";
  String gpsStatus = "Fetching GPS...";
  String lastUpdated = "Last updated: Never";

  Socket? socket;
  Timer? gpsUpdateTimer;
  bool isConnected = false;

  @override
  void initState() {
    super.initState();
    connectToServer();
  }

  @override
  void dispose() {
    gpsUpdateTimer?.cancel();
    socket?.close();
    super.dispose();
  }

  Future<void> connectToServer() async {
    try {
      socket = await Socket.connect(serverIp, serverPort);
      isConnected = true;
      setState(() {
        connectionStatus = "✅ Connected to TCP Server: $serverIp:$serverPort";
      });
      print("✅ Connected to TCP Server: $serverIp:$serverPort");

      socket!.listen(
            (Uint8List data) {
          print("📡 Data received from server: ${data.length} bytes");
        },
        onError: (error) {
          print("❌ Socket error: $error");
          handleDisconnection("❌ Connection error. Reconnecting...");
        },
        onDone: () {
          print("❌ Server closed connection.");
          handleDisconnection("❌ Connection lost. Reconnecting...");
        },
        cancelOnError: true,
      );

      gpsUpdateTimer = Timer.periodic(Duration(seconds: 1), (timer) async {
        await sendGpsData();
      });
    } catch (e) {
      print("❌ Error connecting to TCP server: $e");
      setState(() {
        connectionStatus = "❌ Error connecting to server. Retrying...";
      });
      reconnect();
    }
  }

  void handleDisconnection(String message) {
    isConnected = false;
    socket?.destroy();
    setState(() {
      connectionStatus = message;
    });
    reconnect();
  }

  Future<void> reconnect() async {
    await Future.delayed(Duration(seconds: 5));
    connectToServer();
  }

  Future<void> sendGpsData() async {
    try {
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      DateTime now = DateTime.now().toUtc();
      int hh = now.hour;
      int mm = now.minute;
      int ss = now.second;
      double lat = position.latitude;
      double lon = position.longitude;
      int speed = (position.speed * 3.6).round().clamp(0, 99);

      setState(() {
        gpsStatus = "Lat: $lat, Lon: $lon | Speed: $speed km/h";
        lastUpdated = "Last updated: $hh:$mm:$ss";
      });

      print("Sending: Lat: $lat, Lon: $lon @ $hh:$mm:$ss | Speed: $speed km/h");

      Uint8List packet = buildBinaryPacket(lat, lon, hh, mm, ss, speed);

      if (isConnected && socket != null) {
        socket!.add(packet);
        print("📤 Sent 19-byte packet to server.");
      } else {
        print("⚠️ Not connected to server. Packet not sent.");
      }
    } catch (e) {
      print("❌ GPS Error: $e");
      setState(() {
        gpsStatus = "❌ GPS Error: $e";
      });
    }
  }

  Uint8List buildBinaryPacket(double lat, double lon, int hh, int mm, int ss, int speed) {
    final packet = BytesBuilder();
    packet.addByte(0x7E); // Start byte
    packet.addByte(deviceId);
    packet.add(key); // Key A,B,C
    packet.addByte(hh);
    packet.addByte(mm);
    packet.addByte(ss);

    final byteData = ByteData(8);
    byteData.setFloat32(0, lat, Endian.little);
    byteData.setFloat32(4, lon, Endian.little);
    packet.add(byteData.buffer.asUint8List());

    packet.addByte(speed);

    Uint8List raw = packet.toBytes();
    int checksum = 0;
    for (int i = 1; i < 18; i++) {
      checksum ^= raw[i];
    }
    packet.addByte(checksum);
    packet.addByte(0x7F); // End byte

    return packet.toBytes();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('GPS & TCP Connection'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Connection Status: $connectionStatus'),
            SizedBox(height: 20),
            Text('GPS Status: $gpsStatus'),
            SizedBox(height: 20),
            Text(lastUpdated),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: reconnect,
              child: Text('Reconnect'),
            ),
          ],
        ),
      ),
    );
  }
}

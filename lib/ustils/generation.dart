import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../Keys constants.dart';

class GenerateQRCodeScreen extends StatelessWidget {
  final String instanceId;

  const GenerateQRCodeScreen({super.key, required this.instanceId});

  String _buildQrPayload() {
    if (qrSigningSecret.isEmpty) return instanceId;
    final payload = jsonEncode({
      'id': instanceId,
      'exp': DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch,
      'nonce': Random.secure().nextInt(0x7fffffff),
    });
    final signature = Hmac(sha256, utf8.encode(qrSigningSecret))
        .convert(utf8.encode(payload))
        .toString();
    return jsonEncode({'d': payload, 's': signature.substring(0, 16)});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Attendance',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 20),
            const Text(
              'Generate QR Code',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 25),


            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF2E5C57),
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(30),
              child: Center(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.15),
                        blurRadius: 10,
                        offset: const Offset(4, 4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(20),
                  child: QrImageView(
                    data: _buildQrPayload(),
                    size: 200,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            const Text(
              'Students can scan this QR code to mark their attendance for the current class.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.black54,
              ),
            ),

            const SizedBox(height: 30),


            SizedBox(
              width: 180,
              height: 45,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD97A27),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
            //    icon: const Icon(Icons.refresh, color: Colors.white),
                label: const Text(
                  'Generate QR Code',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () {

                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

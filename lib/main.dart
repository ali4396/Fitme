import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color kGold = Color(0xFFB8963E);
const Color kCream = Color(0xFFFAF7F2);
const Color kInk = Color(0xFF2B2622);

void main() => runApp(const FitMeApp());

// ---------------------------------------------------------------------------
// Try-on services
// ---------------------------------------------------------------------------

class TryOnException implements Exception {
  TryOnException(this.message);
  final String message;
  @override
  String toString() => message;
}

class _NotFound implements Exception {}

Future<String> _toDataUri(File file) async {
  final bytes = await file.readAsBytes();
  return 'data:image/jpeg;base64,${base64Encode(bytes)}';
}

/// Free option: public IDM-VTON demo on Hugging Face Spaces.
/// It may be busy, asleep, or out of free GPU quota.
class HuggingFaceTryOn {
  static const String base = 'https://yisol-idm-vton.hf.space';

  static Future<Uint8List> run({
    required File person,
    required File garment,
    required String description,
    String token = '',
  }) async {
    final headers = <String, String>{
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
    try {
      // Newer Gradio versions use /gradio_api, older ones use no prefix.
      for (final prefix in ['/gradio_api', '']) {
        try {
          return await _attempt(prefix, headers, person, garment, description);
        } on _NotFound {
          continue;
        }
      }
    } on TimeoutException {
      throw TryOnException(
          'The free server took too long. Please try again later.');
    } on SocketException {
      throw TryOnException('No internet connection.');
    }
    throw TryOnException(
        'The free server did not respond. It may be asleep or busy. '
        'Please try again in a few minutes.');
  }

  static Future<Uint8List> _attempt(
    String prefix,
    Map<String, String> headers,
    File person,
    File garment,
    String description,
  ) async {
    // 1) Upload both images.
    final upload = http.MultipartRequest('POST', Uri.parse('$base$prefix/upload'));
    upload.headers.addAll(headers);

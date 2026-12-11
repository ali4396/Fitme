import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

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
    upload.files.add(await http.MultipartFile.fromPath('files', person.path,
        filename: 'person.jpg'));
    upload.files.add(await http.MultipartFile.fromPath('files', garment.path,
        filename: 'garment.jpg'));
    final upRes = await http.Response.fromStream(
        await upload.send().timeout(const Duration(seconds: 90)));
    if (upRes.statusCode == 404) throw _NotFound();
    if (upRes.statusCode != 200) {
      throw TryOnException(
          'The free server is not available right now (${upRes.statusCode}). '
          'Please try again later.');
    }
    final paths = (jsonDecode(upRes.body) as List).cast<String>();
    if (paths.length < 2) throw TryOnException('Upload failed. Please retry.');

    Map<String, dynamic> fileData(String path) => {
          'path': path,
          'meta': {'_type': 'gradio.FileData'},
        };

    // 2) Start the job.
    final callRes = await http
        .post(
          Uri.parse('$base$prefix/call/tryon'),
          headers: {...headers, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'data': [
              {
                'background': fileData(paths[0]),
                'layers': [],
                'composite': null,
              },
              fileData(paths[1]),
              description,
              true, // auto-mask
              false, // auto-crop
              30, // denoise steps
              42, // seed
            ],
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (callRes.statusCode == 404) throw _NotFound();
    if (callRes.statusCode == 429) {
      throw TryOnException(
          'Free limit reached. Add a Hugging Face token in Settings, '
          'or try again later.');
    }
    if (callRes.statusCode != 200) {
      throw TryOnException(
          'The free server refused the request (${callRes.statusCode}).');
    }
    final String eventId =
        (jsonDecode(callRes.body) as Map<String, dynamic>)['event_id'] as String;

    // 3) Wait for the result (server-sent events).
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse('$base$prefix/call/tryon/$eventId'));
      req.headers.addAll(headers);
      final resp = await client.send(req).timeout(const Duration(seconds: 60));
      if (resp.statusCode != 200) {
        throw TryOnException(
            'Could not read the result (${resp.statusCode}).');
      }

      String? event;
      final lines = resp.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(minutes: 5));

      await for (final line in lines) {
        if (line.startsWith('event:')) {
          event = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          final payload = line.substring(5).trim();
          if (event == 'complete') {
            final out = jsonDecode(payload) as List;
            final first = out.first as Map<String, dynamic>;
            final String url = (first['url'] as String?) ??
                '$base$prefix/file=${first['path']}';
            final img = await http
                .get(Uri.parse(url), headers: headers)
                .timeout(const Duration(seconds: 90));
            if (img.statusCode != 200) {
              throw TryOnException('Could not download the result image.');
            }
            return img.bodyBytes;
          }
          if (event == 'error') {
            if (payload.toLowerCase().contains('quota')) {
              throw TryOnException(
                  'Free GPU quota used up. Add a Hugging Face token in '
                  'Settings, or try again later.');
            }
            throw TryOnException(
                'The free server could not make this image. Try clearer photos '
                'or try again later.');
          }
        }
      }
      throw TryOnException('The server closed without a result. Please retry.');
    } finally {
      client.close();
    }
  }
}

/// Paid option: fal.ai (fast and reliable, needs an API key and credits).
class FalTryOn {
  static Future<Uint8List> run({
    required File person,
    required File garment,
    required String description,
    required String key,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('https://fal.run/fal-ai/idm-vton'),
            headers: {
              'Authorization': 'Key $key',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'human_image_url': await _toDataUri(person),
              'garment_image_url': await _toDataUri(garment),
              'description': description,
            }),
          )
          .timeout(const Duration(seconds: 240));

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw TryOnException(
            'The API key was not accepted. Please check it in Settings.');
      }
      if (response.statusCode != 200) {
        throw TryOnException(
            'The server returned an error (${response.statusCode}).');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final String? url = data['image']?['url'] as String?;
      if (url == null) throw TryOnException('No image came back. Try again.');
      final img = await http.get(Uri.parse(url));
      if (img.statusCode != 200) {
        throw TryOnException('Could not download the result.');
      }
      return img.bodyBytes;
    } on TimeoutException {
      throw TryOnException('The server took too long. Please try again.');
    } on SocketException {
      throw TryOnException('No internet connection.');
    }
  }
}

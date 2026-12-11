import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';
import 'services.dart';
import 'settings_page.dart';

void main() => runApp(const FitMeApp());

class FitMeApp extends StatelessWidget {
  const FitMeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FitMe AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kGold,
          brightness: Brightness.light,
          surface: kCream,
        ),
        scaffoldBackgroundColor: kCream,
        appBarTheme: const AppBarTheme(
          backgroundColor: kCream,
          foregroundColor: kInk,
          elevation: 0,
          centerTitle: true,
        ),
      ),
      home: const TryOnPage(),
    );
  }
}

class TryOnPage extends StatefulWidget {
  const TryOnPage({super.key});

  @override
  State<TryOnPage> createState() => _TryOnPageState();
}

class _TryOnPageState extends State<TryOnPage> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _descController =
      TextEditingController(text: 'a piece of clothing');

  File? _person;
  File? _garment;
  Uint8List? _result;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool isPerson}) async {
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: kCream,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Camera'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final XFile? picked = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (picked == null) return;

    setState(() {
      if (isPerson) {
        _person = File(picked.path);
      } else {
        _garment = File(picked.path);
      }
      _result = null;
      _error = null;
    });
  }

  Future<void> _tryOn() async {
    if (_person == null || _garment == null) return;

    final prefs = await SharedPreferences.getInstance();
    final String provider = prefs.getString('provider') ?? 'hf';
    final String falKey = (prefs.getString('fal_key') ?? '').trim();
    final String hfToken = (prefs.getString('hf_token') ?? '').trim();
    final String desc = _descController.text.trim().isEmpty
        ? 'a piece of clothing'
        : _descController.text.trim();

    if (provider == 'fal' && falKey.isEmpty) {
      setState(() => _error = 'Please add your fal.ai key in Settings first.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });

    try {
      final Uint8List bytes = provider == 'fal'
          ? await FalTryOn.run(
              person: _person!,
              garment: _garment!,
              description: desc,
              key: falKey,
            )
          : await HuggingFaceTryOn.run(
              person: _person!,
              garment: _garment!,
              description: desc,
              token: hfToken,
            );
      setState(() => _result = bytes);
    } on TryOnException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _share() async {
    if (_result == null) return;
    final dir = await getTemporaryDirectory();
    final file = File(
        '${dir.path}/fitme_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await file.writeAsBytes(_result!);
    await Share.shareXFiles([XFile(file.path)], text: 'Made with FitMe AI');
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = _person != null && _garment != null && !_loading;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'FitMe AI',
          style: TextStyle(fontWeight: FontWeight.w600, letterSpacing: 1.2),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: _PhotoCard(
                    title: 'Your photo',
                    hint: 'Full body, facing the camera',
                    file: _person,
                    onTap: () => _pick(isPerson: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PhotoCard(
                    title: 'Clothing',
                    hint: 'One item on a plain background',
                    file: _garment,
                    onTap: () => _pick(isPerson: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _descController,
              decoration: InputDecoration(
                labelText: 'Describe the clothing (English)',
                hintText: 'e.g. a red cotton t-shirt',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: kGold,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: ready ? _tryOn : null,
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Try it on', style: TextStyle(fontSize: 16)),
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'This can take a few minutes on the free server...',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            if (_result != null) ...[
              const SizedBox(height: 20),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.memory(_result!),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _share,
                icon: const Icon(Icons.ios_share),
                label: const Text('Save / Share'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    required this.title,
    required this.hint,
    required this.file,
    required this.onTap,
  });

  final String title;
  final String hint;
  final File? file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kGold.withValues(alpha: 0.5)),
          ),
          clipBehavior: Clip.antiAlias,
          child: file != null
              ? Image.file(file!, fit: BoxFit.cover)
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.add_a_photo_outlined,
                          size: 34, color: kGold),
                      const SizedBox(height: 10),
                      Text(title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, color: kInk)),
                      const SizedBox(height: 4),
                      Text(
                        hint,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

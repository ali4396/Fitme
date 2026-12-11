import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _hfController = TextEditingController();
  final TextEditingController _falController = TextEditingController();
  String _provider = 'hf';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _provider = prefs.getString('provider') ?? 'hf';
        _hfController.text = prefs.getString('hf_token') ?? '';
        _falController.text = prefs.getString('fal_key') ?? '';
      });
    });
  }

  @override
  void dispose() {
    _hfController.dispose();
    _falController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('provider', _provider);
    await prefs.setString('hf_token', _hfController.text.trim());
    await prefs.setString('fal_key', _falController.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));
    Navigator.pop(context);
  }

  InputDecoration _field(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Try-on server',
              style: TextStyle(fontWeight: FontWeight.w600, color: kInk)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'hf', label: Text('Free')),
              ButtonSegment(value: 'fal', label: Text('Paid (fast)')),
            ],
            selected: {_provider},
            onSelectionChanged: (s) => setState(() => _provider = s.first),
          ),
          const SizedBox(height: 20),
          if (_provider == 'hf') ...[
            const Text(
              'Free mode uses a public demo on Hugging Face. It can be slow, '
              'busy or limited. Adding a free Hugging Face token (optional) '
              'gives you a larger daily limit.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _hfController,
              obscureText: true,
              decoration: _field('Hugging Face token (optional)'),
            ),
          ] else ...[
            const Text(
              'Paid mode uses fal.ai. It is faster and more reliable, but '
              'each image costs a small amount.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _falController,
              obscureText: true,
              decoration: _field('fal.ai API key'),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: kGold,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: _save,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

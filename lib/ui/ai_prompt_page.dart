import 'package:flutter/material.dart';

import '../core/ai_prompt.dart';
import '../data/services.dart';

/// "Yapay zekâya yorumlat" ile gönderilen metnin baş kısmını (sorular ve
/// kurallar) düzenleme sayfası. İlanın bilgileri bu metnin altına eklenir.
class AiPromptPage extends StatefulWidget {
  const AiPromptPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AiPromptPage()));

  @override
  State<AiPromptPage> createState() => _AiPromptPageState();
}

class _AiPromptPageState extends State<AiPromptPage> {
  final _vehicle = TextEditingController();
  final _generic = TextEditingController();
  AiPromptTexts? _saved;
  bool _vehicleTab = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _vehicle.addListener(_changed);
    _generic.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    _vehicle.dispose();
    _generic.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _load() async {
    final texts = await Services.instance.aiPrompts.load();
    if (!mounted) return;
    _vehicle.text = texts.vehicle;
    _generic.text = texts.generic;
    setState(() => _saved = texts);
  }

  bool get _dirty =>
      _saved != null && (_vehicle.text.trim() != _saved!.vehicle || _generic.text.trim() != _saved!.generic);

  TextEditingController get _current => _vehicleTab ? _vehicle : _generic;
  String get _currentDefault => _vehicleTab ? AiPromptTexts.defaultVehicle : AiPromptTexts.defaultGeneric;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final store = Services.instance.aiPrompts;
      await store.save(AiPromptTexts(vehicle: _vehicle.text, generic: _generic.text));
      final texts = await store.load();
      if (!mounted) return;
      // Boş bırakılan metin varsayılana döner; alanlar kaydedilen hali göstersin.
      if (_vehicle.text.trim() != texts.vehicle) _vehicle.text = texts.vehicle;
      if (_generic.text.trim() != texts.generic) _generic.text = texts.generic;
      setState(() => _saved = texts);
      _toast('Sorular kaydedildi.');
    } catch (e) {
      if (mounted) _toast('Kaydedilemedi: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Değişiklikler kaydedilmedi'),
        content: const Text('Sorularda yaptığın değişiklikler kaydedilsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'discard'), child: const Text('Kaydetme')),
          FilledButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Kaydet')),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'save') {
      await _save();
      if (!mounted || _dirty) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loaded = _saved != null;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Yapay zekâ soruları'),
          actions: [
            TextButton(
              onPressed: _dirty && !_saving ? _save : null,
              child: const Text('Kaydet'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: !loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Text(
                    '"Yapay zekâya yorumlat" dediğinde bu metin en başa yazılır. İlanın bilgileri, '
                    'açıklaması ve takip geçmişi metnin altına kendiliğinden eklenir.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Araç ilanları')),
                      ButtonSegment(value: false, label: Text('Diğer ilanlar')),
                    ],
                    selected: {_vehicleTab},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() => _vehicleTab = s.first),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: ValueKey(_vehicleTab),
                    controller: _current,
                    minLines: 12,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    style: theme.textTheme.bodyMedium,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      alignLabelWithHint: true,
                      labelText: _vehicleTab ? 'Araç ilanları için sorular' : 'Diğer ilanlar için sorular',
                      helperText: 'Boş bırakırsan hazır metin kullanılır.',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _current.text.trim() == _currentDefault
                          ? null
                          : () => _current.text = _currentDefault,
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Hazır metne dön'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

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
  // Sıra: araç, emlak, diğer.
  static const _labels = ['Araç', 'Emlak', 'Diğer'];
  static const _defaults = [
    AiPromptTexts.defaultVehicle,
    AiPromptTexts.defaultRealEstate,
    AiPromptTexts.defaultGeneric,
  ];
  final _controllers = [TextEditingController(), TextEditingController(), TextEditingController()];
  AiPromptTexts? _saved;
  int _tab = 0;

  static List<String> _values(AiPromptTexts texts) => [texts.vehicle, texts.realEstate, texts.generic];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_changed);
    }
    _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _load() async {
    final texts = await Services.instance.aiPrompts.load();
    if (!mounted) return;
    final values = _values(texts);
    for (var i = 0; i < _controllers.length; i++) {
      _controllers[i].text = values[i];
    }
    setState(() => _saved = texts);
  }

  bool get _dirty {
    if (_saved == null) return false;
    final values = _values(_saved!);
    return [for (var i = 0; i < _controllers.length; i++) i].any((i) => _controllers[i].text.trim() != values[i]);
  }

  TextEditingController get _current => _controllers[_tab];
  String get _currentDefault => _defaults[_tab];

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final store = Services.instance.aiPrompts;
      await store.save(AiPromptTexts(
        vehicle: _controllers[0].text,
        realEstate: _controllers[1].text,
        generic: _controllers[2].text,
      ));
      final texts = await store.load();
      if (!mounted) return;
      // Boş bırakılan metin varsayılana döner; alanlar kaydedilen hali göstersin.
      final values = _values(texts);
      for (var i = 0; i < _controllers.length; i++) {
        if (_controllers[i].text.trim() != values[i]) _controllers[i].text = values[i];
      }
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
                  SegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < _labels.length; i++) ButtonSegment(value: i, label: Text(_labels[i])),
                    ],
                    selected: {_tab},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: ValueKey(_tab),
                    controller: _current,
                    minLines: 12,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    style: theme.textTheme.bodyMedium,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      alignLabelWithHint: true,
                      labelText: '${_labels[_tab]} ilanları için sorular',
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

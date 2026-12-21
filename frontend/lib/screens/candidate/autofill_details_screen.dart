import 'package:flutter/material.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AutofillDetailsScreen extends ConsumerStatefulWidget {
  const AutofillDetailsScreen({required this.userId, super.key});

  final String userId;

  @override
  ConsumerState<AutofillDetailsScreen> createState() =>
      _AutofillDetailsScreenState();
}

class _AutofillDetailsScreenState extends ConsumerState<AutofillDetailsScreen> {
  final _text = TextEditingController();
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final saved = await ref
          .read(userProvider.notifier)
          .getAutofillDetails(widget.userId);
      if (!mounted) return;
      _text.text = saved;
      setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(userProvider.notifier)
          .saveAutofillDetails(widget.userId, _text.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _text.text.trim().isEmpty
                ? 'Autofill information removed'
                : 'Saved for the next autofill run',
          ),
        ),
      );
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Autofill information'),
        actions: [
          TextButton(
            onPressed: _loading || _saving ? null : _save,
            child: Text(_saving ? 'Saving...' : 'Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              _failed
                  ? Center(
                    child: TextButton(
                      onPressed: () {
                        setState(() => _failed = false);
                        _load();
                      },
                      child: const Text(
                        'Could not load details. Tap to retry.',
                      ),
                    ),
                  )
                  : _loading
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Gemini receives these notes during autofill and uses them for details missing from your resume. Avoid passwords, ID numbers and financial information.',
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _saving ? null : _text.clear,
                          child: const Text('Clear text'),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _text,
                          readOnly: _saving,
                          keyboardType: TextInputType.multiline,
                          textAlignVertical: TextAlignVertical.top,
                          expands: true,
                          minLines: null,
                          maxLines: null,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            labelText: 'Additional details (optional)',
                            alignLabelWithHint: true,
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                            hintText:
                                'Add your availability, preferred locations, portfolio links or other application details.',
                          ),
                        ),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }
}

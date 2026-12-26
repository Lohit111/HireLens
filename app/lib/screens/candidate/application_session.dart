import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/models/external_job.dart';
import 'package:hirelens/providers/external_jobs_provider.dart';
import 'package:hirelens/services/network_client.dart';

class ApplicationSession extends ConsumerStatefulWidget {
  const ApplicationSession({
    super.key,
    required this.job,
    required this.application,
  });
  final ExternalJob job;
  final JobApplication application;

  @override
  ConsumerState<ApplicationSession> createState() => _ApplicationSessionState();
}

class _ApplicationSessionState extends ConsumerState<ApplicationSession> {
  late final api = ref.read(externalJobsProvider);
  final input = TextEditingController();
  Timer? timer;
  String status = 'started';
  String message = 'Preparing your application';
  String? error;
  Map<String, dynamic>? prompt;
  List history = [];
  bool busy = false;
  bool get finished => const {
    'submitted',
    'failed',
    'unconfirmed',
    'cancelled',
    'expired',
  }.contains(status);

  @override
  void initState() {
    super.initState();
    _send('poll');
  }

  Future<Map<String, dynamic>> _request(String action, [String? answer]) =>
      api.interact(
        widget.job.id,
        widget.application.token,
        action,
        key: prompt?['key'],
        answer: answer,
      );

  @override
  void dispose() {
    timer?.cancel();
    if (!finished && status != 'submitting') {
      unawaited(_request('cancel').then<void>((_) {}, onError: (_) {}));
    }
    input.dispose();
    super.dispose();
  }

  Future<void> _send(String action, [String? answer]) async {
    if (busy) return;
    timer?.cancel();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await _request(
        action,
        answer,
      ).timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() {
        final next = data['prompt'] as Map<String, dynamic>?;
        if (next?['key'] != prompt?['key']) {
          input.text = next?['draft'] ?? '';
        }
        prompt = next;
        history = data['history'] ?? history;
        status = data['status'];
        message =
            data['message'] ??
            (status == 'cancelled'
                ? 'Application stopped.'
                : 'Continuing your application');
      });
      if (!finished && prompt == null) {
        timer = Timer(const Duration(milliseconds: 1000), () => _send('poll'));
      }
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              error =
                  e is ApiException
                      ? e.message
                      : 'Connection interrupted. Check progress before continuing.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _question(Map<String, dynamic> q) {
    final kind = q['kind'];
    final secret = kind == 'secret';
    final review = kind == 'review';
    final options = List<String>.from(q['options'] ?? []);
    final theme = Theme.of(context);
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              q['host'],
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(q['label'], style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (kind == 'site')
              const Text(
                'Only allow a site you trust. The agent may enter your details and upload your resume. Gemini receives your profile, resume text, form screenshots and non-private answers.',
              ),
            if (secret)
              const Text(
                'Sent to the sign-in form through the backend. Excluded from saved notes and conversation history.',
              ),
            if (q['correction'] == true)
              const Text('The site rejected this value. Please correct it.'),
            if (q['remember'] == true)
              const Text(
                'Your confirmed answer will update your voluntary information. Do not enter passwords or ID numbers.',
              ),
            if (review && q['image'] != null)
              SizedBox(
                height: 340,
                child: InteractiveViewer(
                  maxScale: 10,
                  child: Image.memory(
                    base64Decode(q['image']),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            if (options.length > 1)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: options.contains(input.text) ? input.text : null,
                hint: const Text('Choose an answer'),
                items:
                    options
                        .toSet()
                        .map((o) => DropdownMenuItem(value: o, child: Text(o)))
                        .toList(),
                onChanged: busy ? null : (v) => input.text = v ?? '',
              )
            else if (options.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  controller: input,
                  enabled: !busy,
                  obscureText: secret,
                  enableSuggestions: !secret,
                  autocorrect: !secret,
                  minLines: secret ? 1 : 2,
                  maxLines: secret ? 1 : 8,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText:
                        kind == 'verify'
                            ? 'Review and edit draft'
                            : 'Your answer',
                  ),
                ),
              ),
            if (q['required'] == false)
              TextButton(
                onPressed: busy ? null : () => _send('skip'),
                child: const Text('Skip optional field'),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed:
                  busy
                      ? null
                      : () {
                        final value =
                            options.length == 1 ? options.first : input.text;
                        if (value.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Enter an answer first.'),
                            ),
                          );
                          return;
                        }
                        _send('answer', value);
                      },
              child: Text(
                options.length == 1
                    ? options.first
                    : kind == 'verify'
                    ? 'Confirm answer'
                    : 'Continue',
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Application assistant')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(widget.job.title, style: theme.textTheme.headlineSmall),
          if (widget.job.subtitle.isNotEmpty) Text(widget.job.subtitle),
          const SizedBox(height: 20),
          Text('Application $status', style: theme.textTheme.titleMedium),
          Text(message),
          const SizedBox(height: 12),
          if (error != null) ...[
            Text(error!, style: TextStyle(color: theme.colorScheme.error)),
            TextButton(
              onPressed: busy ? null : () => _send('poll'),
              child: const Text('Check progress'),
            ),
          ] else if (prompt != null)
            KeyedSubtree(
              key: ValueKey(prompt!['key']),
              child: _question(prompt!),
            )
          else if (!finished)
            const LinearProgressIndicator(),
          if (history.isNotEmpty)
            ExpansionTile(
              key: ValueKey(prompt?['kind'] == 'review'),
              initiallyExpanded: prompt?['kind'] == 'review',
              title: Text('Answers (${history.length})'),
              children: [
                for (final item in history)
                  ListTile(
                    title: Text(item['label']),
                    subtitle: Text(item['value']),
                  ),
              ],
            ),
          if (!finished && status != 'submitting')
            TextButton(
              onPressed: busy ? null : () => _send('cancel'),
              child: const Text('Stop application'),
            ),
          const SizedBox(height: 16),
          Text('Application ID', style: theme.textTheme.labelLarge),
          SelectableText(widget.application.id),
        ],
      ),
    );
  }
}

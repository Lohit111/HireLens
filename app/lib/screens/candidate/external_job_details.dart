import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/external_jobs_provider.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/services/network_client.dart';
import 'application_session.dart';
import 'package:hirelens/models/external_job.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

class ExternalJobDetails extends StatelessWidget {
  const ExternalJobDetails({
    super.key,
    required this.job,
    required this.launch,
  });

  final ExternalJob job;
  final Future<bool> Function(Uri, {required LaunchMode mode}) launch;

  Future<void> _openLink(BuildContext context) async {
    final uri = Uri.tryParse(job.link);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      _showError(context, 'Invalid application link.');
      return;
    }
    try {
      if (await launch(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // A missing browser can also surface as a platform exception.
    }
    if (context.mounted) {
      _showError(
        context,
        'Could not open the link. Check your browser settings.',
      );
    }
  }

  void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Job details')),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ApplyButton(job: job),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _openLink(context),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Apply on external site'),
            ),
          ],
        ),
      ),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(job.title, style: theme.textTheme.headlineSmall),
            if (job.subtitle.isNotEmpty)
              Text(
                job.subtitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            const SizedBox(height: 8),
            if (job.postedOn != null)
              Text(
                'Posted ${DateFormat.yMMMd().format(job.postedOn!.toLocal())}',
              ),
            const SizedBox(height: 24),
            Text('Description', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              job.description.isEmpty
                  ? 'See the original posting for the description.'
                  : job.description,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
            const Divider(height: 36),
            for (final entry in job.details)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.key[0].toUpperCase()}${entry.key.substring(1)}',
                      style: theme.textTheme.labelLarge,
                    ),
                    Text(entry.value, style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
            Text('Application site', style: theme.textTheme.labelLarge),
            Text(job.host),
          ],
        ),
      ),
    );
  }
}

class _ApplyButton extends ConsumerStatefulWidget {
  const _ApplyButton({required this.job});
  final ExternalJob job;

  @override
  ConsumerState<_ApplyButton> createState() => _ApplyButtonState();
}

class _ApplyButtonState extends ConsumerState<_ApplyButton> {
  bool _starting = false;

  Future<void> _start() async {
    final user = ref.read(userProvider).currentUser;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (user == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Sign in to apply.')),
      );
      return;
    }
    setState(() => _starting = true);
    try {
      final application = await ref
          .read(externalJobsProvider)
          .startApplication(widget.job.id, user.id);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder:
              (_) =>
                  ApplicationSession(job: widget.job, application: application),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException
                ? error.message
                : 'Could not start your application. Try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: _starting ? null : _start,
    icon: const Icon(Icons.auto_awesome_outlined),
    label: Text(
      _starting ? 'Starting application...' : 'Apply using in-app agent',
    ),
  );
}

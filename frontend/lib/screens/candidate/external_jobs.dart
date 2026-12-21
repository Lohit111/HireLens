import 'package:flutter/material.dart';
import 'package:hirelens/providers/external_jobs_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

class ExternalJobs extends ConsumerStatefulWidget {
  const ExternalJobs({super.key, this.launch = launchUrl});

  final Future<bool> Function(Uri, {required LaunchMode mode}) launch;

  @override
  ConsumerState<ExternalJobs> createState() => _ExternalJobsState();
}

class _ExternalJobsState extends ConsumerState<ExternalJobs> {
  Future<void> _openLink(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      _showError('Invalid application link.');
      return;
    }
    try {
      if (await widget.launch(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // A missing browser can also surface as a platform exception.
    }
    if (mounted) {
      _showError('Could not open the link. Check your browser settings.');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  late Future<List<String>> _links =
      ref.read(externalJobsProvider).fetchExternalJobs();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<String>>(
    future: _links,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final links = snapshot.data ?? const <String>[];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Explore',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Refresh applications',
                icon: const Icon(Icons.refresh),
                onPressed:
                    loading
                        ? null
                        : () => setState(() {
                          _links =
                              ref
                                  .read(externalJobsProvider)
                                  .fetchExternalJobs();
                        }),
              ),
            ],
          ),
          if (loading)
            const LinearProgressIndicator()
          else if (snapshot.hasError)
            const Text('Could not load application links.')
          else if (links.isEmpty)
            const Text('No external applications yet.'),
          for (final link in links)
            ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: () => _openLink(link),
              trailing: const Icon(
                Icons.open_in_new,
                semanticLabel: 'Open link',
              ),
              title: Text(
                link,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
        ],
      );
    },
  );
}

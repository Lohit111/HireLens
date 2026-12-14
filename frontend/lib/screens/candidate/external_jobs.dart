import 'package:flutter/material.dart';
import 'package:hirelens/providers/external_jobs_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class ExternalJobs extends StatefulWidget {
  const ExternalJobs({super.key, this.launch = launchUrl});

  final Future<bool> Function(Uri, {required LaunchMode mode}) launch;

  @override
  State<ExternalJobs> createState() => _ExternalJobsState();
}

class _ExternalJobsState extends State<ExternalJobs> {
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ExternalJobsProvider>().fetchLinks();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExternalJobsProvider>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'External jobs',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Refresh applications',
              icon: const Icon(Icons.refresh),
              onPressed: provider.isLoading ? null : provider.fetchLinks,
            ),
          ],
        ),
        if (provider.isLoading)
          const LinearProgressIndicator()
        else if (provider.error != null)
          Text(provider.error!)
        else if (provider.links.isEmpty)
          const Text('No external applications yet.'),
        for (final link in provider.links)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => _openLink(link),
            trailing: const Icon(Icons.open_in_new, semanticLabel: 'Open link'),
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
  }
}

import 'package:hirelens/models/external_job.dart';
import 'external_job_details.dart';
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
  late Future<List<ExternalJob>> _jobs =
      ref.read(externalJobsProvider).fetchExternalJobs();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ExternalJob>>(
    future: _jobs,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final jobs = snapshot.data ?? const <ExternalJob>[];
      final theme = Theme.of(context);
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Explore', style: theme.textTheme.headlineSmall),
                ),
                IconButton(
                  tooltip: 'Refresh applications',
                  icon: const Icon(Icons.refresh),
                  onPressed:
                      loading
                          ? null
                          : () => setState(() {
                            _jobs =
                                ref
                                    .read(externalJobsProvider)
                                    .fetchExternalJobs();
                          }),
                ),
              ],
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          if (snapshot.hasError)
            const Text('Could not load jobs. Refresh to try again.')
          else if (!loading && jobs.isEmpty)
            const Text('No external jobs yet.')
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                itemCount: jobs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final job = jobs[index];
                  return Card.outlined(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap:
                          () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder:
                                  (_) => ExternalJobDetails(
                                    job: job,
                                    launch: widget.launch,
                                  ),
                            ),
                          ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    job.title,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                            if (job.subtitle.isNotEmpty)
                              Text(
                                job.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            const SizedBox(height: 8),
                            Text(
                              job.description.isEmpty
                                  ? 'View job details'
                                  : job.description,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      );
    },
  );
}

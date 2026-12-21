import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/job_provider.dart';

class EmployerJobsScreen extends ConsumerWidget {
  final String employerId;

  const EmployerJobsScreen({required this.employerId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobData = ref.watch(jobProvider);

    if (jobData.employerJobs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.work_outline, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'No jobs created yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Create a job from the Dashboard tab',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: jobData.employerJobs.length,
      itemBuilder: (context, index) {
        final job = jobData.employerJobs[index];
        final interviewCount = jobData.candidateCountByJob[job.id] ?? 0;
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 0),
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            title: Text(
              job.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    job.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Chip(
                        label: Text(job.isActive ? 'Active' : 'Inactive'),
                        backgroundColor:
                            job.isActive
                                ? Colors.green.shade100
                                : Colors.grey.shade200,
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text('Interviews: $interviewCount'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            trailing: const Icon(Icons.arrow_forward),
            onTap: () {
              _showJobDetails(context, job);
            },
          ),
        );
      },
    );
  }

  void _showJobDetails(BuildContext context, dynamic job) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder:
          (context) => Container(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.title,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Chip(
                            label: Text(job.isActive ? 'Active' : 'Inactive'),
                            backgroundColor:
                                job.isActive
                                    ? Colors.green.shade100
                                    : Colors.grey.shade200,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Job ID', style: Theme.of(context).textTheme.labelSmall),
                Text(job.id, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 16),
                Text(
                  'Description',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(job.description),
                const SizedBox(height: 16),
                if (job.rubric != null && (job.rubric as Map).isNotEmpty) ...[
                  Text(
                    'Requirements',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ...(job.rubric as Map<String, dynamic>).entries.map((e) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• ${e.key}: ${e.value}'),
                    );
                  }),
                  const SizedBox(height: 16),
                ],
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Edit job: ${job.title}')),
                          );
                        },
                        icon: const Icon(Icons.edit),
                        label: const Text('Edit'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                job.isActive
                                    ? 'Deactivated: ${job.title}'
                                    : 'Activated: ${job.title}',
                              ),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              job.isActive ? Colors.red : Colors.green,
                        ),
                        icon: Icon(
                          job.isActive ? Icons.block : Icons.check_circle,
                        ),
                        label: Text(job.isActive ? 'Deactivate' : 'Activate'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
    );
  }
}

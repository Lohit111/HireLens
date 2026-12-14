import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/screens/employer/job_details_screen.dart';

class EmployerJobsScreen extends StatelessWidget {
  final String employerId;

  const EmployerJobsScreen({
    required this.employerId,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final jobProvider = context.watch<JobProvider>();

    if (jobProvider.employerJobs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.work_outline,
              size: 64,
              color: Colors.grey[300],
            ),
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
      itemCount: jobProvider.employerJobs.length,
      itemBuilder: (context, index) {
        final job = jobProvider.employerJobs[index];
        final interviewCount = jobProvider.candidateCountByJob[job.id] ?? 0;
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
                        backgroundColor: job.isActive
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

  void _showJobDetails(BuildContext context, Job job) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => Container(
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
                        backgroundColor: job.isActive
                            ? Colors.green.shade100
                            : Colors.grey.shade200,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Job ID',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            Text(
              job.id,
              style: Theme.of(context).textTheme.bodySmall,
            ),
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
              }).toList(),
              const SizedBox(height: 16),
            ],
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => JobDetailsScreen(
                            job: job,
                            initialEditMode: true,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.edit),
                    label: const Text('Edit'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      try {
                        await context.read<JobProvider>().setJobStatus(
                              jobId: job.id,
                              isActive: !job.isActive,
                            );
                        if (context.mounted) {
                          await context
                              .read<JobProvider>()
                              .fetchEmployerJobs(employerId);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                job.isActive
                                    ? 'Deactivated: ${job.title}'
                                    : 'Activated: ${job.title}',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: $e')),
                          );
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: job.isActive ? Colors.red : Colors.green,
                    ),
                    icon: Icon(
                      job.isActive ? Icons.block : Icons.check_circle,
                    ),
                    label: Text(job.isActive ? 'Deactivate' : 'Activate'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => JobDetailsScreen(job: job),
                    ),
                  );
                },
                icon: const Icon(Icons.leaderboard),
                label: const Text('View Rankings & Compare Candidates'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

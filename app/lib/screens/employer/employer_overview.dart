import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/models/job.dart';
import 'package:hirelens/providers/job_provider.dart';
import 'package:hirelens/providers/interview_provider.dart';

typedef EmployerOverview =
    ({List<Job> jobs, Map<String, int> interviewsByJob});

Future<EmployerOverview> loadEmployerOverview(
  WidgetRef ref,
  String employerId,
) async {
  final interviews = ref.read(interviewProvider);
  final jobs = await ref.read(jobProvider).fetchEmployerJobs(employerId);
  final counts = <String, int>{};
  for (final job in jobs) {
    final attempts = await interviews.fetchJobResults(job.id, employerId);
    counts[job.id] = attempts.length;
  }
  return (jobs: jobs, interviewsByJob: counts);
}

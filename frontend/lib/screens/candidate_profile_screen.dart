import 'package:flutter/material.dart';

class CandidateProfileScreen extends StatefulWidget {
  final String candidateId;
  final String candidateName;
  final String candidateEmail;
  final String? resumePath;

  const CandidateProfileScreen({
    super.key,
    required this.candidateId,
    required this.candidateName,
    required this.candidateEmail,
    this.resumePath,
  });

  @override
  State<CandidateProfileScreen> createState() => _CandidateProfileScreenState();
}

class _CandidateProfileScreenState extends State<CandidateProfileScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Candidate Profile'),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile Header
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Name
                      Text(
                        'Name',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4.0),
                      Text(
                        widget.candidateName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16.0),
                      // Email
                      Text(
                        'Email',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4.0),
                      Text(
                        widget.candidateEmail,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16.0),
                      // Candidate ID
                      Text(
                        'Candidate ID',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4.0),
                      Text(
                        widget.candidateId,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(fontFamily: 'Courier'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16.0),
              // Resume Section
              if (widget.resumePath != null &&
                  widget.resumePath!.isNotEmpty) ...[
                Text(
                  'Resume',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8.0),
                Card(
                  color: Colors.blue[50],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Resume Available',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 4.0),
                              Text(
                                widget.resumePath!,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: Colors.grey[600]),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.download),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content:
                                    Text('Resume download not yet implemented'),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ] else
                Card(
                  color: Colors.orange[50],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(Icons.info, color: Colors.orange[700]),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Text(
                            'No resume available for this candidate',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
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

class Job {
  final String id;
  final String employerId;
  final String title;
  final String description;
  final Map<String, dynamic> rubric;
  final bool isActive;
  final DateTime createdAt;

  Job({
    required this.id,
    required this.employerId,
    required this.title,
    required this.description,
    required this.rubric,
    required this.isActive,
    required this.createdAt,
  });

  factory Job.fromJson(Map<String, dynamic> json) {
    return Job(
      id: json['id'],
      employerId: json['employer_id'],
      title: json['title'],
      description: json['description'],
      rubric: json['rubric'] as Map<String, dynamic>,
      isActive: json['is_active'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'employer_id': employerId,
        'title': title,
        'description': description,
        'rubric': rubric,
        'is_active': isActive,
        'created_at': createdAt.toIso8601String(),
      };
}

class Interview {
  final String id;
  final String candidateId;
  final String? candidateName;
  final String? candidateEmail;
  final String jobId;
  final List<Map<String, dynamic>> conversation;
  final Map<String, dynamic>? evaluation;
  final double? score;
  final String status;
  final DateTime createdAt;

  Interview({
    required this.id,
    required this.candidateId,
    this.candidateName,
    this.candidateEmail,
    required this.jobId,
    required this.conversation,
    this.evaluation,
    this.score,
    required this.status,
    required this.createdAt,
  });

  factory Interview.fromJson(Map<String, dynamic> json) {
    return Interview(
      id: json['id'],
      candidateId: json['candidate_id'],
      candidateName: json['candidate_name'],
      candidateEmail: json['candidate_email'],
      jobId: json['job_id'],
      conversation: List<Map<String, dynamic>>.from(json['conversation'] ?? []),
      evaluation: json['evaluation'],
      score: (json['score'] != null) ? (json['score'] as num).toDouble() : null,
      status: json['status'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'candidate_id': candidateId,
        'candidate_name': candidateName,
        'candidate_email': candidateEmail,
        'job_id': jobId,
        'conversation': conversation,
        'evaluation': evaluation,
        'score': score,
        'status': status,
        'created_at': createdAt.toIso8601String(),
      };

  String get displayName {
    if (candidateName != null && candidateName!.trim().isNotEmpty) {
      return candidateName!.trim();
    }
    final shortId = candidateId.length > 8 ? candidateId.substring(0, 8) : candidateId;
    return 'Candidate $shortId';
  }

  double? scoreForCriterion(String criterionName) {
    final scores = evaluation?['scores'];
    if (scores is! Map) return null;
    final target = criterionName.trim().toLowerCase();
    for (final entry in scores.entries) {
      if (entry.key.toString().trim().toLowerCase() == target && entry.value is num) {
        return (entry.value as num).toDouble();
      }
    }
    return null;
  }

  bool get isStarted => status == 'started';
  bool get isProcessing => status == 'processing';
  bool get isProcessed => status == 'processed';
}

class Question {
  final int questionNumber;
  final String question;
  final String topic;
  final String difficulty;
  final String? reasoning;
  final String? feedback;
  final List<String> topicsCovered;

  Question({
    required this.questionNumber,
    required this.question,
    required this.topic,
    required this.difficulty,
    this.reasoning,
    this.feedback,
    this.topicsCovered = const [],
  });

  factory Question.fromJson(Map<String, dynamic> json) {
    return Question(
      questionNumber: json['question_number'],
      question: json['question'],
      topic: json['topic'],
      difficulty: json['difficulty'],
      reasoning: json['reasoning'],
      feedback: json['feedback'],
      topicsCovered: List<String>.from(json['topics_covered'] ?? []),
    );
  }
}

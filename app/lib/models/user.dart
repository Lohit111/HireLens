class User {
  final String id;
  final String name;
  final String email;
  final String role;
  final String? resume;
  final String? fcmToken;
  final DateTime createdAt;

  User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.resume,
    this.fcmToken,
    required this.createdAt,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      name: json['name'],
      email: json['email'],
      role: json['role'],
      resume: json['resume'],
      fcmToken: json['fcm_token'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'resume': resume,
        'fcm_token': fcmToken,
        'created_at': createdAt.toIso8601String(),
      };
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.role,
    this.name,
    this.image,
    this.language = 'en',
  });

  final String id;
  final String email;
  final String role;
  final String? name;
  final String? image;
  final String language;

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    final preferences = json['preferences'];
    return AdminUser(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      name: json['name']?.toString(),
      image: json['image']?.toString(),
      language: preferences is Map
          ? (preferences['language'] ?? 'en').toString()
          : 'en',
    );
  }
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.role,
    this.name,
    this.image,
  });

  final String id;
  final String email;
  final String role;
  final String? name;
  final String? image;

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    return AdminUser(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      name: json['name']?.toString(),
      image: json['image']?.toString(),
    );
  }
}

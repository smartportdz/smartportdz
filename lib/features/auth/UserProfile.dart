class UserProfile {
  final String id;
  final String email;
  final String fullName;
  final String role;
  final bool isActive;

  UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.isActive,
  });

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    return UserProfile(
      id: map['id'],
      email: map['email'] ?? '',
      fullName: map['full_name'] ?? '',
      role: map['role'] ?? 'user',
      isActive: map['is_active'] ?? true,
    );
  }


  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'role': role,
      'is_active': isActive,
    };
  }

  UserProfile copyWith({
    String? id,
    String? fullName,
    String? role,
    String? email,
    bool? isActive,
  }) {
    return UserProfile(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      email: email ?? this.email,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  String toString() {
    return 'User(id: $id, fullName: $fullName, role: $role, email: $email, isActive: $isActive)';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
          other is UserProfile &&
              runtimeType == other.runtimeType &&
              id == other.id &&
              fullName == other.fullName &&
              role == other.role &&
              email == other.email &&
              isActive == other.isActive;

  @override
  int get hashCode =>
      id.hashCode ^
      fullName.hashCode ^
      role.hashCode ^
      email.hashCode ^
      isActive.hashCode;

}
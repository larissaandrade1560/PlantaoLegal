class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.status,
    required this.employeeId,
  });

  final String uid;
  final String name;
  final String email;
  final String role;
  final String status;
  final String? employeeId;

  bool get isRh => role == 'rh' && status == 'active';

  bool get isPersonal =>
      role == 'pessoal' &&
      status == 'active' &&
      employeeId != null &&
      employeeId!.isNotEmpty;

  bool get isReady => isRh || isPersonal;

  factory UserProfile.fromMap(String uid, Map<String, dynamic> map) {
    final role = map['role'] as String? ?? 'pessoal';
    final status = map['status'] as String? ?? 'pending';
    if (role != 'rh' && role != 'pessoal') {
      throw FormatException('Perfil com função desconhecida: $role');
    }
    if (status != 'active' && status != 'pending' && status != 'disabled') {
      throw FormatException('Perfil com status desconhecido: $status');
    }

    return UserProfile(
      uid: uid,
      name: map['nome'] as String? ?? '',
      email: map['email'] as String? ?? '',
      role: role,
      status: status,
      employeeId: map['employeeId'] as String?,
    );
  }
}

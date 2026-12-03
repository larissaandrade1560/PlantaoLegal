const defaultAdminEmail = 'adm@gmail.com';

bool isDefaultAdminEmail(String email) =>
    email.trim().toLowerCase() == defaultAdminEmail;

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

  bool get isDisabled => status == 'disabled';

  bool get isAdmin =>
      !isDisabled && (role == 'adm' || isDefaultAdminEmail(email));

  bool get isRh => !isAdmin && role == 'rh' && status == 'active';

  /// Contas pessoais não desativadas têm acesso imediato sem aguardar aprovação manual.
  bool get isPersonal => !isAdmin && role == 'pessoal' && !isDisabled;

  bool get isReady => isAdmin || isRh || isPersonal;

  String get hospitalName =>
      name.trim().isNotEmpty ? name.trim() : 'Hospital Principal';

  String get effectiveEmployeeId =>
      (employeeId != null && employeeId!.trim().isNotEmpty)
      ? employeeId!.trim()
      : uid;

  UserProfile copyWith({
    String? uid,
    String? name,
    String? email,
    String? role,
    String? status,
    String? employeeId,
    bool clearEmployeeId = false,
  }) {
    return UserProfile(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      status: status ?? this.status,
      employeeId: clearEmployeeId ? null : (employeeId ?? this.employeeId),
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'nome': name,
        'email': email,
        'role': role,
        'status': status,
        'employeeId': employeeId,
      };

  factory UserProfile.fromMap(String uid, Map<String, dynamic> map) {
    final email = (map['email'] as String? ?? '').trim();
    final rawRole = map['role'] as String? ?? 'pessoal';
    final rawStatus = map['status'] as String? ?? 'active';
    if (rawRole != 'adm' && rawRole != 'rh' && rawRole != 'pessoal') {
      throw FormatException('Perfil com função desconhecida: $rawRole');
    }
    if (rawStatus != 'active' &&
        rawStatus != 'pending' &&
        rawStatus != 'disabled') {
      throw FormatException('Perfil com status desconhecido: $rawStatus');
    }

    final resolvedRole = isDefaultAdminEmail(email) ? 'adm' : rawRole;
    final resolvedStatus = isDefaultAdminEmail(email) ? 'active' : rawStatus;

    return UserProfile(
      uid: uid,
      name: map['nome'] as String? ?? '',
      email: email,
      role: resolvedRole,
      status: resolvedStatus,
      employeeId: resolvedRole == 'pessoal' ? map['employeeId'] as String? : null,
    );
  }
}

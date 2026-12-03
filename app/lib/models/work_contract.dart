class WorkContract {
  const WorkContract({
    required this.id,
    required this.employeeId,
    required this.institution,
    required this.role,
    this.hospitalId,
    this.dailyHours = 12,
    this.weeklyLimitHours = 36,
    this.remuneration,
    this.active = true,
  });

  final String id;
  final String employeeId;
  final String institution;
  final String role;
  final String? hospitalId;
  final double dailyHours;
  final double weeklyLimitHours;
  final double? remuneration;
  final bool active;

  bool get isOfficialHospital =>
      hospitalId != null && hospitalId!.trim().isNotEmpty;

  bool matchesHospital({
    required String hospitalId,
    required String hospitalName,
  }) {
    if (this.hospitalId != null && this.hospitalId!.trim().isNotEmpty) {
      return this.hospitalId!.trim() == hospitalId.trim();
    }
    final normalizedName = hospitalName.trim().toLowerCase();
    if (normalizedName.isEmpty) return false;
    return institution.trim().toLowerCase() == normalizedName;
  }

  WorkContract copyWith({
    String? id,
    String? employeeId,
    String? institution,
    String? role,
    String? hospitalId,
    bool clearHospitalId = false,
    double? dailyHours,
    double? weeklyLimitHours,
    double? remuneration,
    bool clearRemuneration = false,
    bool? active,
  }) {
    return WorkContract(
      id: id ?? this.id,
      employeeId: employeeId ?? this.employeeId,
      institution: institution ?? this.institution,
      role: role ?? this.role,
      hospitalId: clearHospitalId ? null : (hospitalId ?? this.hospitalId),
      dailyHours: dailyHours ?? this.dailyHours,
      weeklyLimitHours: weeklyLimitHours ?? this.weeklyLimitHours,
      remuneration: clearRemuneration
          ? null
          : (remuneration ?? this.remuneration),
      active: active ?? this.active,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'employeeId': employeeId,
        'institution': institution,
        'role': role,
        'hospitalId': hospitalId,
        'dailyHours': dailyHours,
        'weeklyLimitHours': weeklyLimitHours,
        'remuneration': remuneration,
        'active': active,
      };

  factory WorkContract.fromMap(Map<String, dynamic> map) => WorkContract(
        id: map['id'] as String,
        employeeId: map['employeeId'] as String,
        institution: map['institution'] as String? ?? 'Hospital Principal',
        role: map['role'] as String? ?? 'Plantonista',
        hospitalId: map['hospitalId'] as String?,
        dailyHours: (map['dailyHours'] as num?)?.toDouble() ?? 12,
        weeklyLimitHours: (map['weeklyLimitHours'] as num?)?.toDouble() ?? 36,
        remuneration: (map['remuneration'] as num?)?.toDouble(),
        active: map['active'] as bool? ?? true,
      );
}

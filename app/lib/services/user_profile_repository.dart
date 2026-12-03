import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import 'contract_repository.dart';
import 'employee_repository.dart';
import 'hospital_directory_repository.dart';

class UserProfileRepository {
  const UserProfileRepository(
    this._firestore, {
    this.hospitalDirectory = const HospitalDirectoryRepository(),
    this.employeeRepository = const EmployeeRepository(),
    this.contractRepository = const ContractRepository(),
  });

  final FirebaseFirestore? _firestore;
  final HospitalDirectoryRepository hospitalDirectory;
  final EmployeeRepository employeeRepository;
  final ContractRepository contractRepository;

  static const _localProfilesKey = 'plantao_legal_user_profiles_local';
  static const _hiddenUidsKey = 'plantao_legal_hidden_profile_uids';

  Future<UserProfile> loadOrCreate(User user) async {
    final userEmail = (user.email ?? '').trim();
    final defaultRole = isDefaultAdminEmail(userEmail) ? 'adm' : 'pessoal';
    final defaultStatus = isDefaultAdminEmail(userEmail) ? 'active' : 'pending';
    UserProfile? remoteProfile;

    final database = _firestore;
    if (database != null) {
      try {
        final reference = database.collection('usuarios').doc(user.uid);
        var snapshot = await reference.get();
        if (!snapshot.exists) {
          await reference.set({
            'uid': user.uid,
            'nome': user.displayName ?? '',
            'email': userEmail,
            'role': 'pessoal',
            'status': 'pending',
            'employeeId': null,
            'createdAt': FieldValue.serverTimestamp(),
          });
          snapshot = await reference.get();
        }
        final data = snapshot.data();
        if (data != null) {
          remoteProfile = UserProfile.fromMap(user.uid, data);
        }
      } on FirebaseException {
        // Mantém operação offline-first local se Firestore não autorizar ou estiver sem rede.
      }
    }

    final localRecords = await _loadLocalRecords();
    final localEntry = _findLocalEntry(
      localRecords,
      uid: user.uid,
      email: userEmail,
    );

    UserProfile resolved;
    if (localEntry != null && localEntry['localOverride'] == true) {
      resolved = UserProfile.fromMap(user.uid, {
        ...localEntry,
        'email': userEmail.isNotEmpty
            ? userEmail
            : (localEntry['email'] as String? ?? ''),
      });
    } else if (remoteProfile != null) {
      resolved = remoteProfile;
    } else if (localEntry != null) {
      resolved = UserProfile.fromMap(user.uid, localEntry);
    } else {
      resolved = UserProfile(
        uid: user.uid,
        name: (user.displayName ?? '').trim(),
        email: userEmail,
        role: defaultRole,
        status: defaultStatus,
        employeeId: null,
      );
    }

    await upsertLocalProfile(
      resolved,
      preserveOverride: localEntry?['localOverride'] == true,
    );
    return resolved;
  }

  Future<List<UserProfile>> loadAll() async {
    final hiddenUids = await _loadHiddenUids();
    final localRecords = await _loadLocalRecords();
    final mergedByUid = <String, Map<String, dynamic>>{};

    for (final entry in localRecords) {
      final uid = entry['uid'] as String? ?? '';
      if (uid.isNotEmpty && !hiddenUids.contains(uid)) {
        mergedByUid[uid] = Map<String, dynamic>.from(entry);
      }
    }

    final database = _firestore;
    if (database != null) {
      try {
        final snapshot = await database.collection('usuarios').get();
        for (final doc in snapshot.docs) {
          if (hiddenUids.contains(doc.id)) continue;
          final existing = mergedByUid[doc.id];
          if (existing != null && existing['localOverride'] == true) {
            // Preserva promoção/edição feita pelo ADM localmente enquanto o Firestore não sincronizar.
            continue;
          }
          final remote = UserProfile.fromMap(doc.id, doc.data());
          mergedByUid[doc.id] = {
            ...remote.toMap(),
            'localOverride': false,
          };
        }
      } on FirebaseException {
        // Fallback automático para o espelho local quando as regras da nuvem ainda não liberaram ADM.
      }
    }

    final profiles = mergedByUid.entries
        .map((entry) => UserProfile.fromMap(entry.key, entry.value))
        .toList()
      ..sort((a, b) {
        int rank(UserProfile p) {
          if (p.isAdmin) return 0;
          if (p.isRh) return 1;
          return 2;
        }

        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    await _saveLocalRecords(
      profiles
          .map(
            (profile) => {
              ...profile.toMap(),
              'localOverride':
                  mergedByUid[profile.uid]?['localOverride'] == true,
            },
          )
          .toList(),
    );
    await hospitalDirectory.syncFromProfiles(profiles);
    for (final profile in profiles) {
      if (profile.isRh || profile.isAdmin) {
        await employeeRepository.removeLocal(profile.uid);
        await contractRepository.deleteByEmployee(profile.uid);
      }
    }
    return profiles;
  }

  Future<void> upsertLocalProfile(
    UserProfile profile, {
    bool preserveOverride = false,
  }) async {
    final records = await _loadLocalRecords();
    final index = records.indexWhere((item) => item['uid'] == profile.uid);
    final payload = {
      ...profile.toMap(),
      'localOverride': preserveOverride,
    };
    if (index == -1) {
      records.add(payload);
    } else {
      records[index] = payload;
    }
    await _saveLocalRecords(records);
    final hiddenUids = await _loadHiddenUids();
    if (hiddenUids.remove(profile.uid)) {
      await _saveHiddenUids(hiddenUids);
    }

    if (profile.isRh && profile.name.trim().isNotEmpty) {
      await hospitalDirectory.upsert(
        HospitalAccount(
          id: profile.uid,
          name: profile.name.trim(),
          email: profile.email,
          active: true,
        ),
      );
      await employeeRepository.removeLocal(profile.uid);
      await contractRepository.deleteByEmployee(profile.uid);
    } else if (profile.isAdmin) {
      await hospitalDirectory.remove(profile.uid);
      await employeeRepository.removeLocal(profile.uid);
      await contractRepository.deleteByEmployee(profile.uid);
    } else if (!profile.isRh) {
      await hospitalDirectory.remove(profile.uid);
    }
  }

  /// Remove a conta das listas do aplicativo e do catálogo de hospitais.
  /// (Para liberar o e-mail no Firebase Authentication é necessário excluir no Firebase Console.)
  Future<void> removeProfileFromApp(String uid) async {
    final records = await _loadLocalRecords();
    records.removeWhere((item) => item['uid'] == uid);
    await _saveLocalRecords(records);

    final hiddenUids = await _loadHiddenUids()..add(uid);
    await _saveHiddenUids(hiddenUids);
    await hospitalDirectory.remove(uid);
    await employeeRepository.removeLocal(uid);
    await contractRepository.deleteByEmployee(uid);

    final database = _firestore;
    if (database != null) {
      try {
        await database.collection('usuarios').doc(uid).update({
          'role': 'pessoal',
          'status': 'disabled',
          'employeeId': null,
        });
      } on FirebaseException {
        // Mantém ocultação local mesmo se Firestore não autorizar atualização.
      }
    }
  }

  /// Atualiza perfil/acesso (e nome do hospital quando RH) localmente e tenta
  /// sincronizar no Firestore. Retorna `true` se sincronizou com a nuvem.
  Future<bool> updateAccess({
    required String uid,
    required String role,
    required String status,
    required String? employeeId,
    String? name,
    String? email,
  }) async {
    final records = await _loadLocalRecords();
    final index = records.indexWhere((item) => item['uid'] == uid);
    final previous = index == -1 ? const <String, dynamic>{} : records[index];
    final resolvedName = (name ?? previous['nome'] as String? ?? '').trim();
    final resolvedEmail = (email ?? previous['email'] as String? ?? '').trim();
    final resolvedEmployeeId = role == 'pessoal' ? employeeId : null;
    final resolvedStatus = role == 'rh' || role == 'adm' ? 'active' : status;

    final updatedProfile = UserProfile(
      uid: uid,
      name: resolvedName,
      email: resolvedEmail,
      role: role,
      status: resolvedStatus,
      employeeId: resolvedEmployeeId,
    );

    var syncedToCloud = false;
    final database = _firestore;
    if (database != null) {
      try {
        final cloudRole = role == 'adm' ? 'rh' : role;
        final cloudStatus = cloudRole == 'rh' ? 'active' : resolvedStatus;
        final cloudEmployeeId = cloudRole == 'pessoal' &&
                cloudStatus == 'active' &&
                (resolvedEmployeeId == null || resolvedEmployeeId.isEmpty)
            ? uid
            : (cloudRole == 'pessoal' ? resolvedEmployeeId : null);
        await database.collection('usuarios').doc(uid).update({
          'nome': resolvedName,
          'role': cloudRole,
          'status': cloudStatus,
          'employeeId': cloudEmployeeId,
        });
        syncedToCloud = true;
      } on FirebaseException {
        // Mantém atualização local garantida (localOverride = true) mesmo se Firestore recusar.
      }
    }

    await upsertLocalProfile(
      updatedProfile,
      preserveOverride: !syncedToCloud || role == 'adm',
    );
    return syncedToCloud;
  }

  Map<String, dynamic>? _findLocalEntry(
    List<Map<String, dynamic>> records, {
    required String uid,
    required String email,
  }) {
    for (final entry in records) {
      if (entry['uid'] == uid) return entry;
    }
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) return null;
    for (final entry in records) {
      if ((entry['email'] as String? ?? '').trim().toLowerCase() ==
          normalizedEmail) {
        return entry;
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> _loadLocalRecords() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_localProfilesKey);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((item) => Map<String, dynamic>.from(item as Map<String, dynamic>))
        .toList();
  }

  Future<Set<String>> _loadHiddenUids() async {
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getStringList(_hiddenUidsKey) ?? const []).toSet();
  }

  Future<void> _saveHiddenUids(Set<String> uids) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(_hiddenUidsKey, uids.toList());
  }

  Future<void> _saveLocalRecords(List<Map<String, dynamic>> records) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_localProfilesKey, jsonEncode(records));
  }
}

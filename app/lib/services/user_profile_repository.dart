import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import 'contract_repository.dart';
import 'employee_repository.dart';
import 'hospital_directory_repository.dart';

class ProfileSyncResult {
  const ProfileSyncResult({
    required this.profiles,
    required this.remoteUsuariosCount,
    required this.remoteFuncionariosCount,
    this.remoteError,
  });

  final List<UserProfile> profiles;
  final int remoteUsuariosCount;
  final int remoteFuncionariosCount;
  final String? remoteError;

  bool get hasRemoteError => remoteError != null && remoteError!.isNotEmpty;
}

class UserProfileRepository {
  const UserProfileRepository(
    this._firestore, {
    HospitalDirectoryRepository? hospitalDirectory,
    this.employeeRepository = const EmployeeRepository(),
    this.contractRepository = const ContractRepository(),
  }) : _customHospitalDirectory = hospitalDirectory;

  final FirebaseFirestore? _firestore;
  final HospitalDirectoryRepository? _customHospitalDirectory;
  final EmployeeRepository employeeRepository;
  final ContractRepository contractRepository;

  HospitalDirectoryRepository get hospitalDirectory =>
      _customHospitalDirectory ??
      HospitalDirectoryRepository(firestore: _firestore);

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
          remoteProfile = _parseProfileSafely(
            user.uid,
            data,
            fallbackEmail: userEmail,
          );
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
      resolved = _parseProfileSafely(
        user.uid,
        {
          ...localEntry,
          'email': userEmail.isNotEmpty
              ? userEmail
              : (localEntry['email'] as String? ?? ''),
        },
        fallbackEmail: userEmail,
      );
    } else if (remoteProfile != null) {
      resolved = remoteProfile;
    } else if (localEntry != null) {
      resolved = _parseProfileSafely(
        user.uid,
        localEntry,
        fallbackEmail: userEmail,
      );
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

  Future<List<UserProfile>> loadAll({bool forceServer = false}) async {
    final result = await syncFromFirebase(forceServer: forceServer);
    return result.profiles;
  }

  /// Puxa do Cloud Firestore todos os perfis cadastrados (coleção `usuarios`
  /// e também `hospitais/principal/funcionarios` como fonte complementar),
  /// mescla com o espelho local sem descartar alterações offline pendentes
  /// e retorna o diagnóstico completo da sincronização.
  Future<ProfileSyncResult> syncFromFirebase({bool forceServer = true}) async {
    final hiddenUids = await _loadHiddenUids();
    final localRecords = await _loadLocalRecords();
    final mergedByUid = <String, Map<String, dynamic>>{};

    for (final entry in localRecords) {
      final uid = entry['uid'] as String? ?? '';
      if (uid.isNotEmpty && !hiddenUids.contains(uid)) {
        mergedByUid[uid] = Map<String, dynamic>.from(entry);
      }
    }

    var remoteUsuariosCount = 0;
    var remoteFuncionariosCount = 0;
    final remoteErrors = <String>[];

    final database = _firestore;
    if (database != null) {
      // 1. Puxa todos os documentos da coleção `usuarios` no Firestore.
      try {
        QuerySnapshot<Map<String, dynamic>> snapshot;
        if (forceServer) {
          try {
            snapshot = await database
                .collection('usuarios')
                .get(const GetOptions(source: Source.server));
          } on FirebaseException catch (serverErr) {
            if (serverErr.code == 'unavailable') {
              snapshot = await database.collection('usuarios').get();
            } else {
              rethrow;
            }
          }
        } else {
          snapshot = await database.collection('usuarios').get();
        }
        remoteUsuariosCount = snapshot.docs.length;
        for (final doc in snapshot.docs) {
          if (hiddenUids.contains(doc.id)) continue;
          final existing = mergedByUid[doc.id];
          if (existing != null && existing['localOverride'] == true) {
            continue;
          }
          final remote = _parseProfileSafely(doc.id, doc.data());
          mergedByUid[doc.id] = {
            ...remote.toMap(),
            'localOverride': false,
          };
        }
      } on FirebaseException catch (error) {
        remoteErrors.add(
          'usuarios (${error.code}): ${error.message ?? 'acesso negado'}',
        );
      }

      // 2. Complementa com perfis cadastrados em `hospitais/principal/funcionarios`
      //    (cobre usuários que salvaram cadastro de funcionário mas sem doc em `usuarios`,
      //    e enriquece nomes em branco).
      try {
        final funcRef = database
            .collection('hospitais')
            .doc('principal')
            .collection('funcionarios');
        QuerySnapshot<Map<String, dynamic>> funcSnapshot;
        if (forceServer) {
          try {
            funcSnapshot = await funcRef.get(
              const GetOptions(source: Source.server),
            );
          } on FirebaseException catch (serverErr) {
            if (serverErr.code == 'unavailable') {
              funcSnapshot = await funcRef.get();
            } else {
              rethrow;
            }
          }
        } else {
          funcSnapshot = await funcRef.get();
        }
        remoteFuncionariosCount = funcSnapshot.docs.length;
        for (final doc in funcSnapshot.docs) {
          if (hiddenUids.contains(doc.id)) continue;
          final data = doc.data();
          final empEmail = (data['email'] as String? ?? '').trim();
          final empName =
              (data['name'] as String? ?? data['nome'] as String? ?? '').trim();
          final active = data['active'] as bool? ?? true;

          // Se já existe um perfil pelo UID ou pelo mesmo e-mail, apenas completa o nome se vazio.
          String? existingKey;
          if (mergedByUid.containsKey(doc.id)) {
            existingKey = doc.id;
          } else if (empEmail.isNotEmpty) {
            final lower = empEmail.toLowerCase();
            for (final entry in mergedByUid.entries) {
              if ((entry.value['email'] as String? ?? '')
                      .trim()
                      .toLowerCase() ==
                  lower) {
                existingKey = entry.key;
                break;
              }
            }
          }

          if (existingKey != null) {
            final current = mergedByUid[existingKey]!;
            if ((current['nome'] as String? ?? '').trim().isEmpty &&
                empName.isNotEmpty) {
              current['nome'] = empName;
            }
          } else {
            final resolvedRole =
                isDefaultAdminEmail(empEmail) ? 'adm' : 'pessoal';
            mergedByUid[doc.id] = {
              'uid': doc.id,
              'nome': empName,
              'email': empEmail,
              'role': resolvedRole,
              'status': active ? 'active' : 'disabled',
              'employeeId': resolvedRole == 'pessoal' ? doc.id : null,
              'localOverride': false,
            };
          }
        }
      } on FirebaseException catch (error) {
        remoteErrors.add(
          'funcionarios (${error.code}): ${error.message ?? 'acesso negado'}',
        );
      }
    }

    final profiles = mergedByUid.entries
        .map((entry) => _parseProfileSafely(entry.key, entry.value))
        .toList()
      ..sort((a, b) {
        int rank(UserProfile p) {
          if (p.isAdmin) return 0;
          if (p.isRh) return 1;
          return 2;
        }

        final byRank = rank(a).compareTo(rank(b));
        if (byRank != 0) return byRank;
        final aLabel = a.name.isNotEmpty ? a.name : a.email;
        final bLabel = b.name.isNotEmpty ? b.name : b.email;
        return aLabel.toLowerCase().compareTo(bLabel.toLowerCase());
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

    return ProfileSyncResult(
      profiles: profiles,
      remoteUsuariosCount: remoteUsuariosCount,
      remoteFuncionariosCount: remoteFuncionariosCount,
      remoteError: remoteErrors.isEmpty ? null : remoteErrors.join(' • '),
    );
  }

  /// Parsing tolerante para documentos vindos do Firestore: garante que um único
  /// documento com formato antigo ou campo inesperado nunca interrompa a listagem.
  UserProfile _parseProfileSafely(
    String uid,
    Map<String, dynamic> map, {
    String fallbackEmail = '',
  }) {
    final email = (map['email'] as String? ?? fallbackEmail).trim();
    final rawName =
        (map['nome'] as String? ??
                map['name'] as String? ??
                map['displayName'] as String? ??
                '')
            .trim();
    final rawRole = (map['role'] as String? ?? 'pessoal').trim().toLowerCase();
    final rawStatus =
        (map['status'] as String? ?? 'active').trim().toLowerCase();

    final normalizedRole = switch (rawRole) {
      'adm' || 'admin' || 'administrador' => 'adm',
      'rh' || 'hospital' => 'rh',
      _ => 'pessoal',
    };
    final normalizedStatus = switch (rawStatus) {
      'disabled' || 'inativo' || 'desativado' => 'disabled',
      'pending' || 'pendente' => 'pending',
      _ => 'active',
    };

    return UserProfile.fromMap(uid, {
      ...map,
      'uid': uid,
      'nome': rawName,
      'email': email,
      'role': normalizedRole,
      'status': normalizedStatus,
    });
  }

  /// Busca um perfil cadastrado no Firebase pelo e-mail (case-insensitive),
  /// consultando `usuarios`, `hospitais/principal/funcionarios` e o espelho local.
  Future<({UserProfile? profile, String? error})> findByEmailInFirebase(
    String email,
  ) async {
    final trimmed = email.trim();
    final normalized = trimmed.toLowerCase();
    if (normalized.isEmpty || !normalized.contains('@')) {
      return (profile: null, error: 'Informe um e-mail válido.');
    }

    final database = _firestore;
    String? remoteError;
    if (database != null) {
      // 1. Consulta direta por e-mail em `usuarios`
      for (final candidateEmail in {normalized, trimmed}) {
        try {
          QuerySnapshot<Map<String, dynamic>> query;
          try {
            query = await database
                .collection('usuarios')
                .where('email', isEqualTo: candidateEmail)
                .limit(1)
                .get(const GetOptions(source: Source.server));
          } on FirebaseException catch (serverErr) {
            if (serverErr.code == 'unavailable') {
              query = await database
                  .collection('usuarios')
                  .where('email', isEqualTo: candidateEmail)
                  .limit(1)
                  .get();
            } else {
              rethrow;
            }
          }
          if (query.docs.isNotEmpty) {
            final doc = query.docs.first;
            final parsed = _parseProfileSafely(doc.id, doc.data());
            await upsertLocalProfile(parsed);
            return (profile: parsed, error: null);
          }
        } on FirebaseException catch (error) {
          remoteError =
              'usuarios (${error.code}): ${error.message ?? 'acesso negado'}';
        }
      }
    }

    // 2. Fallback: sincroniza todos os perfis (`usuarios` + `funcionarios` + local)
    //    para encontrar mesmo com diferença de maiúsculas/minúsculas.
    final sync = await syncFromFirebase(forceServer: database != null);
    for (final profile in sync.profiles) {
      if (profile.email.trim().toLowerCase() == normalized) {
        return (profile: profile, error: null);
      }
    }

    final resolvedError = sync.remoteError ?? remoteError;
    if (resolvedError != null) {
      return (
        profile: null,
        error: 'Não foi possível consultar o Firebase ($resolvedError).',
      );
    }
    return (
      profile: null,
      error: 'Nenhum perfil encontrado no Firebase com o e-mail "$trimmed".',
    );
  }

  /// Cadastra um novo hospital no catálogo (ação permitida ao ADM).
  Future<HospitalAccount> registerHospital({required String name}) =>
      hospitalDirectory.registerHospital(name: name);

  /// Denomina a conta [targetProfile] como RH responsável exclusivamente pelo [hospital].
  /// - Contas ADM ou desativadas não podem ser denominadas como RH.
  /// - Se o hospital já possuía outro RH, o RH anterior volta para conta pessoal ativa.
  /// - Se [targetProfile] era RH de outro hospital, aquele outro hospital fica sem RH.
  Future<({HospitalAccount hospital, bool syncedToCloud})> assignHospitalRh({
    required HospitalAccount hospital,
    required UserProfile targetProfile,
  }) async {
    if (targetProfile.isAdmin) {
      throw StateError(
        'Contas ADM não podem ser denominadas como RH de hospital.',
      );
    }
    if (targetProfile.isDisabled) {
      throw StateError('Contas desativadas não podem ser denominadas como RH.');
    }

    final allHospitals = await hospitalDirectory.loadAll(onlyActive: false);
    final currentHospital = allHospitals.firstWhere(
      (item) => item.id == hospital.id,
      orElse: () => hospital,
    );

    // 1. Se o hospital já tinha outro RH, devolve a conta anterior para 'pessoal'.
    final previousRhUid = currentHospital.effectiveRhUid;
    if (previousRhUid != null && previousRhUid != targetProfile.uid) {
      final restoredName = (currentHospital.rhName ?? '').trim().isNotEmpty
          ? currentHospital.rhName!.trim()
          : (currentHospital.email.contains('@')
                ? currentHospital.email.split('@').first
                : '');
      await updateAccess(
        uid: previousRhUid,
        role: 'pessoal',
        status: 'active',
        employeeId: previousRhUid,
        name: restoredName,
        email: currentHospital.email,
      );
    }

    // 2. Se o usuário escolhido já era RH de outro hospital, desvincula o outro hospital.
    for (final other in allHospitals) {
      if (other.id == currentHospital.id) continue;
      if (other.effectiveRhUid == targetProfile.uid) {
        await hospitalDirectory.upsert(
          other.copyWith(email: '', clearRhUid: true, clearRhName: true),
        );
      }
    }

    // Guarda o nome pessoal original da pessoa escolhida (quando diferente do nome do hospital).
    final normalizedHospitalName = currentHospital.name.trim().toLowerCase();
    final trimmedPersonName = targetProfile.name.trim();
    final isHospitalLabel =
        trimmedPersonName.toLowerCase() == normalizedHospitalName ||
        allHospitals.any(
          (h) => h.name.trim().toLowerCase() == trimmedPersonName.toLowerCase(),
        );
    final resolvedRhName = trimmedPersonName.isNotEmpty && !isHospitalLabel
        ? trimmedPersonName
        : (currentHospital.effectiveRhUid == targetProfile.uid
              ? currentHospital.rhName
              : null);

    // 3. Promove a conta escolhida para RH com o nome daquele hospital.
    final synced = await updateAccess(
      uid: targetProfile.uid,
      role: 'rh',
      status: 'active',
      employeeId: null,
      name: currentHospital.name.trim(),
      email: targetProfile.email,
      hospitalId: currentHospital.id,
      rhPersonName: resolvedRhName,
    );

    // 4. Garante que o catálogo mantenha o ID do hospital com o novo RH vinculado.
    final updatedHospital = currentHospital.copyWith(
      email: targetProfile.email,
      rhUid: targetProfile.uid,
      rhName: resolvedRhName,
      clearRhName: resolvedRhName == null,
      active: true,
    );
    await hospitalDirectory.upsert(updatedHospital);
    if (currentHospital.id != targetProfile.uid) {
      await hospitalDirectory.remove(targetProfile.uid);
    }

    return (hospital: updatedHospital, syncedToCloud: synced);
  }

  Future<void> upsertLocalProfile(
    UserProfile profile, {
    bool preserveOverride = false,
    String? hospitalId,
    String? rhPersonName,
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
      final existingHospitals = await hospitalDirectory.loadAll(
        onlyActive: false,
      );
      final normalizedName = profile.name.trim().toLowerCase();
      HospitalAccount? matched;
      for (final h in existingHospitals) {
        if ((hospitalId != null && h.id == hospitalId) ||
            h.effectiveRhUid == profile.uid ||
            h.id == profile.uid ||
            h.name.trim().toLowerCase() == normalizedName) {
          matched = h;
          break;
        }
      }
      if (matched != null) {
        await hospitalDirectory.upsert(
          matched.copyWith(
            name: matched.name.trim().isNotEmpty
                ? matched.name.trim()
                : profile.name.trim(),
            email: profile.email,
            rhUid: profile.uid,
            rhName: rhPersonName ?? matched.rhName,
            active: true,
          ),
        );
      } else {
        await hospitalDirectory.upsert(
          HospitalAccount(
            id: hospitalId ?? profile.uid,
            name: profile.name.trim(),
            email: profile.email,
            rhUid: profile.uid,
            rhName: rhPersonName,
            active: true,
          ),
        );
      }
      await employeeRepository.removeLocal(profile.uid);
      await contractRepository.deleteByEmployee(profile.uid);
    } else if (profile.isAdmin) {
      await hospitalDirectory.detachOrRemoveByRhUid(profile.uid);
      await employeeRepository.removeLocal(profile.uid);
      await contractRepository.deleteByEmployee(profile.uid);
    } else if (!profile.isRh) {
      await hospitalDirectory.detachOrRemoveByRhUid(profile.uid);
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
    await hospitalDirectory.detachOrRemoveByRhUid(uid);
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
    String? hospitalId,
    String? rhPersonName,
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
      hospitalId: hospitalId,
      rhPersonName: rhPersonName,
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

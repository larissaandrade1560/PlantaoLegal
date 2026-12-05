import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';

class HospitalAccount {
  const HospitalAccount({
    required this.id,
    required this.name,
    required this.email,
    this.rhUid,
    this.rhName,
    this.active = true,
  });

  final String id;
  final String name;
  final String email;
  final String? rhUid;
  final String? rhName;
  final bool active;

  /// UID da conta RH responsável por este hospital (compatível com registros legados
  /// onde o próprio `id` do hospital correspondia ao UID da conta RH).
  String? get effectiveRhUid {
    final explicit = rhUid?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (email.trim().isNotEmpty && !id.startsWith('hosp-')) {
      return id;
    }
    return null;
  }

  bool get hasRh => effectiveRhUid != null;

  HospitalAccount copyWith({
    String? id,
    String? name,
    String? email,
    String? rhUid,
    bool clearRhUid = false,
    String? rhName,
    bool clearRhName = false,
    bool? active,
  }) {
    return HospitalAccount(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      rhUid: clearRhUid ? null : (rhUid ?? this.rhUid),
      rhName: clearRhName ? null : (rhName ?? this.rhName),
      active: active ?? this.active,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'email': email,
        'rhUid': rhUid,
        'rhName': rhName,
        'active': active,
      };

  factory HospitalAccount.fromMap(Map<String, dynamic> map) {
    final rawRhUid = (map['rhUid'] as String?)?.trim();
    final rawRhName = (map['rhName'] as String?)?.trim();
    return HospitalAccount(
      id: map['id'] as String? ?? '',
      name: (map['name'] as String? ?? '').trim(),
      email: (map['email'] as String? ?? '').trim(),
      rhUid: (rawRhUid != null && rawRhUid.isNotEmpty) ? rawRhUid : null,
      rhName: (rawRhName != null && rawRhName.isNotEmpty) ? rawRhName : null,
      active: map['active'] as bool? ?? true,
    );
  }
}

class HospitalDirectoryRepository {
  const HospitalDirectoryRepository({this.firestore});

  final FirebaseFirestore? firestore;

  static const _storageKey = 'plantao_legal_hospitals_directory';

  Future<List<HospitalAccount>> loadAll({bool onlyActive = true}) async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    final byId = <String, HospitalAccount>{};

    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw) as List<dynamic>;
      for (final item in decoded) {
        final parsed = HospitalAccount.fromMap(item as Map<String, dynamic>);
        if (parsed.id.isNotEmpty && parsed.name.isNotEmpty) {
          byId[parsed.id] = parsed;
        }
      }
    }

    final database = firestore;
    if (database != null) {
      try {
        final snapshot = await database.collection('hospitais_catalogo').get();
        for (final doc in snapshot.docs) {
          final parsed = HospitalAccount.fromMap({
            ...doc.data(),
            'id': doc.id,
          });
          if (parsed.id.isNotEmpty && parsed.name.isNotEmpty) {
            byId.putIfAbsent(parsed.id, () => parsed);
          }
        }
      } on FirebaseException {
        // Fallback offline-first local caso as regras da nuvem ainda não tenham a coleção.
      }
    }

    final items = byId.values
        .where((item) => !onlyActive || item.active)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return items;
  }

  Future<void> saveAll(List<HospitalAccount> hospitals) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _storageKey,
      jsonEncode(hospitals.map((item) => item.toMap()).toList()),
    );
  }

  /// Cadastra um novo hospital no catálogo (sem necessidade de já ter RH definido).
  Future<HospitalAccount> registerHospital({required String name}) async {
    final trimmed = name.trim();
    if (trimmed.length < 2) {
      throw ArgumentError('Informe o Nome do Hospital (mínimo de 2 caracteres).');
    }
    final existing = await loadAll(onlyActive: false);
    final normalized = trimmed.toLowerCase();
    final duplicated = existing.any(
      (item) => item.name.trim().toLowerCase() == normalized,
    );
    if (duplicated) {
      throw StateError('Já existe um hospital cadastrado com o nome "$trimmed".');
    }

    final hospital = HospitalAccount(
      id: 'hosp-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      email: '',
      rhUid: null,
      rhName: null,
      active: true,
    );
    await upsert(hospital);
    return hospital;
  }

  Future<List<HospitalAccount>> upsert(HospitalAccount hospital) async {
    if (hospital.id.trim().isEmpty || hospital.name.trim().isEmpty) {
      return loadAll(onlyActive: false);
    }
    final existing = List<HospitalAccount>.from(
      await loadAll(onlyActive: false),
    );
    final index = existing.indexWhere((item) => item.id == hospital.id);
    if (index == -1) {
      existing.add(hospital);
    } else {
      existing[index] = hospital;
    }
    existing.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    await saveAll(existing);

    final database = firestore;
    if (database != null) {
      try {
        await database
            .collection('hospitais_catalogo')
            .doc(hospital.id)
            .set(hospital.toMap());
      } on FirebaseException {
        // Mantém gravação local garantida caso a coleção ainda não exista nas regras.
      }
    }
    return existing;
  }

  Future<List<HospitalAccount>> remove(String hospitalId) async {
    final existing = List<HospitalAccount>.from(
      await loadAll(onlyActive: false),
    );
    existing.removeWhere((item) => item.id == hospitalId);
    await saveAll(existing);
    return existing;
  }

  /// Limpa o vínculo de RH para um UID quando o usuário deixa de ser RH,
  /// preservando hospitais cadastrados pelo ADM (com id `hosp-...`).
  Future<List<HospitalAccount>> detachOrRemoveByRhUid(String uid) async {
    final existing = List<HospitalAccount>.from(
      await loadAll(onlyActive: false),
    );
    final updated = <HospitalAccount>[];
    for (final item in existing) {
      if (item.id == uid) {
        // Registro legado vinculado diretamente ao UID: remove como antes.
        continue;
      }
      if (item.effectiveRhUid == uid) {
        updated.add(
          item.copyWith(email: '', clearRhUid: true, clearRhName: true),
        );
      } else {
        updated.add(item);
      }
    }
    await saveAll(updated);
    return updated;
  }

  /// Sincroniza o catálogo de hospitais com base nas contas RH ativas conhecidas,
  /// preservando hospitais já cadastrados pelo ADM (mesmo os que ainda estão sem RH).
  Future<List<HospitalAccount>> syncFromProfiles(
    List<UserProfile> profiles,
  ) async {
    final existingList = await loadAll(onlyActive: false);
    final existing = <String, HospitalAccount>{
      for (final item in existingList) item.id: item,
    };

    for (final profile in profiles) {
      if (profile.isRh && profile.name.trim().isNotEmpty) {
        final normalizedName = profile.name.trim().toLowerCase();
        String? matchedId;
        for (final entry in existing.entries) {
          if (entry.value.effectiveRhUid == profile.uid ||
              entry.key == profile.uid ||
              entry.value.name.trim().toLowerCase() == normalizedName) {
            matchedId = entry.key;
            break;
          }
        }
        if (matchedId != null) {
          final current = existing[matchedId]!;
          existing[matchedId] = current.copyWith(
            name: current.name.trim().isNotEmpty
                ? current.name.trim()
                : profile.name.trim(),
            email: profile.email,
            rhUid: profile.uid,
            active: true,
          );
        } else {
          existing[profile.uid] = HospitalAccount(
            id: profile.uid,
            name: profile.name.trim(),
            email: profile.email,
            rhUid: profile.uid,
            active: true,
          );
        }
      } else {
        // Se for um hospital legado cujo ID é o próprio UID da conta, remove.
        existing.remove(profile.uid);
        // Se for um hospital cadastrado pelo ADM cujo RH era este UID, apenas limpa o RH.
        for (final key in existing.keys.toList()) {
          final item = existing[key]!;
          if (item.effectiveRhUid == profile.uid) {
            existing[key] = item.copyWith(
              email: '',
              clearRhUid: true,
              clearRhName: true,
            );
          }
        }
      }
    }

    final result = existing.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    await saveAll(result);
    return result;
  }
}

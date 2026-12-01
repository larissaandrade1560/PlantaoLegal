import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';

class HospitalAccount {
  const HospitalAccount({
    required this.id,
    required this.name,
    required this.email,
    this.active = true,
  });

  final String id;
  final String name;
  final String email;
  final bool active;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'email': email,
        'active': active,
      };

  factory HospitalAccount.fromMap(Map<String, dynamic> map) => HospitalAccount(
        id: map['id'] as String? ?? '',
        name: (map['name'] as String? ?? '').trim(),
        email: (map['email'] as String? ?? '').trim(),
        active: map['active'] as bool? ?? true,
      );
}

class HospitalDirectoryRepository {
  const HospitalDirectoryRepository();

  static const _storageKey = 'plantao_legal_hospitals_directory';

  Future<List<HospitalAccount>> loadAll({bool onlyActive = true}) async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];

    final decoded = jsonDecode(raw) as List<dynamic>;
    final items = decoded
        .map((item) => HospitalAccount.fromMap(item as Map<String, dynamic>))
        .where((item) => item.id.isNotEmpty && item.name.isNotEmpty)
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

  /// Sincroniza o catálogo de hospitais com base nas contas RH ativas conhecidas.
  Future<List<HospitalAccount>> syncFromProfiles(
    List<UserProfile> profiles,
  ) async {
    final existing = <String, HospitalAccount>{
      for (final item in await loadAll(onlyActive: false)) item.id: item,
    };

    for (final profile in profiles) {
      if (profile.isRh && profile.name.trim().isNotEmpty) {
        existing[profile.uid] = HospitalAccount(
          id: profile.uid,
          name: profile.name.trim(),
          email: profile.email,
          active: true,
        );
      } else {
        existing.remove(profile.uid);
      }
    }

    final result = existing.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    await saveAll(result);
    return result;
  }
}

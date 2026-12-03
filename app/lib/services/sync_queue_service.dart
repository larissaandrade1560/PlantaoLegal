import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum SyncEntityType { plantao, contract }

enum SyncOperationType { upsert, archive, delete }

class SyncQueueItem {
  const SyncQueueItem({
    required this.id,
    required this.entityType,
    required this.operation,
    required this.recordId,
    required this.createdAt,
    this.payload,
    this.lastAttemptAt,
    this.attempts = 0,
    this.lastError,
  });

  final String id;
  final SyncEntityType entityType;
  final SyncOperationType operation;
  final String recordId;
  final Map<String, dynamic>? payload;
  final DateTime createdAt;
  final DateTime? lastAttemptAt;
  final int attempts;
  final String? lastError;

  static String keyFor(SyncEntityType entityType, String recordId) =>
      '${entityType.name}:$recordId';

  SyncQueueItem copyWith({
    SyncOperationType? operation,
    Map<String, dynamic>? payload,
    bool clearPayload = false,
    DateTime? createdAt,
    DateTime? lastAttemptAt,
    int? attempts,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncQueueItem(
      id: id,
      entityType: entityType,
      operation: operation ?? this.operation,
      recordId: recordId,
      payload: clearPayload ? null : (payload ?? this.payload),
      createdAt: createdAt ?? this.createdAt,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      attempts: attempts ?? this.attempts,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'entityType': entityType.name,
    'operation': operation.name,
    'recordId': recordId,
    'payload': payload,
    'createdAt': createdAt.toIso8601String(),
    'lastAttemptAt': lastAttemptAt?.toIso8601String(),
    'attempts': attempts,
    'lastError': lastError,
  };

  factory SyncQueueItem.fromMap(Map<String, dynamic> map) {
    final entityName = map['entityType'] as String? ?? 'plantao';
    final opName = map['operation'] as String? ?? 'upsert';
    final entityType = SyncEntityType.values.firstWhere(
      (e) => e.name == entityName,
      orElse: () => SyncEntityType.plantao,
    );
    final operation = SyncOperationType.values.firstWhere(
      (e) => e.name == opName,
      orElse: () => SyncOperationType.upsert,
    );
    final rawPayload = map['payload'];
    return SyncQueueItem(
      id:
          map['id'] as String? ??
          keyFor(entityType, map['recordId'] as String? ?? ''),
      entityType: entityType,
      operation: operation,
      recordId: map['recordId'] as String? ?? '',
      payload: rawPayload is Map<String, dynamic>
          ? Map<String, dynamic>.from(rawPayload)
          : (rawPayload is Map
                ? rawPayload.map((k, v) => MapEntry('$k', v))
                : null),
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.now(),
      lastAttemptAt: map['lastAttemptAt'] == null
          ? null
          : DateTime.tryParse(map['lastAttemptAt'] as String),
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
      lastError: map['lastError'] as String?,
    );
  }
}

class SyncDrainResult {
  const SyncDrainResult({
    required this.processed,
    required this.synced,
    required this.failed,
    required this.remaining,
  });

  final int processed;
  final int synced;
  final int failed;
  final int remaining;
}

typedef SyncOperationExecutor = Future<void> Function(SyncQueueItem item);

/// Fila persistente e resiliente de sincronização Offline-First.
///
/// Armazena mutações locais (plantões e contratos) enquanto o app está sem
/// Wi-Fi ou quando uma escrita remota falha, deduplica alterações repetidas
/// no mesmo registro e reenvia automaticamente ao reconectar no Wi-Fi.
class SyncQueueService {
  SyncQueueService({this.storageKey = defaultStorageKey});

  static const String defaultStorageKey = 'plantao_legal_sync_queue_v1';

  static final SyncQueueService instance = SyncQueueService();

  final String storageKey;
  bool _draining = false;

  Future<List<SyncQueueItem>> loadPending() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(storageKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((item) => SyncQueueItem.fromMap(item as Map<String, dynamic>))
          .where((item) => item.recordId.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<int> pendingCount() async => (await loadPending()).length;

  Future<Set<String>> pendingRecordIds(SyncEntityType entityType) async {
    final items = await loadPending();
    return items
        .where((item) => item.entityType == entityType)
        .map((item) => item.recordId)
        .toSet();
  }

  Future<void> _saveAll(List<SyncQueueItem> items) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      storageKey,
      jsonEncode(items.map((item) => item.toMap()).toList()),
    );
  }

  /// Enfileira uma operação local deduplicando por `(entityType, recordId)`.
  Future<void> enqueue({
    required SyncEntityType entityType,
    required SyncOperationType operation,
    required String recordId,
    Map<String, dynamic>? payload,
    DateTime? now,
  }) async {
    if (recordId.trim().isEmpty) return;
    final items = List<SyncQueueItem>.from(await loadPending());
    final key = SyncQueueItem.keyFor(entityType, recordId);
    final nextItem = SyncQueueItem(
      id: key,
      entityType: entityType,
      operation: operation,
      recordId: recordId,
      payload: payload == null ? null : Map<String, dynamic>.from(payload),
      createdAt: now ?? DateTime.now(),
      attempts: 0,
    );

    final index = items.indexWhere((item) => item.id == key);
    if (index == -1) {
      items.add(nextItem);
    } else {
      items[index] = nextItem;
    }
    await _saveAll(items);
  }

  /// Remove da fila uma pendência que já foi sincronizada com sucesso.
  Future<void> remove(SyncEntityType entityType, String recordId) async {
    final items = List<SyncQueueItem>.from(await loadPending());
    final key = SyncQueueItem.keyFor(entityType, recordId);
    final before = items.length;
    items.removeWhere((item) => item.id == key);
    if (items.length != before) {
      await _saveAll(items);
    }
  }

  Future<void> clear() async {
    await _saveAll(const []);
  }

  /// Drena a fila somente quando [canSync] for verdadeiro (ex.: conectado no Wi-Fi).
  ///
  /// Itens que falharem permanecem persistidos com contagem de tentativas e
  /// mensagem de erro para nova tentativa resiliente.
  Future<SyncDrainResult> drain({
    required bool canSync,
    required SyncOperationExecutor executor,
    int maxAttemptsPerItem = 10,
    DateTime? now,
  }) async {
    final current = await loadPending();
    if (!canSync || current.isEmpty || _draining) {
      return SyncDrainResult(
        processed: 0,
        synced: 0,
        failed: 0,
        remaining: current.length,
      );
    }

    _draining = true;
    var processed = 0;
    var synced = 0;
    var failed = 0;
    final remaining = <SyncQueueItem>[];

    try {
      for (final item in current) {
        if (item.attempts >= maxAttemptsPerItem) {
          remaining.add(item);
          continue;
        }
        processed++;
        try {
          await executor(item);
          synced++;
        } catch (error) {
          failed++;
          remaining.add(
            item.copyWith(
              attempts: item.attempts + 1,
              lastAttemptAt: now ?? DateTime.now(),
              lastError: error.toString(),
            ),
          );
        }
      }
      await _saveAll(remaining);
    } finally {
      _draining = false;
    }

    return SyncDrainResult(
      processed: processed,
      synced: synced,
      failed: failed,
      remaining: remaining.length,
    );
  }
}

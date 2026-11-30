import '../../domain/entities/plantao.dart';

/// Notificações locais (não dependem de rede nem de servidor).
abstract class NotificationService {
  Future<void> inicializar();

  /// Se a carga semanal passou de 60h, agenda um alerta diário às 20h que se
  /// repete até a carga diminuir; caso contrário, cancela o alerta.
  Future<void> atualizarAlertaSemanal({
    required bool acimaDoLimite,
    required double horas,
  });

  /// Lembra o trabalhador de confirmar o fim do plantão no horário previsto.
  Future<void> agendarLembreteFim(Plantao plantao);
  Future<void> cancelarLembreteFim(String plantaoId);
}

/// Implementação vazia (web e testes).
class NoopNotificationService implements NotificationService {
  const NoopNotificationService();
  @override
  Future<void> inicializar() async {}
  @override
  Future<void> atualizarAlertaSemanal({
    required bool acimaDoLimite,
    required double horas,
  }) async {}
  @override
  Future<void> agendarLembreteFim(Plantao plantao) async {}
  @override
  Future<void> cancelarLembreteFim(String plantaoId) async {}
}

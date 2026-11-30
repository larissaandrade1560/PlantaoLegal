import '../entities/contrato.dart';
import '../entities/plantao.dart';

/// Repositório offline-first de contratos e plantões de um usuário.
///
/// Toda escrita é aplicada primeiro no armazenamento local (funciona 100%
/// offline) e depois enfileirada para sincronização remota via Wi-Fi.
abstract class JornadaRepository {
  List<Contrato> contratos({bool incluirExcluidos = false});
  List<Plantao> plantoes({bool incluirExcluidos = false});

  /// Emite sempre que os dados locais mudam (escrita local ou sincronização).
  Stream<void> get mudancas;

  Future<void> salvarContrato(Contrato contrato);
  Future<void> excluirContrato(String id);

  Future<void> salvarPlantao(Plantao plantao);
  Future<void> excluirPlantao(String id);
}

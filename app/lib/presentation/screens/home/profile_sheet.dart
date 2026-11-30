import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/sync/sync_service.dart';
import '../../providers/providers.dart';
import '../contratos/contratos_screen.dart';

Future<void> mostrarPerfil(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _PerfilSheet(),
  );
}

class _PerfilSheet extends ConsumerWidget {
  const _PerfilSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuario = ref.watch(authStateProvider).value;
    final status = ref.watch(syncStatusProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('PERFIL', style: AppText.label),
            const SizedBox(height: 6),
            Text(
              usuario?.nome.isNotEmpty == true ? usuario!.nome : 'Trabalhador',
              style: AppText.title,
            ),
            Text(
              '${usuario?.profissao.label ?? ''} · ${usuario?.email ?? ''}',
              style: AppText.small,
            ),
            const SizedBox(height: 16),
            if (status != null)
              ValueListenableBuilder<SyncStatus>(
                valueListenable: status,
                builder: (context, s, _) => Text(
                  [
                    s.wifi ? 'Wi-Fi conectado' : 'Sem Wi-Fi (modo offline)',
                    '${s.pendentes} alteração(ões) pendente(s)',
                    if (s.ultimaSync != null)
                      'última sincronização ${DateFormat('dd/MM HH:mm').format(s.ultimaSync!)}',
                    if (!s.remotoDisponivel) 'nuvem indisponível',
                  ].join(' · '),
                  style: AppText.small,
                ),
              ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ContratosScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.work_outline, size: 16),
              label: const Text('MEUS VÍNCULOS'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('sair'),
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
              onPressed: () async {
                Navigator.of(context).pop();
                ref.read(abaProvider.notifier).ir(0);
                await ref.read(authRepositoryProvider).sair();
              },
              icon: const Icon(Icons.logout, size: 16),
              label: const Text('SAIR'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/services/workload_calculator.dart';
import '../../providers/providers.dart';
import '../export/export_screen.dart';
import '../mensal/monthly_screen.dart';
import '../plantao/plantao_form_screen.dart';
import 'summary_screen.dart';

/// Estrutura principal com a navegação inferior do protótipo:
/// Resumo · Plantão · Mensal · Exportar.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _atualizarAlerta());
  }

  /// Mantém (ou cancela) a notificação diária das 20h conforme a carga.
  void _atualizarAlerta() {
    if (!mounted) return;
    final bateria = ref.read(bateriaSemanaProvider);
    ref
        .read(notificationServiceProvider)
        .atualizarAlertaSemanal(
          acimaDoLimite: bateria.horasSemana > kLimiteSemanalHoras,
          horas: bateria.horasSemana,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(bateriaSemanaProvider, (anterior, atual) {
      if (anterior?.acimaDoLimite != atual.acimaDoLimite) _atualizarAlerta();
    });
    final aba = ref.watch(abaProvider);
    final paginas = <Widget>[
      const SummaryScreen(),
      PlantaoFormScreen(
        key: const ValueKey('novo_plantao_tab'),
        aoSalvar: () => ref.read(abaProvider.notifier).ir(0),
      ),
      const MonthlyScreen(),
      const ExportScreen(),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: IndexedStack(index: aba, children: paginas),
          ),
        ),
      ),
      bottomNavigationBar: _BottomNav(
        atual: aba,
        onTap: (i) => ref.read(abaProvider.notifier).ir(i),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.atual, required this.onTap});

  final int atual;
  final ValueChanged<int> onTap;

  static const _itens = [
    (Icons.insights_outlined, 'Resumo'),
    (Icons.schedule, 'Plantão'),
    (Icons.calendar_month_outlined, 'Mensal'),
    (Icons.download_outlined, 'Exportar'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.panelAlt,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              for (var i = 0; i < _itens.length; i++)
                Expanded(
                  child: InkWell(
                    key: Key('nav_$i'),
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _itens[i].$1,
                          size: 20,
                          color: i == atual ? AppColors.blue : AppColors.muted,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _itens[i].$2,
                          style: TextStyle(
                            fontSize: 9,
                            color: i == atual
                                ? AppColors.blue
                                : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

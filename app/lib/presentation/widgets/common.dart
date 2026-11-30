import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/plantao.dart';
import '../../domain/services/battery_calculator.dart';
import '../../domain/services/conflict_detector.dart';

/// Cartão escuro com borda (bloco básico de todas as telas).
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color = AppColors.panel,
    this.borderColor = AppColors.border,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

/// Cabeçalho de tela: rótulo pequeno + título, com voltar opcional.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.label,
    required this.title,
    this.onBack,
    this.trailing,
    this.subtitle,
  });

  final String label;
  final String title;
  final Widget? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onBack,
              icon: const Icon(Icons.chevron_left, color: AppColors.text),
              tooltip: 'Voltar',
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.toUpperCase(), style: AppText.label),
                const SizedBox(height: 4),
                Text(title, style: AppText.title),
                if (subtitle != null) ...[const SizedBox(height: 2), subtitle!],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Seletor de mês "< Outubro 2026 >".
class MonthSelector extends StatelessWidget {
  const MonthSelector({
    super.key,
    required this.label,
    required this.mes,
    required this.onChanged,
  });

  final String label;
  final DateTime mes;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final nome = toBeginningOfSentenceCase(
      DateFormat('MMMM yyyy', 'pt_BR').format(mes),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: AppText.label),
          Row(
            children: [
              IconButton(
                tooltip: 'Mês anterior',
                onPressed: () => onChanged(DateTime(mes.year, mes.month - 1)),
                icon: const Icon(Icons.chevron_left, color: AppColors.muted),
              ),
              Expanded(
                child: Text(
                  nome,
                  textAlign: TextAlign.center,
                  style: AppText.title,
                ),
              ),
              IconButton(
                tooltip: 'Próximo mês',
                onPressed: () => onChanged(DateTime(mes.year, mes.month + 1)),
                icon: const Icon(Icons.chevron_right, color: AppColors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(text.toUpperCase(), style: AppText.label)),
        ?trailing,
      ],
    ),
  );
}

/// Cartão de número ("SEMANA 36h").
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.valueColor = AppColors.text,
    this.big = false,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool big;

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.symmetric(horizontal: 12, vertical: big ? 16 : 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: AppText.label, maxLines: 1),
        SizedBox(height: big ? 10 : 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppText.value.copyWith(
              color: valueColor,
              fontSize: big ? 22 : 16,
            ),
          ),
        ),
      ],
    ),
  );
}

Color corDaBateria(Bateria b) => corDoStatus(b.status);

Color corDoStatus(StatusBateria s) {
  switch (s) {
    case StatusBateria.descansado:
      return AppColors.blue;
    case StatusBateria.moderado:
      return AppColors.yellow;
    case StatusBateria.cansado:
      return AppColors.orange;
    case StatusBateria.exausto:
      return AppColors.red;
  }
}

StatusBateria statusDaCarga(double carga) {
  if (carga <= 20) return StatusBateria.exausto;
  if (carga < 40) return StatusBateria.cansado;
  if (carga < 70) return StatusBateria.moderado;
  return StatusBateria.descansado;
}

/// Ícone vertical de bateria (metáfora obrigatória do estudo de caso).
class BatteryIcon extends StatelessWidget {
  const BatteryIcon({
    super.key,
    required this.carga,
    required this.cor,
    this.width = 46,
    this.height = 86,
    this.showText = true,
  });

  final double carga;
  final Color cor;
  final double width;
  final double height;
  final bool showText;

  @override
  Widget build(BuildContext context) {
    final nivel = (carga / 100).clamp(0.0, 1.0);
    return Semantics(
      label: 'Bateria humana ${carga.round()} por cento',
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            Container(
              width: width * 0.36,
              height: height * 0.06,
              decoration: BoxDecoration(
                color: cor,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B2129),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: AppColors.border, width: 1.5),
                ),
                child: LayoutBuilder(
                  builder: (context, c) => Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 500),
                        height: c.maxHeight * nivel,
                        decoration: BoxDecoration(
                          color: cor,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      if (showText)
                        Center(
                          child: Text(
                            '${carga.round()}%',
                            style: TextStyle(
                              fontSize: width * 0.26,
                              fontWeight: FontWeight.w800,
                              color: nivel > 0.45
                                  ? const Color(0xFF14181E)
                                  : AppColors.text,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Item de plantão da lista ("Qui 01 Out MÉDICO 07:00 → 19:00 12h ×").
class PlantaoTile extends StatelessWidget {
  const PlantaoTile({
    super.key,
    required this.plantao,
    this.instituicao,
    this.onDelete,
    this.onTap,
    this.conflito = false,
  });

  final Plantao plantao;
  final String? instituicao;
  final VoidCallback? onDelete;
  final VoidCallback? onTap;
  final bool conflito;

  @override
  Widget build(BuildContext context) {
    final ini = plantao.inicioLocal;
    final fim = plantao.fimLocal;
    final dia = diaCurto(ini);
    final hora = DateFormat('HH:mm');
    final diasDepois =
        inicioDoDia(fim).difference(inicioDoDia(ini)).inHours ~/ 24;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        onTap: onTap,
        borderColor: conflito ? AppColors.red : AppColors.border,
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        dia,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          plantao.tipoAtividade.label.toUpperCase(),
                          overflow: TextOverflow.ellipsis,
                          style: AppText.label.copyWith(fontSize: 8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${hora.format(ini)} → ${hora.format(fim)}'
                    '${diasDepois > 0 ? ' (+$diasDepois)' : ''}'
                    '${instituicao != null ? '  ·  $instituicao' : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: AppText.small,
                  ),
                ],
              ),
            ),
            if (conflito)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.red,
                  size: 16,
                ),
              ),
            Text(
              formatarHorasCurto(plantao.horas),
              style: const TextStyle(
                color: AppColors.orange,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            if (onDelete != null)
              IconButton(
                tooltip: 'Excluir plantão',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: const Icon(Icons.close, size: 16, color: AppColors.muted),
              )
            else
              const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}

/// Cartão de alerta (conflito de escala, jornada insegura, etc.).
class AlertaCard extends StatelessWidget {
  const AlertaCard(this.alerta, {super.key});
  final Alerta alerta;

  @override
  Widget build(BuildContext context) {
    final critico = alerta.severidade == Severidade.critico;
    final cor = critico ? AppColors.red : AppColors.orange;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        color: critico ? AppColors.redBg : const Color(0xFF241A10),
        borderColor: cor.withValues(alpha: 0.5),
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              critico ? Icons.error_outline : Icons.warning_amber_rounded,
              color: cor,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alerta.titulo,
                    style: TextStyle(
                      color: cor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(alerta.mensagem, style: AppText.small),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Faixa informativa (ex.: "Processamento 100% local").
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.color = AppColors.blue,
    this.background = AppColors.panel,
    this.border = AppColors.border,
  });

  final IconData icon;
  final String title;
  final String text;
  final Color color;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) => Panel(
    color: background,
    borderColor: border,
    padding: const EdgeInsets.all(12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(text, style: AppText.small),
            ],
          ),
        ),
      ],
    ),
  );
}

Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String mensagem,
  String acao = 'Excluir',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo, style: AppText.title),
      content: Text(mensagem, style: const TextStyle(fontSize: 13)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: TextButton.styleFrom(foregroundColor: AppColors.red),
          child: Text(acao),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Data curta no estilo do protótipo: "Qui 01 Out".
String diaCurto(DateTime d) {
  final partes = DateFormat(
    'EEE dd MMM',
    'pt_BR',
  ).format(d).replaceAll('.', '').split(' ');
  return partes
      .map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1))
      .join(' ');
}

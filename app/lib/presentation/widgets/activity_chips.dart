import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/entities/plantao.dart';

/// Grade 3x2 de tipos de atividade, como no protótipo.
class ActivityChips extends StatelessWidget {
  const ActivityChips({
    super.key,
    required this.selecionado,
    required this.onChanged,
  });

  final TipoAtividade selecionado;
  final ValueChanged<TipoAtividade> onChanged;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 3.1,
      children: [
        for (final t in TipoAtividade.values)
          SelectChip(
            label: t.label,
            selecionado: t == selecionado,
            onTap: () => onChanged(t),
          ),
      ],
    );
  }
}

class SelectChip extends StatelessWidget {
  const SelectChip({
    super.key,
    required this.label,
    required this.selecionado,
    required this.onTap,
  });

  final String label;
  final bool selecionado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selecionado ? AppColors.blueDark : AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(7),
        side: BorderSide(
          color: selecionado ? AppColors.blue : AppColors.border,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: selecionado ? AppColors.blue : AppColors.text,
                fontWeight: selecionado ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

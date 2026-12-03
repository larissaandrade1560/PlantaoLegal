import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/employee.dart';
import '../models/user_profile.dart';

const _accountBackground = Color(0xFF0B0F14);
const _accountPanel = Color(0xFF141920);
const _accountBorder = Color(0xFF252D38);
const _accountMuted = Color(0xFF8A95A5);
const _accountBlue = Color(0xFF589CFF);
const _accountGreen = Color(0xFF34C77B);
const _accountAmber = Color(0xFFD9A63B);
const _accountRed = Color(0xFFE5484D);

class AccountPage extends StatelessWidget {
  const AccountPage({
    super.key,
    required this.profile,
    required this.linkedEmployee,
    required this.onSignOut,
    this.activeContractsCount,
    this.onOpenContracts,
    this.onOpenTeam,
    this.onOpenAccess,
  });

  final UserProfile profile;
  final Employee? linkedEmployee;
  final VoidCallback onSignOut;
  final int? activeContractsCount;
  final VoidCallback? onOpenContracts;
  final VoidCallback? onOpenTeam;
  final VoidCallback? onOpenAccess;

  String get _displayName {
    if (profile.name.trim().isNotEmpty) return profile.name.trim();
    if (linkedEmployee != null && linkedEmployee!.name.trim().isNotEmpty) {
      return linkedEmployee!.name.trim();
    }
    if (profile.email.trim().isNotEmpty) return profile.email.trim();
    if (profile.isAdmin) return 'Administrador Geral';
    return profile.isRh ? 'Gestão RH' : 'Profissional';
  }

  String get _initial {
    final name = _displayName.trim();
    return name.isEmpty ? '?' : name[0].toUpperCase();
  }

  String get _roleBadge {
    if (profile.isAdmin) return 'ADMINISTRADOR (ADM)';
    if (profile.isRh) return 'RH • HOSPITAL';
    return 'EMPREGADO';
  }

  Color get _roleColor => profile.isAdmin ? _accountAmber : _accountBlue;

  String get _statusLabel {
    if (profile.status == 'disabled') return 'Desativado';
    if (profile.isReady) return 'Ativo';
    return 'Pendente';
  }

  Color get _statusColor {
    if (profile.status == 'disabled') return _accountRed;
    if (profile.isReady) return _accountGreen;
    return _accountMuted;
  }

  @override
  Widget build(BuildContext context) {
    final employee = linkedEmployee;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        const Text(
          'PERFIL',
          style: TextStyle(
            color: _accountMuted,
            fontSize: 10,
            letterSpacing: 1.4,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Minha Conta',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        _panel(
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: _roleColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _roleColor.withValues(alpha: 0.45),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _initial,
                  style: TextStyle(
                    color: _roleColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (profile.email.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        profile.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _accountMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _pill(_roleBadge, _roleColor),
                        _pill(_statusLabel.toUpperCase(), _statusColor),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'DADOS DA CONTA',
          style: TextStyle(
            color: _accountMuted,
            fontSize: 10,
            letterSpacing: 1.3,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        _panel(
          child: Column(
            children: [
              _infoRow(
                'Tipo de perfil',
                profile.isAdmin
                    ? 'ADM (Administrador Geral)'
                    : profile.isRh
                    ? 'RH (Hospital)'
                    : 'Empregado',
              ),
              if (profile.isRh) ...[
                _divider(),
                _infoRow('Hospital', profile.hospitalName),
              ],
              _divider(),
              _infoRow(
                'E-mail',
                profile.email.isEmpty ? 'Modo local' : profile.email,
              ),
              _divider(),
              _infoRow('Status do acesso', _statusLabel),
              if (profile.isPersonal && employee != null) ...[
                _divider(),
                _infoRow(
                  'Jornada base',
                  '${employee.jornada.scale} • ${employee.jornada.weeklyHours.toStringAsFixed(0)}h/sem',
                ),
                _divider(),
                _infoRow(
                  'Admissão',
                  DateFormat('dd/MM/yyyy').format(employee.hireDate),
                ),
              ],
              if (profile.isPersonal && activeContractsCount != null) ...[
                _divider(),
                _infoRow(
                  'Trabalhos ativos',
                  '$activeContractsCount ${activeContractsCount == 1 ? 'vínculo' : 'vínculos'}',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (profile.isAdmin && onOpenAccess != null) ...[
          OutlinedButton.icon(
            onPressed: onOpenAccess,
            icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
            label: const Text('HOSPITAIS E ACESSOS'),
            style: _actionStyle(),
          ),
          const SizedBox(height: 10),
        ],
        if (profile.isPersonal && onOpenContracts != null) ...[
          OutlinedButton.icon(
            onPressed: onOpenContracts,
            icon: const Icon(Icons.work_outline, size: 18),
            label: const Text('MEUS TRABALHOS E CONTRATOS'),
            style: _actionStyle(),
          ),
          const SizedBox(height: 10),
        ],
        if ((profile.isRh || profile.isAdmin) && onOpenTeam != null) ...[
          OutlinedButton.icon(
            onPressed: onOpenTeam,
            icon: const Icon(Icons.groups_outlined, size: 18),
            label: Text(
              profile.isAdmin ? 'EQUIPE GERAL' : 'MONITORAR EQUIPE',
            ),
            style: _actionStyle(),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          onPressed: onSignOut,
          icon: const Icon(Icons.logout, size: 18, color: _accountRed),
          label: const Text(
            'DESCONECTAR',
            style: TextStyle(color: _accountRed),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: _accountRed.withValues(alpha: 0.45)),
            backgroundColor: const Color(0xFF231215),
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _accountBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _accountBorder),
          ),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, size: 16, color: _roleColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  profile.isAdmin
                      ? 'Perfil ADM com controle global para liberar hospitais (RH) e gerenciar contas do aplicativo.'
                      : profile.isRh
                      ? 'Perfil de RH exclusivo de ${profile.hospitalName}. Plantões feitos em outros hospitais permanecem privados; apenas a Bateria Humana consolidada é exibida.'
                      : 'Cada trabalho em Meus Trabalhos define seu próprio hospital e função. Seus registros são pessoais e protegidos.',
                  style: const TextStyle(color: _accountMuted, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  ButtonStyle _actionStyle() => OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: _accountBorder),
        backgroundColor: _accountPanel,
        minimumSize: const Size.fromHeight(46),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      );

  Widget _panel({required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _accountPanel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _accountBorder),
        ),
        child: child,
      );

  Widget _pill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
      );

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 122,
              child: Text(
                label,
                style: const TextStyle(color: _accountMuted, fontSize: 12),
              ),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _divider() => const Divider(height: 1, color: _accountBorder);
}

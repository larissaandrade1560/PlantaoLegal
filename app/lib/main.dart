import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import 'firebase_options.dart';
import 'models/employee.dart';
import 'models/jornada.dart';
import 'models/plantao.dart';
import 'models/user_profile.dart';
import 'models/work_contract.dart';
import 'screens/account_page.dart';
import 'screens/contracts_page.dart';
import 'screens/employee_management_page.dart';
import 'screens/profile_access_page.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/widgets/exhaustion_forecast_card.dart';
import 'services/battery_service.dart';
import 'services/contract_repository.dart';
import 'services/csv_exporter.dart';
import 'services/employee_repository.dart';
import 'services/hospital_directory_repository.dart';
import 'services/night_hours_calculator.dart';
import 'services/notification_service.dart';
import 'services/plantao_repository.dart';
import 'services/report_export_service.dart';
import 'services/schedule_validation_service.dart';
import 'services/shift_time_calculator.dart';
import 'services/sync_queue_service.dart';
import 'services/user_profile_repository.dart';
import 'services/workload_calculator.dart';

const _backgroundColor = Color(0xFF0B0F14);
const _panelColor = Color(0xFF141920);
const _panelBorderColor = Color(0xFF252D38);
const _mutedColor = Color(0xFF8A95A5);
const _blueColor = Color(0xFF589CFF);
const _blueSurfaceColor = Color(0xFF15253A);
const _orangeColor = Color(0xFFE88542);
const _amberColor = Color(0xFFD9A63B);
const _greenColor = Color(0xFF34C77B);
const _greenButtonColor = Color(0xFF2E7D32);
const _greenSurfaceColor = Color(0xFF10241A);
const _greenBorderColor = Color(0xFF214D34);
const _redColor = Color(0xFFE5484D);
const _redSurfaceColor = Color(0xFF2A1417);
const _redBorderColor = Color(0xFF5C2328);

const double _weeklySafeLimitHours = weeklySafeLimitHours;

String _formatCompactHours(double hours) => formatCompactHours(hours);

/// Explica por que a bateria caiu além das horas (aditivo: noturno,
/// descanso entre jornadas, dias consecutivos e duração do plantão).
String _fatigueSummary(FatigueBreakdown fatigue) {
  final parts = <String>[];
  if (fatigue.nightPenalty > 0) {
    parts.add('noturno +${formatCompactHours(fatigue.nightPenalty)}');
  }
  if (fatigue.shortRestPenalty > 0) {
    parts.add(
      'descanso < 11h +${formatCompactHours(fatigue.shortRestPenalty)}',
    );
  }
  if (fatigue.consecutivePenalty > 0) {
    parts.add(
      '${fatigue.maxConsecutiveDays} dias seguidos '
      '+${formatCompactHours(fatigue.consecutivePenalty)}',
    );
  }
  if (fatigue.longShiftPenalty > 0) {
    parts.add('plantão > 12h +${formatCompactHours(fatigue.longShiftPenalty)}');
  }
  return 'Desgaste extra: ${parts.join(' • ')}';
}

String _formatHoursAndMinutes(double hours) {
  final totalMinutes = (hours * 60).round();
  if (totalMinutes <= 0) return '0h';
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  if (m == 0) return '${h}h';
  if (h == 0) return '${m}min';
  return '${h}h ${m}min';
}

String _capitalize(String text) {
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}

String _formatHeaderDate(DateTime date) {
  final weekday = _capitalize(
    DateFormat('EEE', 'pt_BR').format(date).replaceAll('.', ''),
  );
  final day = DateFormat('dd', 'pt_BR').format(date);
  final month = _capitalize(
    DateFormat('MMM', 'pt_BR').format(date).replaceAll('.', ''),
  );
  return '$weekday $day $month';
}

DateTime _weekStartFor(DateTime date) => weekStartForDate(date);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  Intl.defaultLocale = 'pt_BR';
  try {
    await LocalNotificationService.instance.initialize();
  } catch (error) {
    debugPrint('Falha ao inicializar notificações locais: $error');
  }
  FirebaseAuth? auth;
  FirebaseFirestore? firestore;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    auth = FirebaseAuth.instance;
    firestore = FirebaseFirestore.instance;
  } catch (error) {
    debugPrint('Falha ao inicializar Firebase: $error');
  }
  runApp(
    ProviderScope(
      child: PlantaoLegalApp(auth: auth, firestore: firestore),
    ),
  );
}

class PlantaoLegalApp extends StatelessWidget {
  const PlantaoLegalApp({
    super.key,
    required this.auth,
    required this.firestore,
  });

  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Plantão Legal',
      debugShowCheckedModeBanner: false,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'monospace',
        scaffoldBackgroundColor: _backgroundColor,
        colorScheme: const ColorScheme.dark(
          primary: _blueColor,
          secondary: _greenColor,
          surface: _panelColor,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: _backgroundColor,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontFamily: 'monospace',
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _panelColor,
          labelStyle: const TextStyle(color: _mutedColor, fontSize: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _panelBorderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _blueColor),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: _backgroundColor,
          surfaceTintColor: Colors.transparent,
          indicatorColor: _blueSurfaceColor,
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected ? _blueColor : _mutedColor,
              size: 20,
            );
          }),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 10,
              fontFamily: 'monospace',
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? _blueColor : _mutedColor,
            );
          }),
        ),
      ),
      home: LoginPage(auth: auth, firestore: firestore),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.auth, required this.firestore});

  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _login() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.auth == null) {
        setState(() {
          _error =
              'Autenticação indisponível: o Firebase não foi inicializado.';
        });
        return;
      }
      await widget.auth!.signInWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      _openMainPage();
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? 'Não foi possível entrar.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openMainPage() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MainPage(auth: widget.auth, firestore: widget.firestore),
      ),
    );
  }

  void _openRegistrationPage() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            RegistrationPage(auth: widget.auth, firestore: widget.firestore),
      ),
    );
  }

  Future<void> _openPasswordResetDialog() async {
    final resetEmailController = TextEditingController(
      text: _email.text.trim(),
    );
    String? dialogError;
    var sending = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: _panelColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: _panelBorderColor),
          ),
          title: const Text(
            'Redefinir senha',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Informe o e-mail da sua conta para receber o link de redefinição de senha.',
                style: TextStyle(color: _mutedColor, fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: resetEmailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'E-mail cadastrado',
                  prefixIcon: const Icon(Icons.email_outlined),
                  filled: true,
                  fillColor: _backgroundColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: _panelBorderColor),
                  ),
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(
                  dialogError!,
                  style: const TextStyle(color: _redColor, fontSize: 11),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: sending ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _blueColor,
                foregroundColor: _backgroundColor,
              ),
              onPressed: sending
                  ? null
                  : () async {
                      final email = resetEmailController.text.trim();
                      final validation = _validateEmail(email);
                      if (validation != null) {
                        setDialogState(() => dialogError = validation);
                        return;
                      }
                      if (widget.auth == null) {
                        setDialogState(() {
                          dialogError = 'Recuperação indisponível: o Firebase não foi inicializado.';
                        });
                        return;
                      }
                      setDialogState(() {
                        sending = true;
                        dialogError = null;
                      });
                      try {
                        await widget.auth!.sendPasswordResetEmail(email: email);
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: _greenButtonColor,
                            content: Text(
                              'Link de redefinição enviado para $email. Verifique sua caixa de entrada e spam.',
                            ),
                          ),
                        );
                      } on FirebaseAuthException catch (e) {
                        setDialogState(() {
                          sending = false;
                          dialogError = e.message ?? 'Não foi possível enviar o e-mail de redefinição.';
                        });
                      }
                    },
              child: sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Enviar link'),
            ),
          ],
        ),
      ),
    );
    resetEmailController.dispose();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _PlantaoShieldLogo(size: 156)),
                  const SizedBox(height: 8),
                  const Text(
                    'PLANTÃO LEGAL',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.8,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'CONTROLE SUA JORNADA COM SEGURANÇA',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _mutedColor,
                      fontSize: 9,
                      letterSpacing: 0.9,
                    ),
                  ),
                  if (widget.auth == null) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Firebase não inicializado. Não é possível autenticar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _mutedColor, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          controller: _email,
                          label: 'E-mail',
                          icon: Icons.email_outlined,
                          textInputAction: TextInputAction.next,
                          validator: _validateEmail,
                        ),
                        const SizedBox(height: 12),
                        _field(
                          controller: _password,
                          label: 'Senha',
                          icon: Icons.lock_outline,
                          obscure: true,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: _loading ? null : (_) => _login(),
                          validator: (value) => (value == null || value.isEmpty)
                              ? 'Informe sua senha.'
                              : null,
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _loading
                                ? null
                                : _openPasswordResetDialog,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Esqueci minha senha',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: const TextStyle(color: Color(0xFFFF8A91)),
                          ),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _loading ? null : _login,
                          style: FilledButton.styleFrom(
                            backgroundColor: _blueColor,
                            foregroundColor: _backgroundColor,
                            minimumSize: const Size.fromHeight(46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            textStyle: const TextStyle(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('ENTRAR'),
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: _loading ? null : _openRegistrationPage,
                          child: const Text('Criar conta'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required FormFieldValidator<String> validator,
    bool obscure = false,
    TextInputAction? textInputAction,
    ValueChanged<String>? onFieldSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      keyboardType: obscure ? TextInputType.text : TextInputType.emailAddress,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: _panelColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _panelBorderColor),
        ),
      ),
    );
  }
}

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({
    super.key,
    required this.auth,
    required this.firestore,
  });

  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

const _regCustomHospitalOption = '__reg_custom_hospital__';

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _customHospital = TextEditingController();
  final _roleController = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  List<HospitalAccount> _hospitals = const [];
  String _selectedHospitalId = _regCustomHospitalOption;
  String _scale = hospitalWorkScales.first;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHospitals();
  }

  Future<void> _loadHospitals() async {
    try {
      final hospitals = await HospitalDirectoryRepository(
        firestore: widget.firestore,
      ).loadAll();
      if (!mounted) return;
      setState(() {
        _hospitals = hospitals;
        if (hospitals.isNotEmpty &&
            _selectedHospitalId == _regCustomHospitalOption &&
            _customHospital.text.trim().isEmpty) {
          _selectedHospitalId = hospitals.first.id;
        }
      });
    } catch (_) {
      // Continua permitindo local avulso se o catálogo ainda estiver vazio.
    }
  }

  bool get _isRegisteringAdmin => isDefaultAdminEmail(_email.text);

  HospitalAccount? get _selectedHospital {
    for (final hospital in _hospitals) {
      if (hospital.id == _selectedHospitalId) return hospital;
    }
    return null;
  }

  Jornada _jornadaForScale(String scale) {
    switch (scale) {
      case '12x36':
        return const Jornada(scale: '12x36', dailyHours: 12, weeklyHours: 42);
      case '5x2':
        return const Jornada(scale: '5x2', dailyHours: 8, weeklyHours: 40);
      case '6x1':
        return const Jornada(scale: '6x1', dailyHours: 7.5, weeklyHours: 44);
      case '4x2':
        return const Jornada(scale: '4x2', dailyHours: 12, weeklyHours: 48);
      default:
        return const Jornada(
          scale: 'Personalizada',
          dailyHours: 12,
          weeklyHours: 36,
        );
    }
  }

  Future<void> _createAccount() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (widget.auth == null) {
      setState(() {
        _error = 'Cadastro indisponível no modo demonstrativo. Configure o Firebase para criar uma conta.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final credential = await widget.auth!.createUserWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      final user = credential.user;
      final firestore = widget.firestore;
      if (user == null || firestore == null) {
        throw StateError('Firebase Auth ou Firestore não está disponível.');
      }
      final trimmedName = _name.text.trim();
      final userEmail = user.email ?? _email.text.trim().toLowerCase();
      final creatingAdmin = isDefaultAdminEmail(userEmail);
      await user.updateDisplayName(trimmedName);

      try {
        await firestore.collection('usuarios').doc(user.uid).set({
          'uid': user.uid,
          'nome': trimmedName,
          'email': userEmail,
          'role': 'pessoal',
          'status': 'pending',
          'employeeId': null,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } on FirebaseException {
        // Continua usando persistência local se as regras do Firestore estiverem restritas.
      }

      await UserProfileRepository(firestore).upsertLocalProfile(
        UserProfile(
          uid: user.uid,
          name: trimmedName,
          email: userEmail,
          role: creatingAdmin ? 'adm' : 'pessoal',
          status: creatingAdmin ? 'active' : 'pending',
          employeeId: null,
        ),
        preserveOverride: creatingAdmin,
      );

      if (!creatingAdmin) {
        final selectedHospital = _selectedHospital;
        final institutionName = selectedHospital != null
            ? selectedHospital.name
            : _customHospital.text.trim();
        final typedRole = _roleController.text.trim();
        final jornada = _jornadaForScale(_scale);
        final employee = Employee(
          id: user.uid,
          name: trimmedName,
          email: userEmail,
          role: typedRole,
          department: institutionName,
          hireDate: DateTime.now(),
          active: true,
          jornada: jornada,
        );
        await EmployeeRepository(
          firestore: firestore,
          auth: widget.auth,
        ).upsertLocal(employee);

        await const ContractRepository().upsert(
          WorkContract(
            id: 'default-${user.uid}',
            employeeId: user.uid,
            institution: institutionName,
            hospitalId: selectedHospital?.id,
            role: typedRole,
            dailyHours: jornada.dailyHours,
            weeklyLimitHours: jornada.weeklyHours,
            active: true,
          ),
        );
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              MainPage(auth: widget.auth, firestore: widget.firestore),
        ),
      );
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? 'Não foi possível criar a conta.');
    } on FirebaseException catch (e) {
      setState(
        () => _error =
            'A conta foi criada, mas o perfil não foi salvo: ${e.message ?? e.code}',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _customHospital.dispose();
    _roleController.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _isRegisteringAdmin;
    final isCustomHospital = _selectedHospitalId == _regCustomHospitalOption;

    return Scaffold(
      appBar: AppBar(title: const Text('Criar conta')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      isAdmin
                          ? Icons.admin_panel_settings_outlined
                          : Icons.person_add_alt_1,
                      size: 48,
                      color: isAdmin ? _amberColor : _blueColor,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Crie sua conta',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _field(
                      controller: _name,
                      label: 'Nome',
                      icon: Icons.person_outline,
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                          ? 'Informe seu nome.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _field(
                      controller: _email,
                      label: 'E-mail',
                      icon: Icons.email_outlined,
                      onChanged: (_) => setState(() {}),
                      validator: _validateEmail,
                    ),
                    if (isAdmin) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF241D10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _amberColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              size: 16,
                              color: _amberColor,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Conta ADM padrão detectada — acesso administrativo será liberado automaticamente para gerenciar hospitais (RH) e contas.',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedHospitalId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Hospital / Local',
                          prefixIcon: Icon(Icons.local_hospital_outlined),
                        ),
                        items: [
                          ..._hospitals.map(
                            (hospital) => DropdownMenuItem(
                              value: hospital.id,
                              child: Text(
                                hospital.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const DropdownMenuItem(
                            value: _regCustomHospitalOption,
                            child: Text('Outro local (avulso)'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _selectedHospitalId = value);
                          }
                        },
                      ),
                      if (_hospitals.isEmpty) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Nenhum hospital (RH) liberado pelo ADM ainda. Informe um local avulso abaixo ou peça ao ADM para liberar o hospital.',
                          style: TextStyle(color: _mutedColor, fontSize: 10),
                        ),
                      ],
                      if (isCustomHospital) ...[
                        const SizedBox(height: 12),
                        _field(
                          controller: _customHospital,
                          label: 'Nome do local avulso',
                          icon: Icons.apartment_outlined,
                          validator: (value) =>
                              (value == null || value.trim().length < 2)
                              ? 'Informe o nome do hospital ou local.'
                              : null,
                        ),
                      ],
                      const SizedBox(height: 12),
                      _field(
                        controller: _roleController,
                        label: 'Cargo / Função',
                        icon: Icons.badge_outlined,
                        validator: (value) =>
                            (value == null || value.trim().length < 2)
                            ? 'Informe seu cargo ou função neste local.'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _scale,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Escala',
                          prefixIcon: Icon(Icons.event_repeat),
                        ),
                        items: hospitalWorkScales
                            .map(
                              (scale) => DropdownMenuItem(
                                value: scale,
                                child: Text(scale),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) setState(() => _scale = value);
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    _field(
                      controller: _password,
                      label: 'Senha',
                      icon: Icons.lock_outline,
                      obscure: true,
                      validator: (value) => (value == null || value.length < 6)
                          ? 'A senha deve ter pelo menos 6 caracteres.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _field(
                      controller: _confirmPassword,
                      label: 'Confirmar senha',
                      icon: Icons.lock_reset_outlined,
                      obscure: true,
                      validator: (value) => value != _password.text
                          ? 'As senhas não conferem.'
                          : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: const TextStyle(color: Color(0xFFFF8A91)),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _loading ? null : _createAccount,
                      style: FilledButton.styleFrom(
                        backgroundColor: _blueColor,
                        foregroundColor: _backgroundColor,
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _loading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('CRIAR CONTA'),
                    ),
                    TextButton(
                      onPressed: _loading ? null : () => Navigator.pop(context),
                      child: const Text('Já tenho conta'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required FormFieldValidator<String> validator,
    bool obscure = false,
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      onChanged: onChanged,
      keyboardType: label == 'E-mail'
          ? TextInputType.emailAddress
          : TextInputType.text,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: _panelColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _panelBorderColor),
        ),
      ),
    );
  }
}

String? _validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Informe seu e-mail.';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Informe um e-mail válido.';
  }
  return null;
}

enum _SecondaryView { none, account, contracts, access, rhAddShift }

class MainPage extends StatefulWidget {
  const MainPage({
    super.key,
    required this.auth,
    required this.firestore,
    this.initialProfile,
    this.initialEmployees,
    this.initialRecords,
    this.initialContracts,
  });

  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;
  final UserProfile? initialProfile;
  final List<Employee>? initialEmployees;
  final List<Plantao>? initialRecords;
  final List<WorkContract>? initialContracts;

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _index = 0;
  _SecondaryView _secondaryView = _SecondaryView.none;
  late final PlantaoRepository _repository = PlantaoRepository(
    firestore: widget.firestore,
    auth: widget.auth,
    syncQueue: SyncQueueService.instance,
    isWifiAvailable: () => _isWifi,
  );
  late final EmployeeRepository _employeeRepository = EmployeeRepository(
    firestore: widget.firestore,
    auth: widget.auth,
  );
  late final ContractRepository _contractRepository = ContractRepository(
    firestore: widget.firestore,
    auth: widget.auth,
    syncQueue: SyncQueueService.instance,
    isWifiAvailable: () => _isWifi,
  );
  late final HospitalDirectoryRepository _hospitalDirectory =
      HospitalDirectoryRepository(firestore: widget.firestore);
  List<Plantao> _records = [];
  List<Employee> _employees = [];
  List<WorkContract> _contracts = [];
  List<HospitalAccount> _hospitals = [];
  Employee? _contractsTargetEmployee;
  String? _preferredContractId;
  UserProfile? _profile;
  bool _profileLoading = true;
  String? _profileError;
  bool _employeesLoading = true;
  String? _employeeLoadError;
  bool _isWifi = kIsWeb;
  bool? _firestoreNetworkEnabled;
  bool _dailyOverloadAlertActive = false;
  int _pendingSyncCount = 0;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  @override
  void initState() {
    super.initState();
    if (widget.initialProfile != null) {
      _profile = widget.initialProfile;
      _employees = List<Employee>.from(widget.initialEmployees ?? const []);
      _records = List<Plantao>.from(widget.initialRecords ?? const []);
      _contracts = List<WorkContract>.from(widget.initialContracts ?? const []);
      _profileLoading = false;
      _employeesLoading = false;
      _syncLocalNotifications();
    } else {
      _loadProfile();
    }
    _loadHospitals();
    _initConnectivity();
    _refreshPendingSyncCount();
  }

  Future<void> _refreshPendingSyncCount() async {
    try {
      final count = await SyncQueueService.instance.pendingCount();
      if (mounted) setState(() => _pendingSyncCount = count);
    } catch (_) {
      // Ignora em ambientes de teste sem SharedPreferences inicializado.
    }
  }

  Future<void> _drainSyncQueueIfWifi() async {
    if (!_isWifi ||
        widget.firestore == null ||
        widget.auth?.currentUser == null) {
      await _refreshPendingSyncCount();
      return;
    }
    try {
      final result = await SyncQueueService.instance.drain(
        canSync: _isWifi,
        executor: (item) async {
          if (item.entityType == SyncEntityType.plantao) {
            await _repository.executeQueuedItem(item);
          } else if (item.entityType == SyncEntityType.contract) {
            await _contractRepository.executeQueuedItem(item);
          }
        },
      );
      if (mounted) setState(() => _pendingSyncCount = result.remaining);
    } catch (_) {
      await _refreshPendingSyncCount();
    }
  }

  Future<void> _syncLocalNotifications() async {
    final profile = _profile;
    if (profile == null || !profile.isReady || !profile.isPersonal) return;
    try {
      final state = await LocalNotificationService.instance.syncForEmployee(
        employeeId: profile.effectiveEmployeeId,
        records: _records,
      );
      if (mounted) {
        setState(
          () => _dailyOverloadAlertActive = state.dailyOverloadAlertActive,
        );
      }
    } catch (_) {
      // Mantém app funcional mesmo em ambientes sem suporte a notificações nativas.
    }
  }

  Future<void> _loadHospitals() async {
    try {
      final hospitals = await _hospitalDirectory.loadAll();
      if (mounted) setState(() => _hospitals = hospitals);
    } catch (_) {
      // Ignora em ambientes de teste sem SharedPreferences inicializado.
    }
  }

  Future<void> _initConnectivity() async {
    try {
      final initial = await Connectivity().checkConnectivity();
      if (mounted) await _updateConnectivity(initial);
    } catch (_) {
      // Ignora em ambientes de teste sem plugin de conectividade.
    }
    try {
      _connectivity = Connectivity().onConnectivityChanged.listen(
        (results) => _updateConnectivity(results),
      );
    } catch (_) {
      // Ignora em ambientes de teste sem plugin de conectividade.
    }
  }

  Future<void> _loadProfile() async {
    final auth = widget.auth;
    final firestore = widget.firestore;
    final user = auth?.currentUser;
    if (auth == null && firestore == null) {
      setState(() {
        _profile = const UserProfile(
          uid: 'demo',
          name: 'Demonstração',
          email: '',
          role: 'rh',
          status: 'active',
          employeeId: null,
        );
        _profileLoading = false;
      });
      await _load();
      await _loadEmployees();
      return;
    }
    if (auth == null || firestore == null || user == null) {
      setState(() {
        _profileError = 'Não foi possível validar o perfil da conta.';
        _profileLoading = false;
      });
      return;
    }

    try {
      final profile = await UserProfileRepository(firestore).loadOrCreate(user);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _profileLoading = false;
      });
      if (profile.isReady) {
        await _load();
        await _loadEmployees();
        await _loadHospitals();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _profileError = 'Não foi possível carregar o perfil: $error';
        _profileLoading = false;
      });
    }
  }

  Future<void> _load() async {
    final profile = _profile;
    if (profile == null || !profile.isReady) return;
    final canReadAll = profile.isRh || profile.isAdmin;
    try {
      final records = await _repository.load(
        isRh: canReadAll,
        employeeId: canReadAll ? null : profile.effectiveEmployeeId,
      );
      if (mounted) setState(() => _records = records);
      await _syncLocalNotifications();
    } catch (error) {
      if (mounted) {
        setState(
          () => _profileError = 'Não foi possível carregar plantões: $error',
        );
      }
    }
  }

  Future<void> _loadEmployees() async {
    try {
      final profile = _profile;
      if (profile == null || !profile.isReady) return;
      final canReadAll = profile.isRh || profile.isAdmin;
      var employees = await _employeeRepository.load(
        employeeId: canReadAll ? null : profile.effectiveEmployeeId,
      );
      if (canReadAll && widget.firestore != null) {
        final syncResult = await UserProfileRepository(widget.firestore)
            .syncFromFirebase();
        final existingIds = employees.map((e) => e.id).toSet();
        final existingEmails = employees
            .map((e) => e.email.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        final merged = List<Employee>.from(employees);
        for (final account in syncResult.profiles) {
          if (account.isAdmin || account.isRh) continue;
          final empId = account.effectiveEmployeeId;
          final lowerEmail = account.email.trim().toLowerCase();
          if (existingIds.contains(empId) ||
              (lowerEmail.isNotEmpty && existingEmails.contains(lowerEmail))) {
            continue;
          }
          existingIds.add(empId);
          if (lowerEmail.isNotEmpty) existingEmails.add(lowerEmail);
          merged.add(
            Employee(
              id: empId,
              name: account.name.trim().isNotEmpty
                  ? account.name.trim()
                  : (account.email.isNotEmpty ? account.email : 'Usuário'),
              email: account.email,
              role: 'Plantonista',
              department: 'Não vinculado',
              hireDate: DateTime.now(),
              active: !account.isDisabled,
            ),
          );
        }
        employees = merged;
        await _loadHospitals();
      }
      if (profile.isPersonal && employees.isEmpty) {
        final fallback = Employee(
          id: profile.effectiveEmployeeId,
          name: profile.name.trim().isNotEmpty
              ? profile.name.trim()
              : (profile.email.isNotEmpty ? profile.email : 'Plantonista'),
          email: profile.email,
          role: 'Médico plantonista',
          department: 'Hospital Principal',
          hireDate: DateTime.now(),
          active: true,
          jornada: const Jornada(
            scale: '12x36',
            dailyHours: 12,
            weeklyHours: 42,
          ),
        );
        await _employeeRepository.upsertLocal(fallback);
        employees = [fallback];
      }
      if (!mounted) return;
      setState(() {
        _employees = employees;
        _employeesLoading = false;
        _employeeLoadError = null;
      });
      await _loadContracts(employees);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _employeesLoading = false;
        _employeeLoadError = 'Não foi possível carregar a equipe: $error';
      });
    }
  }

  Future<void> _loadContracts(List<Employee> employees) async {
    try {
      final contracts = await _contractRepository.ensureDefaultContracts(
        employees,
      );
      if (mounted) setState(() => _contracts = contracts);
    } catch (_) {
      // Mantém lista atual caso o armazenamento local não esteja disponível.
    }
  }

  Future<void> _saveContract(WorkContract contract) async {
    try {
      final updated = await _contractRepository.upsert(contract);
      if (mounted) setState(() => _contracts = updated);
    } catch (_) {
      setState(() {
        final next = List<WorkContract>.from(_contracts);
        final index = next.indexWhere((item) => item.id == contract.id);
        if (index == -1) {
          next.insert(0, contract);
        } else {
          next[index] = contract;
        }
        _contracts = next;
      });
    }
    await _refreshPendingSyncCount();
  }

  Future<void> _toggleContractActive(WorkContract contract, bool active) async {
    try {
      final updated = await _contractRepository.setActive(contract.id, active);
      if (mounted) setState(() => _contracts = updated);
    } catch (_) {
      setState(() {
        _contracts = _contracts
            .map(
              (item) =>
                  item.id == contract.id ? item.copyWith(active: active) : item,
            )
            .toList();
      });
    }
    await _refreshPendingSyncCount();
  }

  Future<void> _deleteContract(WorkContract contract) async {
    try {
      final updated = await _contractRepository.delete(contract.id);
      if (mounted) {
        setState(() {
          _contracts = updated;
          if (_preferredContractId == contract.id) {
            _preferredContractId = null;
          }
        });
      }
    } catch (_) {
      setState(() {
        _contracts = _contracts
            .where((item) => item.id != contract.id)
            .toList();
        if (_preferredContractId == contract.id) {
          _preferredContractId = null;
        }
      });
    }
    await _refreshPendingSyncCount();
  }

  Future<void> _updateConnectivity(List<ConnectivityResult> results) async {
    if (kIsWeb) {
      final online = !results.contains(ConnectivityResult.none);
      if (mounted) setState(() => _isWifi = online);
      if (online) await _drainSyncQueueIfWifi();
      return;
    }
    final wifi = results.contains(ConnectivityResult.wifi);
    if (mounted) setState(() => _isWifi = wifi);
    final firestore = widget.firestore;
    if (firestore == null) {
      await _refreshPendingSyncCount();
      return;
    }
    if (_firestoreNetworkEnabled != wifi) {
      _firestoreNetworkEnabled = wifi;
      if (wifi) {
        await firestore.enableNetwork();
      } else {
        await firestore.disableNetwork();
      }
    }
    if (wifi) {
      await _drainSyncQueueIfWifi();
    } else {
      await _refreshPendingSyncCount();
    }
  }

  @override
  void dispose() {
    _connectivity?.cancel();
    super.dispose();
  }

  Future<void> _save(Plantao record) async {
    final profile = _profile;
    if (profile == null || !profile.isReady) {
      throw StateError('A conta ainda não tem acesso para registrar plantões.');
    }
    if (profile.isPersonal &&
        record.employeeId != profile.effectiveEmployeeId) {
      throw StateError(
        'Você só pode registrar plantões para seu próprio perfil.',
      );
    }
    await _repository.save(record);
    setState(() {
      _records.removeWhere((item) => item.id == record.id);
      _records.add(record);
      _records.sort((a, b) => b.date.compareTo(a.date));
    });
    await _syncLocalNotifications();
    await _refreshPendingSyncCount();
  }

  Future<void> _delete(Plantao record) async {
    final profile = _profile;
    if (profile == null || !profile.isReady) {
      throw StateError('A conta não tem permissão para remover plantões.');
    }
    if (profile.isPersonal &&
        record.employeeId != null &&
        record.employeeId != profile.effectiveEmployeeId) {
      throw StateError('Você só pode remover seus próprios plantões.');
    }
    await _repository.archive(record.id);
    setState(() {
      _records.removeWhere((item) => item.id == record.id);
    });
    await _syncLocalNotifications();
    await _refreshPendingSyncCount();
  }

  Future<void> _openEditShift(Plantao record) async {
    final profile = _profile;
    if (profile == null || !profile.isReady) return;
    final isRh = profile.isRh;
    final isAdmin = profile.isAdmin;
    final scopedEmployees = isRh
        ? _employeesForHospital(profile)
        : (isAdmin ? _eligibleEmployees : _employees);
    final scopedContracts = isRh
        ? _contractsForHospital(profile)
        : (isAdmin
              ? _contracts
              : _contracts
                    .where((c) => c.employeeId == profile.effectiveEmployeeId)
                    .toList());

    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (editContext) => Scaffold(
          appBar: AppBar(title: const Text('Editar plantão')),
          body: SafeArea(
            child: _responsiveFrame(
              child: AddPlantaoPage(
                editingRecord: record,
                isRh: isRh || isAdmin,
                lockedEmployeeId: profile.isPersonal
                    ? profile.effectiveEmployeeId
                    : null,
                employees: scopedEmployees,
                contracts: scopedContracts,
                existingRecords: _records,
                employeesLoading: _employeesLoading,
                employeeLoadError: _employeeLoadError,
                onSave: _save,
                onSavedSuccess: () {
                  if (editContext.mounted) Navigator.pop(editContext);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _panelColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _panelBorderColor),
        ),
        title: const Text('Desconectar da conta?'),
        content: const Text(
          'Você precisará informar e-mail e senha novamente para entrar.',
          style: TextStyle(color: _mutedColor, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _redColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desconectar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await LocalNotificationService.instance.cancelAllScheduled();
    await widget.auth?.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) =>
            LoginPage(auth: widget.auth, firestore: widget.firestore),
      ),
      (_) => false,
    );
  }

  Employee? get _linkedEmployee {
    final profile = _profile;
    if (profile == null || !profile.isPersonal) return null;
    final employeeId = profile.effectiveEmployeeId;
    for (final employee in _employees) {
      if (employee.id == employeeId) return employee;
    }
    return null;
  }

  String _resolvedHospitalIdFor(UserProfile rhProfile) {
    final normalizedName = rhProfile.hospitalName.trim().toLowerCase();
    for (final hospital in _hospitals) {
      if (hospital.effectiveRhUid == rhProfile.uid ||
          hospital.id == rhProfile.uid) {
        return hospital.id;
      }
    }
    if (normalizedName.isNotEmpty) {
      for (final hospital in _hospitals) {
        if (hospital.name.trim().toLowerCase() == normalizedName) {
          return hospital.id;
        }
      }
    }
    return rhProfile.uid;
  }

  List<WorkContract> _contractsForHospital(UserProfile rhProfile) {
    final resolvedHospitalId = _resolvedHospitalIdFor(rhProfile);
    return _contracts
        .where(
          (contract) =>
              contract.matchesHospital(
                hospitalId: resolvedHospitalId,
                hospitalName: rhProfile.hospitalName,
              ) ||
              (resolvedHospitalId != rhProfile.uid &&
                  contract.matchesHospital(
                    hospitalId: rhProfile.uid,
                    hospitalName: rhProfile.hospitalName,
                  )),
        )
        .toList();
  }

  List<Plantao> _recordsForHospital(UserProfile rhProfile) {
    final hospitalContractIds = _contractsForHospital(rhProfile)
        .map((c) => c.id)
        .toSet();
    final normalizedName = rhProfile.hospitalName.trim().toLowerCase();
    return _records.where((record) {
      if (record.contractId != null &&
          hospitalContractIds.contains(record.contractId)) {
        return true;
      }
      return (record.contractName ?? '').trim().toLowerCase() == normalizedName;
    }).toList();
  }

  Set<String> get _nonEmployeeAccountIds {
    final ids = <String>{};
    for (final hospital in _hospitals) {
      ids.add(hospital.id);
      final rhUid = hospital.effectiveRhUid;
      if (rhUid != null && rhUid.isNotEmpty) {
        ids.add(rhUid);
      }
    }
    final profile = _profile;
    if (profile != null && (profile.isRh || profile.isAdmin)) {
      ids.add(profile.uid);
    }
    return ids;
  }

  bool _isExcludedStaffEmployee(Employee employee) =>
      isDefaultAdminEmail(employee.email) ||
      _nonEmployeeAccountIds.contains(employee.id);

  List<Employee> get _eligibleEmployees =>
      _employees.where((e) => !_isExcludedStaffEmployee(e)).toList();

  List<Employee> _employeesForHospital(UserProfile rhProfile) {
    final hospitalContracts = _contractsForHospital(rhProfile);
    final hospitalRecords = _recordsForHospital(rhProfile);
    final normalizedName = rhProfile.hospitalName.trim().toLowerCase();
    final eligible = _eligibleEmployees
        .where((employee) => employee.id != rhProfile.uid)
        .toList();
    final matched = eligible.where((employee) {
      if (hospitalContracts.any((c) => c.employeeId == employee.id)) {
        return true;
      }
      if (hospitalRecords.any((r) => r.employeeId == employee.id)) {
        return true;
      }
      return employee.department.trim().toLowerCase() == normalizedName;
    }).toList();
    // Em testes unitários legados sem contratos, preserva lista injetada (sem contas RH/ADM).
    if (matched.isEmpty &&
        widget.initialProfile != null &&
        _contracts.isEmpty &&
        _records.isEmpty) {
      return eligible;
    }
    return matched;
  }

  List<Plantao> _weekRecordsFrom(List<Plantao> source) {
    final weekStart = _weekStartFor(DateTime.now());
    final weekEnd = weekStart.add(const Duration(days: 7));
    return source.where((item) {
      final day = DateTime(item.date.year, item.date.month, item.date.day);
      return !day.isBefore(weekStart) && day.isBefore(weekEnd);
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  List<Plantao> get _currentWeekRecords => _weekRecordsFrom(_records);

  double get _weeklyHours => _currentWeekRecords.fold(
    0.0,
    (total, item) => total + item.effectiveHours,
  );

  void _selectTab(int tabIndex) {
    setState(() {
      _secondaryView = _SecondaryView.none;
      _index = tabIndex;
    });
  }

  void _openSecondary(_SecondaryView view) {
    setState(() => _secondaryView = view);
  }

  Widget _buildAppBarTitle(UserProfile profile) {
    final nowLabel = _formatHeaderDate(DateTime.now());
    if (_secondaryView == _SecondaryView.account) {
      return _headerTitle('PERFIL', 'Conta');
    }
    if (_secondaryView == _SecondaryView.contracts) {
      if ((profile.isRh || profile.isAdmin) &&
          _contractsTargetEmployee != null) {
        return _headerTitle('CONTRATOS', _contractsTargetEmployee!.name);
      }
      return _headerTitle('VÍNCULOS', 'Meus Trabalhos');
    }
    if (_secondaryView == _SecondaryView.access) {
      return _headerTitle('ADMINISTRAÇÃO', 'Hospitais e Acessos');
    }
    if (_secondaryView == _SecondaryView.rhAddShift) {
      return _headerTitle(
        'REGISTRO • ${profile.hospitalName.toUpperCase()}',
        'Novo Plantão',
      );
    }

    if (profile.isAdmin) {
      switch (_index) {
        case 0:
          return _headerTitle('PLANTÃO LEGAL • ADM', nowLabel);
        case 1:
          return _headerTitle('ADMINISTRAÇÃO', 'Hospitais e Acessos');
        default:
          return _headerTitle('ADMINISTRAÇÃO', 'Equipe Geral');
      }
    }

    if (profile.isRh) {
      final hospitalTag = profile.hospitalName.toUpperCase();
      switch (_index) {
        case 0:
          return _headerTitle('RH • $hospitalTag', nowLabel);
        case 1:
          return _headerTitle(hospitalTag, 'Equipe');
        case 2:
          return _headerTitle(hospitalTag, 'Mensal');
        default:
          return _headerTitle(hospitalTag, 'Relatório');
      }
    }

    switch (_index) {
      case 0:
        return _headerTitle('PLANTÃO LEGAL', nowLabel);
      case 1:
        return _headerTitle('REGISTRO', 'Novo Plantão');
      case 2:
        return _headerTitle('HISTÓRICO', 'Visualização Mensal');
      default:
        return _headerTitle('RELATÓRIO', 'Exportar PDF');
    }
  }

  Widget _headerTitle(String eyebrow, String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        eyebrow,
        style: const TextStyle(
          color: _mutedColor,
          fontSize: 9,
          letterSpacing: 1.3,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 1),
      Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    ],
  );

  Widget _buildActiveBody(UserProfile profile) {
    final isAdmin = profile.isAdmin;
    final isRh = profile.isRh;

    if (_secondaryView == _SecondaryView.account) {
      return _responsiveFrame(
        child: AccountPage(
          profile: profile,
          linkedEmployee: _linkedEmployee,
          activeContractsCount: profile.isPersonal
              ? _contracts
                    .where(
                      (c) =>
                          c.active &&
                          c.employeeId == profile.effectiveEmployeeId,
                    )
                    .length
              : null,
          onSignOut: _confirmSignOut,
          onOpenContracts: profile.isPersonal
              ? () => _openSecondary(_SecondaryView.contracts)
              : null,
          onOpenAccess: isAdmin ? () => _selectTab(1) : null,
          onOpenTeam: isAdmin
              ? () => _selectTab(2)
              : (isRh ? () => _selectTab(1) : null),
        ),
      );
    }

    if (_secondaryView == _SecondaryView.contracts) {
      final targetEmployee = (isRh || isAdmin)
          ? _contractsTargetEmployee
          : _linkedEmployee;
      return _responsiveFrame(
        child: ContractsPage(
          employee: targetEmployee,
          contracts: _contracts,
          records: _records,
          hospitals: _hospitals,
          onSaveContract: _saveContract,
          onToggleContractActive: _toggleContractActive,
          onDeleteContract: _deleteContract,
        ),
      );
    }

    if (_secondaryView == _SecondaryView.access && isAdmin) {
      return _responsiveFrame(
        maxWidth: 680,
        child: ProfileAccessPage(
          repository: UserProfileRepository(widget.firestore),
          employees: _eligibleEmployees,
          currentUid: widget.auth?.currentUser?.uid ?? profile.uid,
          onProfilesUpdated: () {
            _loadHospitals();
            _loadEmployees();
          },
        ),
      );
    }

    if (_secondaryView == _SecondaryView.rhAddShift && (isRh || isAdmin)) {
      final scopedEmployees = isRh
          ? _employeesForHospital(profile)
          : _eligibleEmployees;
      final scopedContracts = isRh
          ? _contractsForHospital(profile)
          : _contracts;
      return _responsiveFrame(
        child: AddPlantaoPage(
          isRh: true,
          employees: scopedEmployees,
          contracts: scopedContracts,
          existingRecords: _records,
          initialContractId: _preferredContractId,
          employeesLoading: _employeesLoading,
          employeeLoadError: _employeeLoadError,
          onSave: _save,
          onSavedSuccess: () =>
              setState(() => _secondaryView = _SecondaryView.none),
        ),
      );
    }

    if (isAdmin) {
      final adminPages = [
        _responsiveFrame(
          child: AdmDashboardPage(
            hospitals: _hospitals,
            employees: _eligibleEmployees,
            records: _records,
            isWifi: _isWifi,
            onOpenAccess: () => _selectTab(1),
            onOpenTeam: () => _selectTab(2),
          ),
        ),
        _responsiveFrame(
          maxWidth: 680,
          child: ProfileAccessPage(
            repository: UserProfileRepository(widget.firestore),
            employees: _eligibleEmployees,
            currentUid: widget.auth?.currentUser?.uid ?? profile.uid,
            onProfilesUpdated: () {
              _loadHospitals();
              _loadEmployees();
            },
          ),
        ),
        _responsiveFrame(
          maxWidth: 680,
          child: EmployeeManagementPage(
            firestore: widget.firestore,
            auth: widget.auth,
            initialEmployees: _employees,
            excludedEmployeeIds: _nonEmployeeAccountIds,
            records: _records,
            contracts: _contracts,
            onSaveContract: _saveContract,
            onOpenEmployeeContracts: (employee) {
              setState(() {
                _contractsTargetEmployee = employee;
                _secondaryView = _SecondaryView.contracts;
              });
            },
            onEmployeesChanged: (employees) {
              setState(() {
                _employees = employees;
                _employeeLoadError = null;
              });
              _loadContracts(employees);
            },
          ),
        ),
      ];
      return adminPages[_index.clamp(0, adminPages.length - 1)];
    }

    if (isRh) {
      final hospitalEmployees = _employeesForHospital(profile);
      final hospitalContracts = _contractsForHospital(profile);
      final hospitalRecords = _recordsForHospital(profile);
      final hospitalWeekRecords = _weekRecordsFrom(hospitalRecords);

      final rhPages = [
        _responsiveFrame(
          child: RhDashboardPage(
            hospitalName: profile.hospitalName,
            employees: hospitalEmployees,
            records: hospitalRecords,
            allRecords: _records,
            contracts: hospitalContracts,
            weekRecords: hospitalWeekRecords,
            isWifi: _isWifi,
            canManageAccess: false,
            onRegisterShift: () => _openSecondary(_SecondaryView.rhAddShift),
            onOpenTeam: () => _selectTab(1),
            onOpenReport: () => _selectTab(3),
            onOpenAccess: () {},
          ),
        ),
        _responsiveFrame(
          maxWidth: 680,
          child: EmployeeManagementPage(
            firestore: widget.firestore,
            auth: widget.auth,
            initialEmployees: _employees,
            excludedEmployeeIds: _nonEmployeeAccountIds,
            hospitalId: _resolvedHospitalIdFor(profile),
            hospitalName: profile.hospitalName,
            records: _records,
            contracts: _contracts,
            onSaveContract: _saveContract,
            onEmployeesChanged: (employees) {
              setState(() {
                _employees = employees;
                _employeeLoadError = null;
              });
              _loadContracts(employees);
            },
          ),
        ),
        _responsiveFrame(
          child: MonthlyPage(
            records: hospitalRecords,
            employees: hospitalEmployees,
            contracts: hospitalContracts,
            isRh: true,
            onDelete: _delete,
            onEdit: _openEditShift,
          ),
        ),
        _responsiveFrame(
          child: ReportPage(
            records: hospitalRecords,
            employees: hospitalEmployees,
            contracts: hospitalContracts,
            isRh: true,
          ),
        ),
      ];
      return rhPages[_index.clamp(0, rhPages.length - 1)];
    }

    final employeeContracts = _contracts
        .where((contract) => contract.employeeId == profile.effectiveEmployeeId)
        .toList();

    final employeePages = [
      _responsiveFrame(
        child: SummaryPage(
          employeeId: profile.effectiveEmployeeId,
          records: _records,
          contracts: employeeContracts,
          weeklyHours: _weeklyHours,
          isWifi: _isWifi,
          pendingSyncCount: _pendingSyncCount,
          dailyOverloadAlertActive: _dailyOverloadAlertActive,
          onNewPlantao: () => _selectTab(1),
          onOpenMonth: () => _selectTab(2),
          onOpenReport: () => _selectTab(3),
          onOpenContracts: () => _openSecondary(_SecondaryView.contracts),
          onEditShift: _openEditShift,
          onLaunchShiftForContract: (contract) {
            setState(() {
              _preferredContractId = contract.id;
              _secondaryView = _SecondaryView.none;
              _index = 1;
            });
          },
        ),
      ),
      _responsiveFrame(
        child: AddPlantaoPage(
          isRh: false,
          lockedEmployeeId: profile.effectiveEmployeeId,
          employees: _employees,
          contracts: employeeContracts,
          existingRecords: _records,
          initialContractId: _preferredContractId,
          employeesLoading: _employeesLoading,
          employeeLoadError: _employeeLoadError,
          onSave: _save,
          onSavedSuccess: () => _selectTab(0),
        ),
      ),
      _responsiveFrame(
        child: MonthlyPage(
          records: _records,
          employees: _employees,
          contracts: employeeContracts,
          isRh: false,
          onDelete: _delete,
          onEdit: _openEditShift,
        ),
      ),
      _responsiveFrame(
        child: ReportPage(
          records: _records,
          employees: _employees,
          contracts: employeeContracts,
          isRh: false,
        ),
      ),
    ];
    return employeePages[_index.clamp(0, employeePages.length - 1)];
  }

  Widget _responsiveFrame({required Widget child, double maxWidth = 540}) =>
      Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final isReady = profile?.isReady ?? false;
    final isAdmin = profile?.isAdmin ?? false;
    final isRh = profile?.isRh ?? false;
    final isPersonal = profile?.isPersonal ?? false;
    final battery = calculateHumanBatterySnapshot(
      _weeklyHours,
      fatigue: isPersonal
          ? calculateWeeklyFatigue(records: _records)
          : FatigueBreakdown.empty,
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: isReady && _secondaryView != _SecondaryView.none
            ? IconButton(
                tooltip: 'Voltar',
                onPressed: () =>
                    setState(() => _secondaryView = _SecondaryView.none),
                icon: const Icon(Icons.arrow_back),
              )
            : null,
        title: isReady && profile != null
            ? _buildAppBarTitle(profile)
            : const Text('PLANTÃO LEGAL'),
        actions: [
          if (isReady &&
              isPersonal &&
              _secondaryView == _SecondaryView.none &&
              _index == 0)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: battery.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_formatCompactHours(_weeklyHours)} / ${_weeklySafeLimitHours.toInt()}h',
                      style: const TextStyle(
                        color: _mutedColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (isReady)
            Center(
              child: Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _panelColor,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isAdmin
                        ? _amberColor.withValues(alpha: 0.5)
                        : _panelBorderColor,
                  ),
                ),
                child: Text(
                  isAdmin ? 'ADM' : (isRh ? 'RH' : 'EMPREGADO'),
                  style: TextStyle(
                    color: isAdmin
                        ? _amberColor
                        : (isRh ? _blueColor : _mutedColor),
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ),
          if (isReady)
            Builder(
              builder: (context) => IconButton(
                tooltip: 'Menu',
                onPressed: () => Scaffold.of(context).openEndDrawer(),
                icon: const Icon(Icons.menu),
              ),
            )
          else
            IconButton(
              tooltip: 'Sair',
              onPressed: _confirmSignOut,
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      endDrawer: isReady && profile != null
          ? _AppMenuDrawer(
              profile: profile,
              linkedEmployee: _linkedEmployee,
              isWifi: _isWifi,
              pendingSyncCount: _pendingSyncCount,
              onOpenAccount: () {
                Navigator.pop(context);
                _openSecondary(_SecondaryView.account);
              },
              onOpenContracts: isPersonal
                  ? () {
                      Navigator.pop(context);
                      _openSecondary(_SecondaryView.contracts);
                    }
                  : null,
              onOpenTeam: isAdmin
                  ? () {
                      Navigator.pop(context);
                      _selectTab(2);
                    }
                  : (isRh
                        ? () {
                            Navigator.pop(context);
                            _selectTab(1);
                          }
                        : null),
              onOpenAccess: isAdmin
                  ? () {
                      Navigator.pop(context);
                      _selectTab(1);
                    }
                  : null,
              onSignOut: () {
                Navigator.pop(context);
                _confirmSignOut();
              },
            )
          : null,
      body: SafeArea(
        child: _profileLoading
            ? const Center(child: CircularProgressIndicator())
            : _profileError != null
            ? _ProfileStatusPage(
                title: 'Não foi possível abrir sua conta',
                message: _profileError!,
                onRetry: () {
                  setState(() {
                    _profileLoading = true;
                    _profileError = null;
                  });
                  _loadProfile();
                },
              )
            : !isReady || profile == null
            ? _ProfileStatusPage(
                title: _profile?.status == 'disabled'
                    ? 'Acesso desativado'
                    : 'Aguardando liberação do ADM',
                message: _profile?.status == 'disabled'
                    ? 'Entre em contato com o administrador do aplicativo.'
                    : 'Sua conta está pendente de liberação.',
              )
            : _buildActiveBody(profile),
      ),
      bottomNavigationBar: isReady && _secondaryView == _SecondaryView.none
          ? Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _panelBorderColor)),
              ),
              child: NavigationBar(
                selectedIndex: isAdmin ? _index.clamp(0, 2) : _index,
                onDestinationSelected: _selectTab,
                destinations: isAdmin
                    ? const [
                        NavigationDestination(
                          icon: Icon(Icons.admin_panel_settings_outlined),
                          selectedIcon: Icon(Icons.admin_panel_settings),
                          label: 'Painel',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.manage_accounts_outlined),
                          selectedIcon: Icon(Icons.manage_accounts),
                          label: 'Acessos',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.groups_outlined),
                          selectedIcon: Icon(Icons.groups),
                          label: 'Equipe',
                        ),
                      ]
                    : isRh
                    ? const [
                        NavigationDestination(
                          icon: Icon(Icons.dashboard_outlined),
                          selectedIcon: Icon(Icons.dashboard),
                          label: 'Painel',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.groups_outlined),
                          selectedIcon: Icon(Icons.groups),
                          label: 'Equipe',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.calendar_month_outlined),
                          selectedIcon: Icon(Icons.calendar_month),
                          label: 'Mensal',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.description_outlined),
                          selectedIcon: Icon(Icons.description),
                          label: 'Relatório',
                        ),
                      ]
                    : const [
                        NavigationDestination(
                          icon: Icon(Icons.home_outlined),
                          selectedIcon: Icon(Icons.home),
                          label: 'Resumo',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.access_time_outlined),
                          selectedIcon: Icon(Icons.access_time_filled),
                          label: 'Plantão',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.calendar_month_outlined),
                          selectedIcon: Icon(Icons.calendar_month),
                          label: 'Mensal',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.file_upload_outlined),
                          selectedIcon: Icon(Icons.file_upload),
                          label: 'Relatório',
                        ),
                      ],
              ),
            )
          : null,
    );
  }
}

class _AppMenuDrawer extends StatelessWidget {
  const _AppMenuDrawer({
    required this.profile,
    required this.linkedEmployee,
    required this.isWifi,
    required this.onOpenAccount,
    required this.onSignOut,
    this.pendingSyncCount = 0,
    this.onOpenContracts,
    this.onOpenTeam,
    this.onOpenAccess,
  });

  final UserProfile profile;
  final Employee? linkedEmployee;
  final bool isWifi;
  final int pendingSyncCount;
  final VoidCallback onOpenAccount;
  final VoidCallback onSignOut;
  final VoidCallback? onOpenContracts;
  final VoidCallback? onOpenTeam;
  final VoidCallback? onOpenAccess;

  String get _displayName {
    if (profile.name.trim().isNotEmpty) return profile.name.trim();
    if (linkedEmployee != null && linkedEmployee!.name.trim().isNotEmpty) {
      return linkedEmployee!.name.trim();
    }
    if (profile.isAdmin) return 'Administrador';
    return profile.isRh ? 'Gestão RH' : 'Empregado';
  }

  @override
  Widget build(BuildContext context) {
    final initial = _displayName.trim().isEmpty
        ? '?'
        : _displayName.trim()[0].toUpperCase();
    final roleBadgeColor = profile.isAdmin ? _amberColor : _blueColor;
    final roleBadgeLabel = profile.isAdmin
        ? 'ADM • GERAL'
        : (profile.isRh ? 'RH • HOSPITAL' : 'EMPREGADO');
    return Drawer(
      backgroundColor: const Color(0xFF0F141B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(14)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _panelBorderColor)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: roleBadgeColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: roleBadgeColor.withValues(alpha: 0.45),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          initial,
                          style: TextStyle(
                            color: roleBadgeColor,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (profile.email.isNotEmpty)
                              Text(
                                profile.email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _mutedColor,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: roleBadgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: roleBadgeColor.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            roleBadgeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: roleBadgeColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Spacer(),
                      Icon(
                        isWifi ? Icons.wifi : Icons.cloud_off_outlined,
                        size: 13,
                        color: isWifi ? _greenColor : _mutedColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        pendingSyncCount > 0
                            ? '${isWifi ? 'WI-FI' : 'OFFLINE'} • $pendingSyncCount pend.'
                            : (isWifi ? 'WI-FI' : 'OFFLINE'),
                        style: const TextStyle(
                          color: _mutedColor,
                          fontSize: 9,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _drawerTile(
              icon: Icons.person_outline,
              label: 'Conta',
              subtitle: 'Dados do perfil e acesso',
              onTap: onOpenAccount,
            ),
            if (onOpenContracts != null)
              _drawerTile(
                icon: Icons.work_outline,
                label: 'Meus Trabalhos',
                subtitle: 'Hospitais e vínculos',
                onTap: onOpenContracts!,
              ),
            if (onOpenAccess != null)
              _drawerTile(
                icon: Icons.admin_panel_settings_outlined,
                label: 'Hospitais e Acessos',
                subtitle: 'Liberar RH e gerenciar contas',
                onTap: onOpenAccess!,
              ),
            if (onOpenTeam != null)
              _drawerTile(
                icon: Icons.groups_outlined,
                label: profile.isAdmin ? 'Equipe Geral' : 'Equipe',
                subtitle: profile.isAdmin
                    ? 'Visão global dos empregados'
                    : 'Funcionários de ${profile.hospitalName}',
                onTap: onOpenTeam!,
              ),
            const Spacer(),
            const Divider(height: 1, color: _panelBorderColor),
            Padding(
              padding: const EdgeInsets.all(12),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: _redColor.withValues(alpha: 0.35)),
                ),
                tileColor: _redSurfaceColor,
                leading: const Icon(Icons.logout, color: _redColor, size: 20),
                title: const Text(
                  'Desconectar',
                  style: TextStyle(
                    color: _redColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: onSignOut,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerTile({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    child: ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      leading: Icon(icon, color: _blueColor, size: 20),
      title: Text(
        label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: _mutedColor, fontSize: 10),
      ),
      trailing: const Icon(Icons.chevron_right, color: _mutedColor, size: 18),
      onTap: onTap,
    ),
  );
}

class _ProfileStatusPage extends StatelessWidget {
  const _ProfileStatusPage({
    required this.title,
    required this.message,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_top, size: 44, color: _blueColor),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _mutedColor),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Tentar novamente'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class AdmDashboardPage extends StatelessWidget {
  const AdmDashboardPage({
    super.key,
    required this.hospitals,
    required this.employees,
    required this.records,
    required this.isWifi,
    required this.onOpenAccess,
    required this.onOpenTeam,
  });

  final List<HospitalAccount> hospitals;
  final List<Employee> employees;
  final List<Plantao> records;
  final bool isWifi;
  final VoidCallback onOpenAccess;
  final VoidCallback onOpenTeam;

  @override
  Widget build(BuildContext context) {
    final activeEmployees = employees.where((e) => e.active).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        Row(
          children: [
            Expanded(child: _kpi('${hospitals.length}', 'HOSPITAIS (RH)')),
            const SizedBox(width: 8),
            Expanded(child: _kpi('$activeEmployees', 'EMPREGADOS')),
            const SizedBox(width: 8),
            Expanded(child: _kpi('${records.length}', 'PLANTÕES')),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _panelColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _amberColor.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'PAINEL ADMINISTRADOR (ADM)',
                    style: TextStyle(
                      color: _amberColor,
                      fontSize: 10,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isWifi ? Icons.wifi : Icons.cloud_off_outlined,
                        size: 13,
                        color: isWifi ? _greenColor : _mutedColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isWifi ? 'ONLINE' : 'OFFLINE',
                        style: const TextStyle(color: _mutedColor, fontSize: 9),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Na aba "Hospitais e Acessos", o ADM cadastra hospitais e denomina a conta de RH responsável por cada hospital. Cada hospital cadastrado aparece automaticamente para os empregados selecionarem ao criar conta ou adicionar um trabalho.',
                style: TextStyle(color: _mutedColor, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'HOSPITAIS CADASTRADOS NO APP',
          style: TextStyle(
            color: _mutedColor,
            fontSize: 10,
            letterSpacing: 1.3,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (hospitals.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _panelColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _panelBorderColor),
            ),
            child: const Text(
              'Nenhum hospital cadastrado ainda. Abra "Hospitais e Acessos" para cadastrar um hospital e denominar o RH dele.',
              style: TextStyle(color: _mutedColor, fontSize: 11),
            ),
          )
        else
          ...hospitals.map(
            (hospital) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: _panelColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _panelBorderColor),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.local_hospital_outlined,
                    size: 18,
                    color: hospital.hasRh ? _blueColor : _amberColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hospital.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          hospital.hasRh
                              ? (hospital.email.isNotEmpty
                                    ? 'RH: ${hospital.email}'
                                    : 'RH vinculado')
                              : 'Aguardando denominação de RH',
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: (hospital.hasRh ? _greenColor : _amberColor)
                          .withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      hospital.hasRh ? 'RH ATIVO' : 'SEM RH',
                      style: TextStyle(
                        color: hospital.hasRh ? _greenColor : _amberColor,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onOpenAccess,
          icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
          label: const Text('GERENCIAR HOSPITAIS E ACESSOS'),
          style: FilledButton.styleFrom(
            backgroundColor: _blueColor,
            foregroundColor: _backgroundColor,
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onOpenTeam,
          icon: const Icon(Icons.groups_outlined, size: 17),
          label: const Text('VER EQUIPE GERAL'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: _panelColor,
            side: const BorderSide(color: _panelBorderColor),
            minimumSize: const Size.fromHeight(44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ),
      ],
    );
  }

  Widget _kpi(String value, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _panelBorderColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 8.5,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

class RhDashboardPage extends StatelessWidget {
  const RhDashboardPage({
    super.key,
    required this.employees,
    required this.records,
    required this.weekRecords,
    required this.isWifi,
    required this.canManageAccess,
    required this.onRegisterShift,
    required this.onOpenTeam,
    required this.onOpenReport,
    required this.onOpenAccess,
    this.hospitalName,
    this.allRecords,
    this.contracts = const [],
  });

  final String? hospitalName;
  final List<Employee> employees;
  final List<Plantao> records;
  final List<Plantao>? allRecords;
  final List<WorkContract> contracts;
  final List<Plantao> weekRecords;
  final bool isWifi;
  final bool canManageAccess;
  final VoidCallback onRegisterShift;
  final VoidCallback onOpenTeam;
  final VoidCallback onOpenReport;
  final VoidCallback onOpenAccess;

  @override
  Widget build(BuildContext context) {
    final consolidatedSource = allRecords ?? records;
    final activeEmployees = employees.where((e) => e.active).toList();
    final archivedCount = employees.length - activeEmployees.length;
    final totalWeekHours = weekRecords.fold(
      0.0,
      (total, item) => total + item.effectiveHours,
    );

    var overloadedCount = 0;
    var employeesWithRiskCount = 0;
    for (final employee in activeEmployees) {
      final empBattery = calculateEmployeeWeeklyBattery(
        employeeId: employee.id,
        records: consolidatedSource,
      );
      if (empBattery.isOverloaded) overloadedCount++;
      final empRisks = evaluateScheduleRisks(
        employeeId: employee.id,
        records: consolidatedSource,
        contracts: contracts,
      );
      if (empRisks.any(
        (a) =>
            a.severity == ScheduleRiskSeverity.illegal ||
            a.severity == ScheduleRiskSeverity.unsafe,
      )) {
        employeesWithRiskCount++;
      }
    }
    final hasAnyAlert = overloadedCount > 0 || employeesWithRiskCount > 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        Row(
          children: [
            Expanded(child: _metricBox('${activeEmployees.length}', 'ATIVOS')),
            const SizedBox(width: 8),
            Expanded(
              child: _metricBox('${weekRecords.length}', 'PLANTÕES/SEM'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _metricBox(_formatCompactHours(totalWeekHours), 'EQUIPE'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _panelColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasAnyAlert ? _redBorderColor : _panelBorderColor,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    hospitalName != null && hospitalName!.trim().isNotEmpty
                        ? 'PAINEL DA EQUIPE • ${hospitalName!.trim().toUpperCase()}'
                        : 'PAINEL DA EQUIPE',
                    style: const TextStyle(
                      color: _mutedColor,
                      fontSize: 10,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isWifi ? Icons.wifi : Icons.cloud_off_outlined,
                        size: 13,
                        color: isWifi ? _greenColor : _mutedColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isWifi ? 'WI-FI ATIVO' : 'OFFLINE',
                        style: const TextStyle(
                          color: _mutedColor,
                          fontSize: 9,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: hasAnyAlert
                          ? _redSurfaceColor
                          : _greenSurfaceColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: hasAnyAlert
                            ? _redBorderColor
                            : _greenBorderColor,
                      ),
                    ),
                    child: Icon(
                      hasAnyAlert
                          ? Icons.warning_amber_rounded
                          : Icons.verified_user_outlined,
                      color: hasAnyAlert ? _redColor : _greenColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          overloadedCount > 0
                              ? '$overloadedCount funcionário(s) acima de 60h'
                              : employeesWithRiskCount > 0
                              ? '$employeesWithRiskCount funcionário(s) com jornada em alerta'
                              : 'Equipe dentro do limite NR-17',
                          style: TextStyle(
                            color: hasAnyAlert ? _redColor : _greenColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${activeEmployees.length} ativos • $archivedCount arquivados • '
                          '$employeesWithRiskCount com alerta de jornada',
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'PLANTÕES DESTA SEMANA NA EQUIPE',
          style: TextStyle(
            color: _mutedColor,
            fontSize: 10,
            letterSpacing: 1.3,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (weekRecords.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _panelColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _panelBorderColor),
            ),
            child: const Text(
              'Nenhum plantão registrado pela equipe nesta semana.',
              style: TextStyle(color: _mutedColor, fontSize: 11),
            ),
          ),
        ...weekRecords
            .take(4)
            .map(
              (record) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ShiftListCard(
                  record: record,
                  showEmployeeName: true,
                  riskBadges: shiftRiskBadges(
                    shift: record,
                    allEmployeeRecords: consolidatedSource,
                  ),
                ),
              ),
            ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: onOpenTeam,
          icon: const Icon(Icons.groups_outlined, size: 18),
          label: const Text('MONITORAR EQUIPE'),
          style: FilledButton.styleFrom(
            backgroundColor: _blueColor,
            foregroundColor: _backgroundColor,
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _secondaryButton('RELATÓRIO PDF', onOpenReport)),
            const SizedBox(width: 8),
            Expanded(child: _secondaryButton('NOVO PLANTÃO', onRegisterShift)),
          ],
        ),
        if (canManageAccess) ...[
          const SizedBox(height: 8),
          _secondaryButton('CONTAS E ACESSOS', onOpenAccess),
        ],
      ],
    );
  }

  Widget _metricBox(String value, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _panelBorderColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 9,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  Widget _secondaryButton(String label, VoidCallback onPressed) =>
      OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: _panelColor,
          side: const BorderSide(color: _panelBorderColor),
          minimumSize: const Size.fromHeight(44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
          ),
        ),
        child: Text(label),
      );
}

class SummaryPage extends StatefulWidget {
  const SummaryPage({
    super.key,
    required this.records,
    required this.weeklyHours,
    required this.isWifi,
    required this.onNewPlantao,
    required this.onOpenMonth,
    required this.onOpenReport,
    this.employeeId,
    this.contracts = const [],
    this.pendingSyncCount = 0,
    this.dailyOverloadAlertActive = false,
    this.onOpenContracts,
    this.onLaunchShiftForContract,
    this.onEditShift,
  });

  final String? employeeId;
  final List<Plantao> records;
  final List<WorkContract> contracts;
  final double weeklyHours;
  final bool isWifi;
  final int pendingSyncCount;
  final bool dailyOverloadAlertActive;
  final VoidCallback onNewPlantao;
  final VoidCallback onOpenMonth;
  final VoidCallback onOpenReport;
  final VoidCallback? onOpenContracts;
  final ValueChanged<WorkContract>? onLaunchShiftForContract;
  final ValueChanged<Plantao>? onEditShift;

  @override
  State<SummaryPage> createState() => _SummaryPageState();
}

class _SummaryPageState extends State<SummaryPage> {
  String _selectedContractId = '';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final activeContracts = widget.contracts.where((c) => c.active).toList();
    if (_selectedContractId.isNotEmpty &&
        !activeContracts.any((c) => c.id == _selectedContractId)) {
      _selectedContractId = '';
    }
    WorkContract? selectedContract;
    for (final contract in activeContracts) {
      if (contract.id == _selectedContractId) {
        selectedContract = contract;
        break;
      }
    }

    final resolvedEmployeeId =
        widget.employeeId ??
        (widget.contracts.isNotEmpty
            ? widget.contracts.first.employeeId
            : (widget.records.isNotEmpty
                  ? widget.records.first.employeeId
                  : null));
    final riskAlerts = resolvedEmployeeId == null
        ? const <ScheduleRiskAlert>[]
        : evaluateScheduleRisks(
            employeeId: resolvedEmployeeId,
            records: widget.records,
            contracts: widget.contracts,
          );
    final battery = calculateHumanBatterySnapshot(
      widget.weeklyHours,
      contractCount: activeContracts.length,
      fatigue: calculateWeeklyFatigue(
        records: widget.records,
        employeeId: resolvedEmployeeId,
      ),
    );
    final scopedRecords = selectedContract == null
        ? widget.records
        : widget.records
              .where((item) => item.contractId == selectedContract!.id)
              .toList();
    final monthlyWorked = scopedRecords
        .where(
          (item) => item.date.year == now.year && item.date.month == now.month,
        )
        .fold(0.0, (total, item) => total + item.effectiveHours);
    final weekStart = _weekStartFor(now);
    final weekEnd = weekStart.add(const Duration(days: 7));
    final weekRecords = scopedRecords.where((item) {
      final day = DateTime(item.date.year, item.date.month, item.date.day);
      return !day.isBefore(weekStart) && day.isBefore(weekEnd);
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
    final displayedWeeklyHours = selectedContract == null
        ? widget.weeklyHours
        : calculateContractWeeklyHours(
            contractId: selectedContract.id,
            records: widget.records,
          );

    final progressRatio = (widget.weeklyHours / battery.weeklyLimitHours).clamp(
      0.0,
      1.0,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: _metricCard(
                _formatCompactHours(displayedWeeklyHours),
                selectedContract == null ? 'SEMANA' : 'SEM. VÍNCULO',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _metricCard(_formatCompactHours(monthlyWorked), 'MÊS'),
            ),
            const SizedBox(width: 8),
            Expanded(child: _metricCard('${weekRecords.length}', 'PLANTÕES')),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _panelColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: battery.isOverloaded ? _redBorderColor : _panelBorderColor,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HumanBatteryIcon(
                    percent: battery.percent,
                    color: battery.color,
                    width: 60,
                    height: 102,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    battery.label,
                    style: TextStyle(
                      color: battery.color,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeContracts.length > 1
                          ? 'CONSOLIDADO (${activeContracts.length} TRABALHOS)'
                          : 'ESTA SEMANA',
                      style: const TextStyle(
                        color: _mutedColor,
                        fontSize: 9,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatCompactHours(widget.weeklyHours),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'de ${battery.weeklyLimitHours.toInt()}h (limite NR-17 / OMS)',
                      style: const TextStyle(color: _mutedColor, fontSize: 10),
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progressRatio,
                        minHeight: 7,
                        backgroundColor: _panelBorderColor,
                        color: battery.color,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '0h',
                          style: TextStyle(color: _mutedColor, fontSize: 9),
                        ),
                        Text(
                          '${battery.weeklyLimitHours.toInt()}h',
                          style: TextStyle(
                            color: battery.color,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      battery.exceededHours > 0
                          ? 'Excedeu ${_formatCompactHours(battery.exceededHours)} do limite seguro!'
                          : battery.isOverloaded
                          ? 'Desgaste equivalente acima do limite seguro!'
                          : 'Restam ${_formatCompactHours(battery.remainingHours)} esta semana',
                      style: TextStyle(
                        color: battery.isOverloaded ? _redColor : _mutedColor,
                        fontSize: 11,
                        fontWeight: battery.isOverloaded
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    if (battery.fatigue.totalPenaltyHours > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        _fatigueSummary(battery.fatigue),
                        key: const Key('battery-fatigue-summary'),
                        style: const TextStyle(
                          color: _amberColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (battery.isOverloaded ||
                        widget.dailyOverloadAlertActive) ...[
                      const SizedBox(height: 6),
                      const Row(
                        children: [
                          Icon(
                            Icons.notifications_active_outlined,
                            size: 13,
                            color: _redColor,
                          ),
                          SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Alerta diário às 20:00 ativo até reduzir para <= 60h',
                              style: TextStyle(
                                color: _redColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (activeContracts.length > 1) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _panelColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _panelBorderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'VISÃO POR VÍNCULO',
                      style: TextStyle(
                        color: _mutedColor,
                        fontSize: 9,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (widget.onOpenContracts != null)
                      InkWell(
                        onTap: widget.onOpenContracts,
                        child: const Text(
                          'Gerenciar',
                          style: TextStyle(
                            color: _blueColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _scopeChip(
                        label: 'Consolidado',
                        selected: _selectedContractId.isEmpty,
                        onTap: () => setState(() => _selectedContractId = ''),
                      ),
                      ...activeContracts.map(
                        (contract) => Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: _scopeChip(
                            label: contract.institution,
                            selected: _selectedContractId == contract.id,
                            onTap: () => setState(
                              () => _selectedContractId = contract.id,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (selectedContract == null)
                  ...activeContracts.map((contract) {
                    final contractHours = calculateContractWeeklyHours(
                      contractId: contract.id,
                      records: widget.records,
                    );
                    final exceeded = contractHours > contract.weeklyLimitHours;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              contract.institution,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                          Text(
                            '${_formatCompactHours(contractHours)} / ${_formatCompactHours(contract.weeklyLimitHours)}',
                            style: TextStyle(
                              color: exceeded ? _redColor : _mutedColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (widget.onLaunchShiftForContract != null) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () =>
                                  widget.onLaunchShiftForContract!(contract),
                              child: const Padding(
                                padding: EdgeInsets.all(3),
                                child: Icon(
                                  Icons.add_circle_outline,
                                  size: 15,
                                  color: _blueColor,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  })
                else ...[
                  Builder(
                    builder: (_) {
                      final contract = selectedContract!;
                      final contractHours = calculateContractWeeklyHours(
                        contractId: contract.id,
                        records: widget.records,
                      );
                      final ratio = contract.weeklyLimitHours > 0
                          ? (contractHours / contract.weeklyLimitHours).clamp(
                              0.0,
                              1.0,
                            )
                          : 0.0;
                      final exceeded =
                          contractHours > contract.weeklyLimitHours;
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _backgroundColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: exceeded
                                ? _redBorderColor
                                : _panelBorderColor,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${contract.institution} • ${contract.role}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${_formatCompactHours(contractHours)} / ${_formatCompactHours(contract.weeklyLimitHours)}',
                                  style: TextStyle(
                                    color: exceeded ? _redColor : _blueColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                backgroundColor: _panelBorderColor,
                                color: exceeded ? _redColor : _blueColor,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Plantão padrão: ${contract.dailyHours.toStringAsFixed(0)}h'
                                  '${contract.remuneration != null ? ' • R\$ ${contract.remuneration!.toStringAsFixed(2)}' : ''}',
                                  style: const TextStyle(
                                    color: _mutedColor,
                                    fontSize: 10,
                                  ),
                                ),
                                if (widget.onLaunchShiftForContract != null)
                                  InkWell(
                                    onTap: () =>
                                        widget.onLaunchShiftForContract!(
                                          contract,
                                        ),
                                    child: const Text(
                                      '+ Lançar plantão',
                                      style: TextStyle(
                                        color: _blueColor,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
        if (riskAlerts.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _redSurfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _redBorderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: _redColor,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'ALERTAS DE JORNADA E ESCALA',
                      style: TextStyle(
                        color: _redColor,
                        fontSize: 9,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...riskAlerts.take(4).map((alert) {
                  final color = alert.severity == ScheduleRiskSeverity.illegal
                      ? _redColor
                      : alert.severity == ScheduleRiskSeverity.unsafe
                      ? _orangeColor
                      : _blueColor;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${alert.badgeLabel} • ${alert.title}',
                          style: TextStyle(
                            color: color,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          alert.description,
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        ExhaustionForecastSection(
          records: resolvedEmployeeId == null
              ? widget.records
              : widget.records
                    .where((item) => item.employeeId == resolvedEmployeeId)
                    .toList(),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                selectedContract == null
                    ? 'PLANTÕES DESTA SEMANA'
                    : 'PLANTÕES • ${selectedContract.institution.toUpperCase()}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _mutedColor,
                  fontSize: 10,
                  letterSpacing: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.isWifi ? Icons.wifi : Icons.cloud_off_outlined,
                  size: 12,
                  color: widget.isWifi ? _greenColor : _mutedColor,
                ),
                const SizedBox(width: 4),
                Text(
                  widget.pendingSyncCount > 0
                      ? '${widget.isWifi ? 'WI-FI' : 'OFFLINE'} • ${widget.pendingSyncCount} pend.'
                      : (widget.isWifi ? 'WI-FI' : 'OFFLINE'),
                  style: const TextStyle(color: _mutedColor, fontSize: 9),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (weekRecords.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _panelColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _panelBorderColor),
            ),
            child: Text(
              selectedContract == null
                  ? 'Nenhum plantão registrado nesta semana.'
                  : 'Nenhum plantão registrado em ${selectedContract.institution} nesta semana.',
              style: const TextStyle(color: _mutedColor, fontSize: 11),
            ),
          ),
        ...weekRecords
            .take(4)
            .map(
              (record) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ShiftListCard(
                  record: record,
                  riskBadges: shiftRiskBadges(
                    shift: record,
                    allEmployeeRecords: widget.records,
                  ),
                  trailingAction: widget.onEditShift == null
                      ? null
                      : IconButton(
                          tooltip: 'Editar plantão',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => widget.onEditShift!(record),
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: _blueColor,
                          ),
                        ),
                ),
              ),
            ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed:
              selectedContract != null &&
                  widget.onLaunchShiftForContract != null
              ? () => widget.onLaunchShiftForContract!(selectedContract!)
              : widget.onNewPlantao,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('NOVO PLANTÃO'),
          style: FilledButton.styleFrom(
            backgroundColor: _blueColor,
            foregroundColor: _backgroundColor,
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: widget.onOpenMonth,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: _panelColor,
                  side: const BorderSide(color: _panelBorderColor),
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
                child: const Text('VER MÊS'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: widget.onOpenReport,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: _panelColor,
                  side: const BorderSide(color: _panelBorderColor),
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
                child: const Text('RELATÓRIO PDF'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _scopeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: selected ? _blueSurfaceColor : _backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: selected ? _blueColor : _panelBorderColor),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? _blueColor : _mutedColor,
          fontSize: 10,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    ),
  );

  Widget _metricCard(String value, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _panelBorderColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: _mutedColor,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

class _ShiftListCard extends StatelessWidget {
  const _ShiftListCard({
    required this.record,
    this.showEmployeeName = false,
    this.riskBadges = const [],
    this.trailingAction,
  });

  final Plantao record;
  final bool showEmployeeName;
  final List<String> riskBadges;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: _panelColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _panelBorderColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _formatHeaderDate(record.date),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      record.activity.toUpperCase(),
                      style: const TextStyle(
                        color: _mutedColor,
                        fontSize: 9,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
                if (showEmployeeName && record.employeeName != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    record.employeeName!,
                    style: const TextStyle(color: _blueColor, fontSize: 10),
                  ),
                ],
                if (record.contractName != null &&
                    record.contractName!.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.work_outline,
                        size: 11,
                        color: _blueColor,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          record.contractName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _blueColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  '${DateFormat('HH:mm').format(record.start)} → ${DateFormat('HH:mm').format(record.end)}',
                  style: const TextStyle(color: _mutedColor, fontSize: 11),
                ),
                if (record.intervalStart != null && record.intervalEnd != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Intervalo ${DateFormat('HH:mm').format(record.intervalStart!)}–${DateFormat('HH:mm').format(record.intervalEnd!)}',
                      style: const TextStyle(color: _mutedColor, fontSize: 9),
                    ),
                  ),
                if (riskBadges.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: riskBadges
                        .map(
                          (badge) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _redSurfaceColor,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: _redBorderColor),
                            ),
                            child: Text(
                              badge,
                              style: const TextStyle(
                                color: _redColor,
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
          Text(
            _formatCompactHours(record.effectiveHours),
            style: const TextStyle(
              color: _orangeColor,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (trailingAction != null) ...[
            const SizedBox(width: 4),
            trailingAction!,
          ],
        ],
      ),
    );
  }
}

class AddPlantaoPage extends StatefulWidget {
  const AddPlantaoPage({
    super.key,
    required this.onSave,
    this.onSavedSuccess,
    this.editingRecord,
    this.employees = const [],
    this.contracts = const [],
    this.existingRecords = const [],
    this.initialContractId,
    this.employeesLoading = false,
    this.employeeLoadError,
    this.isRh = true,
    this.lockedEmployeeId,
  });

  final Future<void> Function(Plantao) onSave;
  final VoidCallback? onSavedSuccess;
  final Plantao? editingRecord;
  final List<Employee> employees;
  final List<WorkContract> contracts;
  final List<Plantao> existingRecords;
  final String? initialContractId;
  final bool employeesLoading;
  final String? employeeLoadError;
  final bool isRh;
  final String? lockedEmployeeId;

  @override
  State<AddPlantaoPage> createState() => _AddPlantaoPageState();
}

class _AddPlantaoPageState extends State<AddPlantaoPage> {
  DateTime _date = DateTime.now();
  bool _repeatWeekly = false;
  late final Set<int> _selectedWeekdays = {DateTime.now().weekday};
  int _repeatWeeks = 4;
  TimeOfDay _start = const TimeOfDay(hour: 12, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 18, minute: 0);
  int _endDayOffset = 0;
  late String _timeZoneId;
  bool _showAdvancedTime = false;
  TimeOfDay? _intervalStart;
  TimeOfDay? _intervalEnd;
  String? _employeeId;
  String? _contractId;
  bool _noInterval = false;
  static const _endDayOptions = <(int, String)>[
    (0, 'Auto'),
    (1, '+1 dia'),
    (2, '+2 dias'),
    (3, '+3 dias'),
  ];
  static const _weekdayOptions = <(int, String)>[
    (DateTime.monday, 'Seg'),
    (DateTime.tuesday, 'Ter'),
    (DateTime.wednesday, 'Qua'),
    (DateTime.thursday, 'Qui'),
    (DateTime.friday, 'Sex'),
    (DateTime.saturday, 'Sáb'),
    (DateTime.sunday, 'Dom'),
  ];
  static const _repeatOptions = <(int, String)>[
    (1, '1 semana'),
    (2, '2 semanas'),
    (4, '1 mês (4 sem.)'),
  ];
  String? _error;
  bool _saving = false;

  bool get _isEditing => widget.editingRecord != null;

  @override
  void initState() {
    super.initState();
    _timeZoneId =
        widget.editingRecord?.timeZoneId ?? resolveLocalTimeZoneLocation().name;
    _syncDefaultEmployee();
    _syncDefaultContract();
    final editing = widget.editingRecord;
    if (editing != null) {
      _date = DateTime(editing.date.year, editing.date.month, editing.date.day);
      _start = TimeOfDay.fromDateTime(editing.start);
      _end = TimeOfDay.fromDateTime(editing.end);
      final startDay = DateTime(
        editing.start.year,
        editing.start.month,
        editing.start.day,
      );
      final endDay = DateTime(
        editing.end.year,
        editing.end.month,
        editing.end.day,
      );
      final daySpan = endDay.difference(startDay).inDays;
      final startMinutes = editing.start.hour * 60 + editing.start.minute;
      final endMinutes = editing.end.hour * 60 + editing.end.minute;
      if (daySpan >= 2 || (daySpan == 1 && endMinutes >= startMinutes)) {
        _endDayOffset = daySpan.clamp(1, 3);
        _showAdvancedTime = true;
      }
      if (editing.employeeId != null && editing.employeeId!.isNotEmpty) {
        _employeeId = editing.employeeId;
      }
      if (editing.contractId != null && editing.contractId!.isNotEmpty) {
        _contractId = editing.contractId;
      }
      if (editing.intervalStart != null && editing.intervalEnd != null) {
        _intervalStart = TimeOfDay.fromDateTime(editing.intervalStart!);
        _intervalEnd = TimeOfDay.fromDateTime(editing.intervalEnd!);
        _noInterval = false;
      } else if ((_selectedEmployee?.jornada.defaultBreakMinutes ?? 0) > 0) {
        _noInterval = true;
      }
    }
  }

  void _syncDefaultEmployee() {
    if (!widget.isRh && widget.lockedEmployeeId != null) {
      for (final employee in widget.employees) {
        if (employee.id == widget.lockedEmployeeId && employee.active) {
          _employeeId = employee.id;
          return;
        }
      }
    }
    for (final employee in widget.employees) {
      if (employee.active) {
        _employeeId = employee.id;
        return;
      }
    }
  }

  Employee? get _selectedEmployee {
    final targetId = !widget.isRh && widget.lockedEmployeeId != null
        ? widget.lockedEmployeeId
        : _employeeId;
    for (final employee in widget.employees) {
      if (employee.id == targetId && employee.active) return employee;
    }
    return null;
  }

  List<WorkContract> get _employeeContracts {
    final employee = _selectedEmployee;
    if (employee == null) return const [];
    return widget.contracts
        .where((c) => c.employeeId == employee.id && c.active)
        .toList();
  }

  WorkContract? get _selectedContract {
    for (final contract in _employeeContracts) {
      if (contract.id == _contractId) return contract;
    }
    return _employeeContracts.isEmpty ? null : _employeeContracts.first;
  }

  void _syncDefaultContract() {
    final contracts = _employeeContracts;
    if (contracts.isEmpty) {
      _contractId = null;
      return;
    }
    if (widget.initialContractId != null &&
        _contractId == null &&
        contracts.any((c) => c.id == widget.initialContractId)) {
      _contractId = widget.initialContractId;
    } else if (!contracts.any((c) => c.id == _contractId)) {
      _contractId = contracts.first.id;
    }
  }

  List<DateTime> get _targetDates {
    final base = DateTime(_date.year, _date.month, _date.day);
    if (_isEditing || !_repeatWeekly) return [base];
    if (_selectedWeekdays.isEmpty) return const [];
    final totalDays = _repeatWeeks * 7;
    final dates = <DateTime>[];
    for (var offset = 0; offset < totalDays; offset++) {
      final candidate = base.add(Duration(days: offset));
      if (_selectedWeekdays.contains(candidate.weekday)) {
        dates.add(candidate);
      }
    }
    return dates;
  }

  DateTime _shiftStartFor(DateTime day) =>
      DateTime(day.year, day.month, day.day, _start.hour, _start.minute);

  DateTime _shiftEndFor(DateTime day) {
    final start = _shiftStartFor(day);
    if (_endDayOffset > 0) {
      return DateTime(
        day.year,
        day.month,
        day.day + _endDayOffset,
        _end.hour,
        _end.minute,
      );
    }
    var end = DateTime(day.year, day.month, day.day, _end.hour, _end.minute);
    if (!end.isAfter(start)) {
      end = DateTime(day.year, day.month, day.day + 1, _end.hour, _end.minute);
    }
    return end;
  }

  DateTime _dateTimeForDay(DateTime day, TimeOfDay time, {DateTime? after}) {
    final shiftStart = _shiftStartFor(day);
    var value = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (after != null) {
      if (!value.isAfter(after)) {
        value = DateTime(
          value.year,
          value.month,
          value.day + 1,
          value.hour,
          value.minute,
        );
      }
    } else if (value.isBefore(shiftStart)) {
      value = DateTime(
        value.year,
        value.month,
        value.day + 1,
        value.hour,
        value.minute,
      );
    }
    return value;
  }

  Plantao _buildShiftForDate({
    required DateTime day,
    required String id,
    required Employee employee,
    WorkContract? contract,
  }) {
    final shiftStart = _shiftStartFor(day);
    final shiftEnd = _shiftEndFor(day);
    final contractRole = contract?.role.trim() ?? '';
    final resolvedActivity = contractRole.isNotEmpty
        ? contractRole
        : employee.role.trim();
    DateTime? intervalStart;
    DateTime? intervalEnd;
    if (_intervalStart != null && _intervalEnd != null) {
      intervalStart = _dateTimeForDay(day, _intervalStart!);
      intervalEnd = _dateTimeForDay(day, _intervalEnd!, after: intervalStart);
    }
    return Plantao(
      id: id,
      date: day,
      start: shiftStart,
      end: shiftEnd,
      regularHours: contract?.dailyHours ?? employee.jornada.dailyHours,
      activity: resolvedActivity,
      employeeId: employee.id,
      employeeName: employee.name,
      contractId: contract?.id,
      contractName: contract?.institution,
      intervalStart: intervalStart,
      intervalEnd: intervalEnd,
      timeZoneId: _timeZoneId,
    );
  }

  List<Plantao> _buildPreviewCandidates() {
    final employee = _selectedEmployee;
    if (employee == null) return const [];
    if (_endDayOffset == 0 &&
        _start.hour == _end.hour &&
        _start.minute == _end.minute) {
      return const [];
    }
    final dates = _targetDates;
    if (dates.isEmpty) return const [];
    final selectedContract = _selectedContract;
    final editingId = widget.editingRecord?.id;
    return [
      for (var i = 0; i < dates.length; i++)
        _buildShiftForDate(
          day: dates[i],
          id: editingId ?? '__preview_$i',
          employee: employee,
          contract: selectedContract,
        ),
    ];
  }

  List<ShiftConflict> _detectBatchConflicts(List<Plantao> candidates) {
    final allConflicts = <ShiftConflict>[];
    final pool = List<Plantao>.from(widget.existingRecords);
    for (final candidate in candidates) {
      final found = detectShiftConflicts(
        candidate: candidate,
        existingRecords: pool,
      );
      allConflicts.addAll(found);
      pool.add(candidate);
    }
    return allConflicts;
  }

  DateTime get _shiftStart => _shiftStartFor(_date);

  DateTime get _shiftEnd => _shiftEndFor(_date);

  DateTime _dateTimeFor(TimeOfDay time, {DateTime? after}) =>
      _dateTimeForDay(_date, time, after: after);

  Duration get _grossDuration => resolveShiftDuration(
    start: _shiftStart,
    end: _shiftEnd,
    timeZoneId: _timeZoneId,
  );

  Duration get _intervalDuration {
    if (_intervalStart == null || _intervalEnd == null) return Duration.zero;
    final start = _dateTimeFor(_intervalStart!);
    final end = _dateTimeFor(_intervalEnd!, after: start);
    return resolveBreakDuration(
      shiftStart: _shiftStart,
      shiftEnd: _shiftEnd,
      intervalStart: start,
      intervalEnd: end,
      timeZoneId: _timeZoneId,
    );
  }

  Duration get _effectiveDuration {
    final result = _grossDuration - _intervalDuration;
    return result.isNegative ? Duration.zero : result;
  }

  @override
  void didUpdateWidget(covariant AddPlantaoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.employees.any(
      (employee) => employee.id == _employeeId && employee.active,
    )) {
      _employeeId = null;
      _intervalStart = null;
      _intervalEnd = null;
      _noInterval = false;
      _syncDefaultEmployee();
    }
    if (widget.initialContractId != oldWidget.initialContractId &&
        widget.initialContractId != null &&
        _employeeContracts.any((c) => c.id == widget.initialContractId)) {
      _contractId = widget.initialContractId;
    }
    _syncDefaultContract();
  }

  String _formatTime24(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  Future<TimeOfDay?> _show24hTimePicker(TimeOfDay initialTime) =>
      showTimePicker(
        context: context,
        initialTime: initialTime,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
      );

  Future<void> _pickDate() async {
    final value = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (value != null) setState(() => _date = value);
  }

  Future<void> _pickTime(bool isStart) async {
    final value = await _show24hTimePicker(isStart ? _start : _end);
    if (value != null) setState(() => isStart ? _start = value : _end = value);
  }

  Future<void> _pickIntervalStart() async {
    final defaultStart = _shiftStart.add(const Duration(hours: 4));
    final value = await _show24hTimePicker(
      _intervalStart ?? TimeOfDay.fromDateTime(defaultStart),
    );
    if (value == null) return;
    final intervalStart = _dateTimeFor(value);
    final defaultBreakMinutes =
        _selectedEmployee?.jornada.defaultBreakMinutes ?? 0;
    setState(() {
      _noInterval = false;
      _intervalStart = value;
      _intervalEnd = defaultBreakMinutes == 0
          ? null
          : TimeOfDay.fromDateTime(
              intervalStart.add(Duration(minutes: defaultBreakMinutes)),
            );
    });
  }

  Future<void> _pickIntervalEnd() async {
    final intervalStart = _intervalStart == null
        ? null
        : _dateTimeFor(_intervalStart!);
    final initialTime =
        _intervalEnd ??
        (intervalStart == null
            ? _end
            : TimeOfDay.fromDateTime(
                intervalStart.add(
                  Duration(
                    minutes:
                        _selectedEmployee?.jornada.defaultBreakMinutes ?? 0,
                  ),
                ),
              ));
    final value = await _show24hTimePicker(initialTime);
    if (value != null) {
      setState(() {
        _noInterval = false;
        _intervalEnd = value;
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final employee = _selectedEmployee;
    if (employee == null) {
      setState(() {
        _error = widget.isRh
            ? 'Selecione um funcionário ativo para registrar o plantão.'
            : 'Seu vínculo de funcionário ainda não foi carregado.';
        _saving = false;
      });
      return;
    }
    if (_endDayOffset == 0 &&
        _start.hour == _end.hour &&
        _start.minute == _end.minute) {
      setState(() {
        _error = 'Início e término não podem ser iguais.';
        _saving = false;
      });
      return;
    }
    if (_grossDuration.inMinutes > 72 * 60) {
      setState(() {
        _error = 'A jornada contínua não pode ultrapassar 72 horas.';
        _saving = false;
      });
      return;
    }
    if ((_intervalStart == null) != (_intervalEnd == null)) {
      setState(() {
        _error = 'Informe o início e o fim do intervalo.';
        _saving = false;
      });
      return;
    }
    if (employee.jornada.defaultBreakMinutes > 0 &&
        _intervalStart == null &&
        !_noInterval) {
      setState(() {
        _error = 'Informe os horários do intervalo ou marque que não houve intervalo.';
        _saving = false;
      });
      return;
    }
    final dates = _targetDates;
    if (dates.isEmpty) {
      setState(() {
        _error = 'Selecione pelo menos um dia da semana para repetir a escala.';
        _saving = false;
      });
      return;
    }
    if (_intervalStart != null && _intervalEnd != null) {
      final intervalStart = _dateTimeFor(_intervalStart!);
      final intervalEnd = _dateTimeFor(_intervalEnd!, after: intervalStart);
      if (intervalStart.isBefore(_shiftStart) ||
          intervalEnd.isAfter(_shiftEnd)) {
        setState(() {
          _error = 'O intervalo deve acontecer dentro do horário do plantão.';
          _saving = false;
        });
        return;
      }
    }
    final selectedContract = _selectedContract;
    final baseMicros = DateTime.now().microsecondsSinceEpoch;
    final editingId = widget.editingRecord?.id;
    final recordsToSave = [
      for (var i = 0; i < dates.length; i++)
        _buildShiftForDate(
          day: dates[i],
          id: editingId ?? '${employee.id}-${baseMicros + i}',
          employee: employee,
          contract: selectedContract,
        ),
    ];
    final conflicts = _detectBatchConflicts(recordsToSave);
    if (conflicts.isNotEmpty) {
      final firstConflict = conflicts.first;
      final extraNote = conflicts.length > 1
          ? '\n\n(+${conflicts.length - 1} outro(s) conflito(s) nas datas selecionadas.)'
          : '';
      setState(() {
        _error = '${firstConflict.message}$extraNote';
        _saving = false;
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: _panelColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: _redBorderColor),
          ),
          title: const Row(
            children: [
              Icon(Icons.block, color: _redColor, size: 20),
              SizedBox(width: 8),
              Expanded(child: Text('Conflito de escala')),
            ],
          ),
          content: Text(
            '${firstConflict.message}$extraNote',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _redColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Entendi'),
            ),
          ],
        ),
      );
      return;
    }
    final otherRecords = editingId == null
        ? widget.existingRecords
        : widget.existingRecords.where((r) => r.id != editingId).toList();
    final simulatedRecords = [...otherRecords, ...recordsToSave];
    final risks = evaluateScheduleRisks(
      employeeId: employee.id,
      records: simulatedRecords,
      contracts: widget.contracts,
      referenceDate: recordsToSave.first.date,
    );
    try {
      for (final record in recordsToSave) {
        await widget.onSave(record);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível salvar o plantão: $error';
        _saving = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = null;
      _intervalStart = null;
      _intervalEnd = null;
      _noInterval = false;
    });
    final savedCount = recordsToSave.length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: risks.isEmpty ? _greenButtonColor : null,
        content: Text(
          _isEditing
              ? (risks.isEmpty
                    ? 'Plantão atualizado com sucesso!'
                    : 'Plantão atualizado com ${risks.length} alerta(s) de jornada.')
              : (risks.isEmpty
                    ? (savedCount == 1
                          ? 'Plantão salvo com sucesso!'
                          : '$savedCount plantões salvos com sucesso!')
                    : (savedCount == 1
                          ? 'Plantão salvo com ${risks.length} alerta(s) de jornada.'
                          : '$savedCount plantões salvos com ${risks.length} alerta(s) de jornada.')),
        ),
      ),
    );
    widget.onSavedSuccess?.call();
  }

  @override
  Widget build(BuildContext context) {
    final grossHours = _grossDuration.inMinutes / 60;
    final intervalHours = _intervalDuration.inMinutes / 60;
    final effectiveHours = _effectiveDuration.inMinutes / 60;
    final selectedEmployee = _selectedEmployee;
    DateTime? intervalStart;
    DateTime? intervalEnd;
    if (_intervalStart != null && _intervalEnd != null) {
      intervalStart = _dateTimeFor(_intervalStart!);
      intervalEnd = _dateTimeFor(_intervalEnd!, after: intervalStart);
    }
    final nightHours = selectedEmployee == null
        ? null
        : calculateNightHours(
            start: _shiftStart,
            end: _shiftEnd,
            intervalStart: intervalStart,
            intervalEnd: intervalEnd,
            jornada: selectedEmployee.jornada,
            timeZoneId: _timeZoneId,
          );
    final activeEmployees = widget.employees
        .where((employee) => employee.active)
        .toList();
    final targetDates = _targetDates;
    final previewCandidates = _buildPreviewCandidates();
    final liveConflicts = previewCandidates.isEmpty
        ? const <ShiftConflict>[]
        : _detectBatchConflicts(previewCandidates);
    final otherExisting = widget.editingRecord == null
        ? widget.existingRecords
        : widget.existingRecords
              .where((r) => r.id != widget.editingRecord!.id)
              .toList();
    final liveRisks = (previewCandidates.isEmpty || selectedEmployee == null)
        ? const <ScheduleRiskAlert>[]
        : evaluateScheduleRisks(
            employeeId: selectedEmployee.id,
            records: [...otherExisting, ...previewCandidates],
            contracts: widget.contracts,
            referenceDate: previewCandidates.first.date,
          );

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        _box(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _eyebrow('DURAÇÃO CALCULADA'),
                    const SizedBox(height: 6),
                    Text(
                      _formatCompactHours(effectiveHours),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Bruta ${_formatCompactHours(grossHours)} • '
                      'Intervalo ${_formatCompactHours(intervalHours)}',
                      style: const TextStyle(color: _mutedColor, fontSize: 10),
                    ),
                    if (nightHours != null && nightHours.clock > Duration.zero)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Noturnas: ${_formatCompactHours(nightHours.clock.inMinutes / 60)} relógio • '
                          '${_formatCompactHours(nightHours.reduced.inMinutes / 60)} reduzidas',
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 9,
                          ),
                        ),
                      ),
                    if (_shiftEnd.day != _shiftStart.day ||
                        _shiftEnd.month != _shiftStart.month ||
                        _shiftEnd.year != _shiftStart.year)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          'Termina em ${DateFormat('dd/MM/yyyy').format(_shiftEnd)} às ${_formatTime24(_end)} • $_timeZoneId',
                          style: const TextStyle(
                            color: _blueColor,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFF261B15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _orangeColor.withValues(alpha: 0.35),
                  ),
                ),
                child: const Icon(
                  Icons.schedule,
                  color: _orangeColor,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (widget.isRh) ...[
          _eyebrow('FUNCIONÁRIO'),
          const SizedBox(height: 6),
          if (widget.employeesLoading)
            const LinearProgressIndicator()
          else if (widget.employeeLoadError != null)
            Text(
              widget.employeeLoadError!,
              style: const TextStyle(color: _redColor, fontSize: 11),
            )
          else if (activeEmployees.isEmpty)
            const Text(
              'Cadastre um funcionário ativo na área Equipe para registrar um plantão.',
              style: TextStyle(color: _mutedColor, fontSize: 11),
            )
          else
            DropdownButtonFormField<String>(
              key: ValueKey(_employeeId),
              initialValue: _employeeId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Funcionário',
                isDense: true,
              ),
              items: activeEmployees
                  .map(
                    (employee) => DropdownMenuItem(
                      value: employee.id,
                      child: Text('${employee.name} • ${employee.role}'),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() {
                if (value != _employeeId) {
                  _intervalStart = null;
                  _intervalEnd = null;
                  _noInterval = false;
                }
                _employeeId = value;
                _syncDefaultContract();
              }),
            ),
          const SizedBox(height: 12),
        ] else if (widget.employeesLoading) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
        ] else if (widget.employeeLoadError != null) ...[
          Text(
            widget.employeeLoadError!,
            style: const TextStyle(color: _redColor, fontSize: 11),
          ),
          const SizedBox(height: 12),
        ],
        if (_employeeContracts.isNotEmpty) ...[
          _eyebrow('TRABALHO / CONTRATO'),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: ValueKey('contract-${_selectedEmployee?.id}-$_contractId'),
            initialValue: _selectedContract?.id,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Contrato deste plantão',
              prefixIcon: Icon(Icons.work_outline, size: 18),
              isDense: true,
            ),
            items: _employeeContracts
                .map(
                  (contract) => DropdownMenuItem(
                    value: contract.id,
                    child: Text(
                      '${contract.institution} • ${contract.role}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() {
              _contractId = value;
            }),
          ),
          const SizedBox(height: 12),
        ],
        _eyebrow(
          !_isEditing && _repeatWeekly
              ? 'ESCALA E DATA INICIAL'
              : 'DATA DO PLANTÃO',
        ),
        const SizedBox(height: 6),
        if (!_isEditing) ...[
          Row(
            children: [
              Expanded(
                child: _modeChip(
                  label: 'Dia único',
                  selected: !_repeatWeekly,
                  onTap: () => setState(() => _repeatWeekly = false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _modeChip(
                  label: 'Repetir na semana',
                  selected: _repeatWeekly,
                  onTap: () => setState(() {
                    _repeatWeekly = true;
                    if (_selectedWeekdays.isEmpty) {
                      _selectedWeekdays.add(_date.weekday);
                    }
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        _choice(
          !_isEditing && _repeatWeekly
              ? 'A partir de ${DateFormat('dd/MM/yyyy').format(_date)}'
              : DateFormat('dd/MM/yyyy').format(_date),
          Icons.calendar_today_outlined,
          _pickDate,
        ),
        if (!_isEditing && _repeatWeekly) ...[
          const SizedBox(height: 10),
          _box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _eyebrow('DIAS DA SEMANA'),
                const SizedBox(height: 8),
                Row(
                  children: _weekdayOptions.map((entry) {
                    final weekday = entry.$1;
                    final label = entry.$2;
                    final selected = _selectedWeekdays.contains(weekday);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => setState(() {
                            if (selected) {
                              _selectedWeekdays.remove(weekday);
                            } else {
                              _selectedWeekdays.add(weekday);
                            }
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected
                                  ? _blueSurfaceColor
                                  : _backgroundColor,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: selected
                                    ? _blueColor
                                    : _panelBorderColor,
                              ),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                color: selected ? _blueColor : _mutedColor,
                                fontSize: 10,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                _eyebrow('PERÍODO DA REPETIÇÃO'),
                const SizedBox(height: 8),
                Row(
                  children: _repeatOptions.map((entry) {
                    final weeks = entry.$1;
                    final label = entry.$2;
                    final selected = _repeatWeeks == weeks;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _modeChip(
                          label: label,
                          selected: selected,
                          onTap: () => setState(() => _repeatWeeks = weeks),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Text(
                  targetDates.isEmpty
                      ? 'Selecione pelo menos 1 dia da semana.'
                      : '${targetDates.length} ${targetDates.length == 1 ? 'plantão selecionado' : 'plantões selecionados'}: '
                            '${targetDates.take(5).map((d) => DateFormat('dd/MM').format(d)).join(', ')}'
                            '${targetDates.length > 5 ? ' (+${targetDates.length - 5})' : ''}',
                  style: TextStyle(
                    color: targetDates.isEmpty ? _redColor : _blueColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _eyebrow('INÍCIO'),
                  const SizedBox(height: 6),
                  _choice(
                    _formatTime24(_start),
                    Icons.schedule,
                    () => _pickTime(true),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _eyebrow('FIM'),
                  const SizedBox(height: 6),
                  _choice(
                    _formatTime24(_end),
                    Icons.schedule,
                    () => _pickTime(false),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _showAdvancedTime = !_showAdvancedTime),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _panelColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (_endDayOffset > 0 || _showAdvancedTime)
                    ? _blueColor.withValues(alpha: 0.6)
                    : _panelBorderColor,
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.public_outlined, size: 15, color: _blueColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Múltiplos dias & Fuso: ${_endDayOptions[_endDayOffset].$2} • $_timeZoneId',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  _showAdvancedTime ? Icons.expand_less : Icons.expand_more,
                  size: 18,
                  color: _mutedColor,
                ),
              ],
            ),
          ),
        ),
        if (_showAdvancedTime) ...[
          const SizedBox(height: 10),
          _box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _eyebrow('DIAS CONSECUTIVOS DE TÉRMINO'),
                const SizedBox(height: 6),
                Row(
                  children: _endDayOptions.map((entry) {
                    final offset = entry.$1;
                    final label = entry.$2;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: _modeChip(
                          label: label,
                          selected: _endDayOffset == offset,
                          onTap: () => setState(() => _endDayOffset = offset),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('tz-$_timeZoneId'),
                  initialValue: _timeZoneId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Fuso horário do plantão (DST automático)',
                    prefixIcon: Icon(Icons.public_outlined, size: 18),
                    isDense: true,
                  ),
                  items: timeZoneOptionsIncluding(_timeZoneId)
                      .map(
                        (option) => DropdownMenuItem(
                          value: option.id,
                          child: Text(
                            option.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _timeZoneId = value);
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        _box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _eyebrow('INTERVALO REALIZADO'),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _choice(
                      _intervalStart == null
                          ? 'Início'
                          : _formatTime24(_intervalStart!),
                      Icons.free_breakfast_outlined,
                      _pickIntervalStart,
                      compact: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _choice(
                      _intervalEnd == null
                          ? 'Fim'
                          : _formatTime24(_intervalEnd!),
                      Icons.free_breakfast_outlined,
                      _pickIntervalEnd,
                      compact: true,
                    ),
                  ),
                ],
              ),
              if (selectedEmployee != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Padrão da jornada: ${selectedEmployee.jornada.defaultBreakMinutes} min.',
                  style: const TextStyle(color: _mutedColor, fontSize: 10),
                ),
              ],
              if ((selectedEmployee?.jornada.defaultBreakMinutes ?? 0) > 0)
                Material(
                  color: Colors.transparent,
                  child: CheckboxListTile(
                    value: _noInterval,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Não houve intervalo neste plantão',
                      style: TextStyle(fontSize: 11),
                    ),
                    onChanged: (value) => setState(() {
                      _noInterval = value ?? false;
                      if (_noInterval) {
                        _intervalStart = null;
                        _intervalEnd = null;
                      }
                    }),
                  ),
                ),
              if (_intervalStart != null || _intervalEnd != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(() {
                      _intervalStart = null;
                      _intervalEnd = null;
                      _noInterval = false;
                    }),
                    child: const Text('Limpar intervalo'),
                  ),
                ),
            ],
          ),
        ),
        if (liveConflicts.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _redSurfaceColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _redBorderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.block, size: 15, color: _redColor),
                    SizedBox(width: 6),
                    Text(
                      'CONFLITO DE ESCALA — BLOQUEADO',
                      style: TextStyle(
                        color: _redColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  liveConflicts.first.message,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
        if (liveRisks.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF261D12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _orangeColor.withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 15,
                      color: _orangeColor,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'ALERTA DE JORNADA ILEGAL OU INSEGURA',
                      style: TextStyle(
                        color: _orangeColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...liveRisks.map((risk) {
                  final riskColor =
                      risk.severity == ScheduleRiskSeverity.illegal
                      ? _redColor
                      : _orangeColor;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${risk.badgeLabel} • ${risk.title}',
                          style: TextStyle(
                            color: riskColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          risk.description,
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _redSurfaceColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _redBorderColor),
            ),
            child: Text(
              _error!,
              style: const TextStyle(color: _redColor, fontSize: 11),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed:
              _saving ||
                  widget.employeesLoading ||
                  selectedEmployee == null ||
                  widget.employeeLoadError != null
              ? null
              : _save,
          style: FilledButton.styleFrom(
            backgroundColor: _blueColor,
            foregroundColor: _backgroundColor,
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.3,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _isEditing
                      ? 'ATUALIZAR PLANTÃO'
                      : (_repeatWeekly && targetDates.length > 1
                            ? 'SALVAR ${targetDates.length} PLANTÕES'
                            : 'SALVAR PLANTÃO'),
                ),
        ),
      ],
    );
  }

  Widget _modeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(9),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? _blueSurfaceColor : _panelColor,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: selected ? _blueColor : _panelBorderColor),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: selected ? _blueColor : _mutedColor,
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    ),
  );

  Widget _choice(
    String value,
    IconData icon,
    VoidCallback action, {
    bool compact = false,
  }) => InkWell(
    onTap: action,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 10 : 13,
      ),
      decoration: BoxDecoration(
        color: compact ? _backgroundColor : _panelColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _panelBorderColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: _blueColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: compact ? 11 : 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _eyebrow(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 9,
      color: _mutedColor,
      letterSpacing: 1.2,
      fontWeight: FontWeight.w700,
    ),
  );

  Widget _box({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _panelBorderColor),
    ),
    child: child,
  );
}

class MonthlyPage extends StatefulWidget {
  const MonthlyPage({
    super.key,
    required this.records,
    required this.employees,
    required this.isRh,
    required this.onDelete,
    this.onEdit,
    this.contracts = const [],
  });

  final List<Plantao> records;
  final List<Employee> employees;
  final List<WorkContract> contracts;
  final bool isRh;
  final Future<void> Function(Plantao) onDelete;
  final ValueChanged<Plantao>? onEdit;

  @override
  State<MonthlyPage> createState() => _MonthlyPageState();
}

class _MonthlyPageState extends State<MonthlyPage> {
  DateTime _month = DateTime.now();
  DateTime? _selectedDay;
  String _selectedEmployeeId = '';
  String _selectedContractId = '';

  @override
  Widget build(BuildContext context) {
    Employee? selectedEmployee;
    if (widget.isRh) {
      for (final employee in widget.employees) {
        if (employee.id == _selectedEmployeeId) {
          selectedEmployee = employee;
          break;
        }
      }
    }
    final activeContracts = widget.contracts.where((c) => c.active).toList();
    if (_selectedContractId.isNotEmpty &&
        !activeContracts.any((c) => c.id == _selectedContractId)) {
      _selectedContractId = '';
    }
    final monthRecords = widget.records
        .where(
          (item) =>
              item.date.year == _month.year && item.date.month == _month.month,
        )
        .toList();
    final selectedEmployeeId = selectedEmployee?.id;
    final items = widget.isRh
        ? (selectedEmployeeId == null
              ? monthRecords
              : monthRecords
                    .where((item) => item.employeeId == selectedEmployeeId)
                    .toList())
        : (_selectedContractId.isEmpty
              ? monthRecords
              : monthRecords
                    .where((item) => item.contractId == _selectedContractId)
                    .toList());
    final total = items.fold(0.0, (hours, item) => hours + item.effectiveHours);
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final avgWeeklyHours = total / (daysInMonth / 7);
    final monthBattery = calculateHumanBatterySnapshot(
      avgWeeklyHours,
      fatigue: widget.isRh && selectedEmployeeId == null
          ? FatigueBreakdown.empty
          : calculateMonthlyAverageWeeklyFatigue(
              records: widget.records,
              month: _month,
              employeeId: widget.isRh ? selectedEmployeeId : null,
            ),
    );

    final unlinkedHours = items
        .where((item) => item.employeeId == null)
        .fold(0.0, (hours, item) => hours + item.effectiveHours);
    final workload = selectedEmployee == null
        ? null
        : calculateEmployeeMonthlyWorkload(
            employee: selectedEmployee,
            records: widget.records,
            month: _month,
          );
    final thirdMetric = workload == null
        ? items
              .map((item) => item.employeeId)
              .whereType<String>()
              .toSet()
              .length
              .toString()
        : '${workload.balanceHours >= 0 ? '+' : ''}${_formatCompactHours(workload.balanceHours.abs())}';

    final firstDay = DateTime(_month.year, _month.month, 1);
    final leadingDays = firstDay.weekday - 1;
    final visibleItems = _selectedDay == null
        ? items
        : items
              .where(
                (item) =>
                    item.date.year == _selectedDay!.year &&
                    item.date.month == _selectedDay!.month &&
                    item.date.day == _selectedDay!.day,
              )
              .toList();

    final groupedByWeek = <DateTime, List<Plantao>>{};
    for (final item in visibleItems) {
      final key = _weekStartFor(item.date);
      groupedByWeek.putIfAbsent(key, () => []).add(item);
    }
    final sortedWeeks = groupedByWeek.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Mês anterior',
              onPressed: () => setState(() {
                _month = DateTime(_month.year, _month.month - 1);
                _selectedDay = null;
              }),
              icon: const Icon(Icons.chevron_left, size: 22),
            ),
            Text(
              _capitalize(DateFormat('MMMM yyyy', 'pt_BR').format(_month)),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            IconButton(
              tooltip: 'Próximo mês',
              onPressed: () => setState(() {
                _month = DateTime(_month.year, _month.month + 1);
                _selectedDay = null;
              }),
              icon: const Icon(Icons.chevron_right, size: 22),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _box(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              if (!widget.isRh || selectedEmployee != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'BATERIA HUMANA',
                            style: TextStyle(
                              color: _mutedColor,
                              fontSize: 9,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${monthBattery.percent}%',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Text(
                            'média semanal do mês (a tela Resumo mostra a semana atual)',
                            style: TextStyle(color: _mutedColor, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      monthBattery.label,
                      style: TextStyle(
                        color: monthBattery.color,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                      ),
                    ),
                    const SizedBox(width: 10),
                    HumanBatteryIcon(
                      percent: monthBattery.percent,
                      color: monthBattery.color,
                      width: 24,
                      height: 38,
                      showPercent: false,
                    ),
                  ],
                ),
                const Divider(height: 22, color: _panelBorderColor),
              ],
              Row(
                children: const ['S', 'T', 'Q', 'Q', 'S', 'S', 'D']
                    .map(
                      (day) => Expanded(
                        child: Center(
                          child: Text(
                            day,
                            style: const TextStyle(
                              color: _mutedColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 42,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisExtent: 38,
                ),
                itemBuilder: (context, index) {
                  final dayNumber = index - leadingDays + 1;
                  if (dayNumber < 1 || dayNumber > daysInMonth) {
                    return const SizedBox.shrink();
                  }
                  final day = DateTime(_month.year, _month.month, dayNumber);
                  final dayItems = items
                      .where((item) => item.date.day == dayNumber)
                      .toList();
                  final selected =
                      _selectedDay?.year == day.year &&
                      _selectedDay?.month == day.month &&
                      _selectedDay?.day == day.day;
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() {
                      _selectedDay = selected ? null : day;
                    }),
                    child: Container(
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: selected
                            ? _blueSurfaceColor
                            : Colors.transparent,
                        border: selected ? Border.all(color: _blueColor) : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$dayNumber',
                            style: TextStyle(
                              color: selected ? _blueColor : Colors.white,
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          if (dayItems.isNotEmpty)
                            Container(
                              width: 4,
                              height: 4,
                              margin: const EdgeInsets.only(top: 2),
                              decoration: BoxDecoration(
                                color:
                                    dayItems.any(
                                      (item) => item.durationHours >= 12,
                                    )
                                    ? _orangeColor
                                    : _blueColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const Divider(height: 20, color: _panelBorderColor),
              Row(
                children: [
                  _legendDot(_blueColor),
                  const SizedBox(width: 6),
                  const Text(
                    'Plantão',
                    style: TextStyle(color: _mutedColor, fontSize: 10),
                  ),
                  const SizedBox(width: 16),
                  _legendDot(_orangeColor),
                  const SizedBox(width: 6),
                  const Text(
                    '12h ou mais',
                    style: TextStyle(color: _mutedColor, fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (widget.isRh) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _selectedEmployeeId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Fechamento por funcionário',
              isDense: true,
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('Toda a equipe')),
              ...widget.employees.map(
                (employee) => DropdownMenuItem(
                  value: employee.id,
                  child: Text(employee.name),
                ),
              ),
            ],
            onChanged: (value) => setState(() {
              _selectedEmployeeId = value ?? '';
              _selectedDay = null;
            }),
          ),
        ] else if (activeContracts.length > 1) ...[
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _selectedContractId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Filtrar por trabalho',
              prefixIcon: Icon(Icons.work_outline, size: 18),
              isDense: true,
            ),
            items: [
              const DropdownMenuItem(
                value: '',
                child: Text('Todos os trabalhos (consolidado)'),
              ),
              ...activeContracts.map(
                (contract) => DropdownMenuItem(
                  value: contract.id,
                  child: Text(contract.institution),
                ),
              ),
            ],
            onChanged: (value) => setState(() {
              _selectedContractId = value ?? '';
              _selectedDay = null;
            }),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _metric(_formatCompactHours(total), 'HORAS NO MÊS'),
            ),
            const SizedBox(width: 8),
            Expanded(child: _metric('${items.length}', 'PLANTÕES')),
            if (widget.isRh) ...[
              const SizedBox(width: 8),
              Expanded(
                child: _metric(
                  thirdMetric,
                  workload == null ? 'FUNCIONÁRIOS' : 'SALDO REF.',
                ),
              ),
            ],
          ],
        ),
        if (widget.isRh && workload != null) ...[
          const SizedBox(height: 8),
          _box(
            child: Text(
              'Previsto proporcional: ${_formatCompactHours(workload.expectedHours)} • '
              'Trabalhado: ${_formatCompactHours(workload.workedHours)}\n'
              'Saldo comparativo proporcional à carga semanal cadastrada.',
              style: const TextStyle(color: _mutedColor, fontSize: 10),
            ),
          ),
        ],
        if (widget.isRh && selectedEmployee == null && unlinkedHours > 0) ...[
          const SizedBox(height: 8),
          _box(
            child: Text(
              '${_formatCompactHours(unlinkedHours)} de registros antigos sem funcionário vinculado aparecem apenas no total geral.',
              style: const TextStyle(color: _mutedColor, fontSize: 10),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (_selectedDay != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _blueSurfaceColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _blueColor.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.filter_alt_outlined,
                  size: 15,
                  color: _blueColor,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Filtrando dia ${DateFormat('dd/MM/yyyy').format(_selectedDay!)}',
                    style: const TextStyle(
                      color: _blueColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _selectedDay = null),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text(
                    'Ver mês inteiro',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (visibleItems.isEmpty)
          _box(
            child: Text(
              _selectedDay == null
                  ? 'Nenhum plantão neste mês.'
                  : 'Nenhum plantão nesta data.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _mutedColor, fontSize: 11),
            ),
          ),
        for (final weekStart in sortedWeeks) ...[
          _weekHeader(weekStart, groupedByWeek[weekStart]!),
          const SizedBox(height: 8),
          for (final item in groupedByWeek[weekStart]!)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ShiftListCard(
                record: item,
                showEmployeeName: widget.isRh && selectedEmployee == null,
                riskBadges: shiftRiskBadges(
                  shift: item,
                  allEmployeeRecords: widget.records,
                ),
                trailingAction: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.onEdit != null)
                      IconButton(
                        tooltip: 'Editar plantão',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => widget.onEdit!(item),
                        icon: const Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: _blueColor,
                        ),
                      ),
                    IconButton(
                      tooltip: widget.isRh
                          ? 'Arquivar plantão'
                          : 'Remover plantão',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _confirmDelete(context, item),
                      icon: Icon(
                        widget.isRh ? Icons.close : Icons.delete_outline,
                        size: 16,
                        color: _mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context, Plantao item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _panelColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _panelBorderColor),
        ),
        title: Text(
          widget.isRh ? 'Arquivar plantão?' : 'Remover plantão?',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Text(
          '${_formatHeaderDate(item.date)} • ${DateFormat('HH:mm').format(item.start)} → ${DateFormat('HH:mm').format(item.end)}'
          '${item.contractName != null ? '\nTrabalho: ${item.contractName}' : ''}',
          style: const TextStyle(color: _mutedColor, fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _redColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(widget.isRh ? 'Arquivar' : 'Remover'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.onDelete(item);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isRh ? 'Plantão arquivado' : 'Plantão removido'),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _redColor,
          content: Text('Não foi possível remover o plantão: $error'),
        ),
      );
    }
  }

  Widget _weekHeader(DateTime weekStart, List<Plantao> weekItems) {
    final weekEnd = weekStart.add(const Duration(days: 6));
    final weekHours = weekItems.fold(
      0.0,
      (total, item) => total + item.effectiveHours,
    );
    final startLabel = DateFormat(
      'dd MMM',
      'pt_BR',
    ).format(weekStart).replaceAll('.', '').toUpperCase();
    final endLabel = DateFormat(
      'dd MMM',
      'pt_BR',
    ).format(weekEnd).replaceAll('.', '').toUpperCase();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          '$startLabel - $endLabel',
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 10,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          _formatCompactHours(weekHours),
          style: const TextStyle(
            color: _blueColor,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _legendDot(Color color) => Container(
    width: 6,
    height: 6,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _metric(String value, String label) => _box(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 9,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );

  Widget _box({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _panelBorderColor),
    ),
    child: child,
  );
}

class ReportPage extends StatefulWidget {
  const ReportPage({
    super.key,
    required this.records,
    required this.employees,
    this.contracts = const [],
    this.isRh = false,
    this.onSharePdf,
  });

  final List<Plantao> records;
  final List<Employee> employees;
  final List<WorkContract> contracts;
  final bool isRh;
  final Future<void> Function(Uint8List bytes, String filename)? onSharePdf;

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  DateTime _month = DateTime.now();
  bool _exported = false;
  bool _pdfShared = false;
  bool _sharingPdf = false;
  bool _csvExported = false;
  int? _encryptedCount;

  /// Guarda uma cópia cifrada (AES-256-GCM) do relatório no aparelho.
  /// O cofre vem do Riverpod; sem ProviderScope (testes de tela), não salva.
  Future<void> _storeEncrypted(Uint8List bytes, String filename) async {
    try {
      final vault = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(reportVaultProvider);
      await vault.save(filename: filename, bytes: bytes);
      final count = (await vault.list()).length;
      if (mounted) setState(() => _encryptedCount = count);
    } catch (error) {
      debugPrint('Cópia cifrada do relatório não salva: $error');
    }
  }

  int _weeksOverLimit(List<Plantao> monthItems) {
    final hoursByWeek = <DateTime, double>{};
    for (final item in monthItems) {
      final week = _weekStartFor(item.date);
      hoursByWeek[week] = (hoursByWeek[week] ?? 0) + item.effectiveHours;
    }
    return hoursByWeek.values
        .where((hours) => hours > _weeklySafeLimitHours)
        .length;
  }

  Future<void> _generate(BuildContext context) async {
    final bytes = await buildMonthlyReportPdf(
      month: _month,
      allRecords: widget.records,
      employees: widget.employees,
      contracts: widget.contracts,
      isRh: widget.isRh,
    );
    await _storeEncrypted(
      bytes,
      'plantao-legal-${DateFormat('yyyy-MM').format(_month)}.pdf',
    );
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'plantao-legal-${DateFormat('yyyy-MM').format(_month)}.pdf',
    );
    if (mounted) setState(() => _exported = true);
  }

  Future<void> _sharePdf(BuildContext context) async {
    if (_sharingPdf) return;
    setState(() => _sharingPdf = true);
    try {
      final bytes = await buildMonthlyReportPdf(
        month: _month,
        allRecords: widget.records,
        employees: widget.employees,
        contracts: widget.contracts,
        isRh: widget.isRh,
      );
      final filename =
          'plantao-legal-${DateFormat('yyyy-MM').format(_month)}.pdf';
      await _storeEncrypted(bytes, filename);
      final monthTitle = _capitalize(
        DateFormat('MMMM yyyy', 'pt_BR').format(_month),
      );
      if (widget.onSharePdf != null) {
        await widget.onSharePdf!(bytes, filename);
      } else {
        await Printing.sharePdf(
          bytes: bytes,
          filename: filename,
          subject: 'Relatório Mensal - Plantão Legal ($monthTitle)',
          body:
              'Relatório mensal de plantões referente a $monthTitle gerado localmente no Plantão Legal.',
        );
      }
      if (!context.mounted) return;
      setState(() {
        _pdfShared = true;
        _sharingPdf = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: _greenButtonColor,
          content: Text(
            'Relatório PDF pronto para compartilhar (WhatsApp / apps)!',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      setState(() => _sharingPdf = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _redColor,
          content: Text('Não foi possível compartilhar o PDF: $error'),
        ),
      );
    }
  }

  Future<void> _exportCsv(BuildContext context) async {
    try {
      final csvContent = buildMonthlyReportCsv(
        month: _month,
        allRecords: widget.records,
        employees: widget.employees,
        contracts: widget.contracts,
        isRh: widget.isRh,
      );
      await _storeEncrypted(
        Uint8List.fromList(utf8.encode(csvContent)),
        'plantao-legal-${DateFormat('yyyy-MM').format(_month)}.csv',
      );
      await exportCsvFile(
        csvContent: csvContent,
        filename: 'plantao-legal-${DateFormat('yyyy-MM').format(_month)}.csv',
      );
      if (!context.mounted) return;
      setState(() => _csvExported = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: _greenButtonColor,
          content: Text('Planilha Excel (.csv) exportada com sucesso!'),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _redColor,
          content: Text('Não foi possível exportar o CSV: $error'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.records
        .where(
          (item) =>
              item.date.year == _month.year && item.date.month == _month.month,
        )
        .toList();
    final total = items.fold(0.0, (hours, item) => hours + item.effectiveHours);
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final averageWeekly = total / (daysInMonth / 7);
    final weeksOverLimit = _weeksOverLimit(items);
    final workloads = widget.isRh
        ? widget.employees
              .map(
                (employee) => (
                  employee: employee,
                  workload: calculateEmployeeMonthlyWorkload(
                    employee: employee,
                    records: widget.records,
                    month: _month,
                  ),
                ),
              )
              .toList()
        : const [];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Mês anterior',
              onPressed: () => setState(() {
                _month = DateTime(_month.year, _month.month - 1);
                _exported = false;
                _pdfShared = false;
                _csvExported = false;
              }),
              icon: const Icon(Icons.chevron_left, size: 22),
            ),
            Text(
              _capitalize(DateFormat('MMMM yyyy', 'pt_BR').format(_month)),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            IconButton(
              tooltip: 'Próximo mês',
              onPressed: () => setState(() {
                _month = DateTime(_month.year, _month.month + 1);
                _exported = false;
                _pdfShared = false;
                _csvExported = false;
              }),
              icon: const Icon(Icons.chevron_right, size: 22),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _metricCard(_formatCompactHours(total), 'HORAS NO MÊS'),
            ),
            const SizedBox(width: 8),
            Expanded(child: _metricCard('${items.length}', 'PLANTÕES')),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                _formatHoursAndMinutes(averageWeekly),
                'MÉDIA SEMANAL',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _metricCard(
                '$weeksOverLimit',
                'SEMANAS > 60H',
                valueColor: weeksOverLimit > 0 ? _redColor : Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _statusCard(
          icon: weeksOverLimit > 0
              ? Icons.warning_amber_rounded
              : Icons.check_circle_outline,
          color: weeksOverLimit > 0 ? _redColor : _greenColor,
          backgroundColor: weeksOverLimit > 0
              ? _redSurfaceColor
              : _greenSurfaceColor,
          borderColor: weeksOverLimit > 0 ? _redBorderColor : _greenBorderColor,
          title: weeksOverLimit > 0
              ? 'Acima do limite NR-17'
              : 'Dentro do limite NR-17',
          description: weeksOverLimit > 0
              ? '$weeksOverLimit semana(s) ultrapassaram o limite de 60h semanais.'
              : 'Limite: 60h semanais (NR-17 / OMS)',
        ),
        const SizedBox(height: 8),
        _statusCard(
          icon: Icons.lock_outline,
          color: _blueColor,
          backgroundColor: _panelColor,
          borderColor: _panelBorderColor,
          title: 'Processamento 100% local',
          description: _encryptedCount == null
              ? 'Os relatórios PDF e Excel (CSV) são gerados localmente, sem envio externo. A cópia guardada no aparelho é cifrada com AES-256-GCM.'
              : 'Gerado localmente, sem envio externo. $_encryptedCount relatório(s) guardado(s) cifrado(s) com AES-256-GCM neste aparelho.',
        ),
        if (widget.isRh) ...[
          const SizedBox(height: 16),
          const Text(
            'FECHAMENTO POR FUNCIONÁRIO',
            style: TextStyle(
              color: _mutedColor,
              fontSize: 10,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (workloads.isEmpty)
            _reportCard(
              child: const Text(
                'Cadastre funcionários para consultar o fechamento individual.',
                style: TextStyle(color: _mutedColor, fontSize: 11),
              ),
            ),
          ...workloads.map((entry) {
            final workload = entry.workload;
            final entryBalance = workload.balanceHours;
            return Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: _reportCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.employee.name,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatCompactHours(workload.workedHours)} trabalhadas • '
                      '${_formatCompactHours(workload.expectedHours)} previstas • '
                      '${workload.shiftCount} plantões',
                      style: const TextStyle(color: _mutedColor, fontSize: 10),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Saldo comparativo: ${entryBalance >= 0 ? '+' : ''}${_formatCompactHours(entryBalance.abs())}',
                      style: const TextStyle(color: _blueColor, fontSize: 10),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
        if (!widget.isRh &&
            widget.contracts.where((c) => c.active).length > 1) ...[
          const SizedBox(height: 16),
          const Text(
            'RESUMO POR TRABALHO NO MÊS',
            style: TextStyle(
              color: _mutedColor,
              fontSize: 10,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _reportCard(
            child: Column(
              children: widget.contracts.where((c) => c.active).map((contract) {
                final contractItems = items
                    .where((item) => item.contractId == contract.id)
                    .toList();
                final contractHours = contractItems.fold(
                  0.0,
                  (hours, item) => hours + item.effectiveHours,
                );
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          contract.institution,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      Text(
                        '${_formatCompactHours(contractHours)} • ${contractItems.length} plantões',
                        style: const TextStyle(
                          color: _blueColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'REGISTROS DO MÊS',
          style: TextStyle(
            color: _mutedColor,
            fontSize: 10,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (items.isEmpty)
          _reportCard(
            child: const Text(
              'Nenhum plantão registrado neste mês.',
              style: TextStyle(color: _mutedColor, fontSize: 11),
            ),
          ),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _ShiftListCard(
              record: item,
              showEmployeeName: widget.isRh,
              riskBadges: shiftRiskBadges(
                shift: item,
                allEmployeeRecords: widget.records,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (!_exported) ...[
          FilledButton.icon(
            onPressed: () => _generate(context),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: const Text('GERAR RELATÓRIO PDF'),
            style: FilledButton.styleFrom(
              backgroundColor: _blueColor,
              foregroundColor: _backgroundColor,
              minimumSize: const Size.fromHeight(48),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ] else ...[
          FilledButton.icon(
            onPressed: () => _generate(context),
            icon: const Icon(Icons.check, size: 18),
            label: const Text('RELATÓRIO PRONTO'),
            style: FilledButton.styleFrom(
              backgroundColor: _greenButtonColor,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _generate(context),
            icon: const Icon(Icons.download_outlined, size: 16),
            label: const Text('BAIXAR PDF NOVAMENTE'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _blueColor,
              backgroundColor: _panelColor,
              side: BorderSide(color: _blueColor.withValues(alpha: 0.45)),
              minimumSize: const Size.fromHeight(44),
              textStyle: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _sharingPdf ? null : () => _sharePdf(context),
          icon: _sharingPdf
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(_pdfShared ? Icons.check : Icons.share_outlined, size: 17),
          label: Text(
            _sharingPdf
                ? 'PREPARANDO PDF...'
                : (_pdfShared
                      ? 'PDF COMPARTILHADO'
                      : 'COMPARTILHAR PDF (WHATSAPP)'),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: _greenColor,
            backgroundColor: _panelColor,
            side: BorderSide(
              color: _greenColor.withValues(alpha: _pdfShared ? 0.7 : 0.45),
            ),
            minimumSize: const Size.fromHeight(46),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _exportCsv(context),
          icon: Icon(
            _csvExported ? Icons.check : Icons.table_view_outlined,
            size: 17,
          ),
          label: Text(
            _csvExported ? 'EXCEL (CSV) EXPORTADO' : 'EXPORTAR EXCEL (CSV)',
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: _csvExported ? _greenColor : Colors.white,
            backgroundColor: _panelColor,
            side: BorderSide(
              color: _csvExported
                  ? _greenColor.withValues(alpha: 0.5)
                  : _panelBorderColor,
            ),
            minimumSize: const Size.fromHeight(46),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    );
  }

  Widget _metricCard(
    String value,
    String label, {
    Color valueColor = Colors.white,
  }) => _reportCard(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 9,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );

  Widget _statusCard({
    required IconData icon,
    required Color color,
    required Color backgroundColor,
    required Color borderColor,
    required String title,
    required String description,
  }) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: borderColor),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: color),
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
              Text(
                description,
                style: const TextStyle(color: _mutedColor, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _reportCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _panelBorderColor),
    ),
    child: child,
  );
}

class _PlantaoShieldLogo extends StatelessWidget {
  const _PlantaoShieldLogo({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Escudo do Plantão Legal',
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _PlantaoShieldPainter()),
    ),
  );
}

class _PlantaoShieldPainter extends CustomPainter {
  const _PlantaoShieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final shield = Path()
      ..moveTo(width * 0.5, height * 0.06)
      ..cubicTo(
        width * 0.63,
        height * 0.13,
        width * 0.79,
        height * 0.18,
        width * 0.9,
        height * 0.24,
      )
      ..lineTo(width * 0.86, height * 0.57)
      ..cubicTo(
        width * 0.83,
        height * 0.76,
        width * 0.67,
        height * 0.9,
        width * 0.5,
        height * 0.97,
      )
      ..cubicTo(
        width * 0.33,
        height * 0.9,
        width * 0.17,
        height * 0.76,
        width * 0.14,
        height * 0.57,
      )
      ..lineTo(width * 0.1, height * 0.24)
      ..cubicTo(
        width * 0.21,
        height * 0.18,
        width * 0.37,
        height * 0.13,
        width * 0.5,
        height * 0.06,
      )
      ..close();
    final shadowPaint = Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.035);
    canvas.drawPath(shield.shift(Offset(0, height * 0.025)), shadowPaint);
    canvas.drawPath(
      shield,
      Paint()
        ..color = const Color(0xFF111A35)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      shield,
      Paint()
        ..color = const Color(0xFF4263FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.065
        ..strokeJoin = StrokeJoin.round,
    );

    final deviceBody = RRect.fromRectAndRadius(
      Rect.fromLTRB(width * 0.32, height * 0.26, width * 0.68, height * 0.75),
      Radius.circular(width * 0.045),
    );
    canvas.drawRRect(deviceBody, Paint()..color = const Color(0xFFDCE4F3));
    final deviceScreen = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        width * 0.355,
        height * 0.315,
        width * 0.645,
        height * 0.715,
      ),
      Radius.circular(width * 0.025),
    );
    canvas.drawRRect(deviceScreen, Paint()..color = const Color(0xFF172A72));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(width * 0.42, height * 0.22, width * 0.58, height * 0.29),
        Radius.circular(width * 0.025),
      ),
      Paint()..color = const Color(0xFFDCE4F3),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(width * 0.37, height * 0.37, width * 0.63, height * 0.47),
        Radius.circular(width * 0.018),
      ),
      Paint()..color = const Color(0xFF36A4F5),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(width * 0.37, height * 0.56, width * 0.63, height * 0.65),
        Radius.circular(width * 0.018),
      ),
      Paint()..color = const Color(0xFF435BEB),
    );
    final pulse = Path()
      ..moveTo(width * 0.37, height * 0.525)
      ..lineTo(width * 0.43, height * 0.525)
      ..lineTo(width * 0.46, height * 0.49)
      ..lineTo(width * 0.49, height * 0.56)
      ..lineTo(width * 0.52, height * 0.51)
      ..lineTo(width * 0.55, height * 0.525)
      ..lineTo(width * 0.63, height * 0.525);
    canvas.drawPath(
      pulse,
      Paint()
        ..color = const Color(0xFFE9F1FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.018
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final badgeCenter = Offset(width * 0.265, height * 0.34);
    canvas.drawCircle(
      badgeCenter,
      width * 0.105,
      Paint()..color = const Color(0xFFE93448),
    );
    final exclamation = TextPainter(
      text: TextSpan(
        text: '!',
        style: TextStyle(
          color: Colors.white,
          fontSize: width * 0.13,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    exclamation.paint(
      canvas,
      Offset(
        badgeCenter.dx - exclamation.width / 2,
        badgeCenter.dy - exclamation.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _PlantaoShieldPainter oldDelegate) => false;
}

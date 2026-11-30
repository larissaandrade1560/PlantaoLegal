import 'dart:async';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'firebase_options.dart';
import 'models/employee.dart';
import 'models/plantao.dart';
import 'models/user_profile.dart';
import 'screens/employee_management_page.dart';
import 'screens/profile_access_page.dart';
import 'services/employee_repository.dart';
import 'services/night_hours_calculator.dart';
import 'services/plantao_repository.dart';
import 'services/user_profile_repository.dart';
import 'services/workload_calculator.dart';

const _backgroundColor = Color(0xFF0C0F14);
const _panelColor = Color(0xFF151A20);
const _panelBorderColor = Color(0xFF29313A);
const _mutedColor = Color(0xFF8994A1);
const _blueColor = Color(0xFF4F9FFF);
const _orangeColor = Color(0xFFF08A3C);
const _greenColor = Color(0xFF29A35A);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  Intl.defaultLocale = 'pt_BR';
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
  runApp(PlantaoLegalApp(auth: auth, firestore: firestore));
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
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontFamily: 'monospace',
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _backgroundColor,
          labelStyle: const TextStyle(color: _mutedColor, fontSize: 12),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: _panelBorderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: _blueColor),
          ),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: _backgroundColor,
          indicatorColor: Color(0xFF1D2D40),
          labelTextStyle: WidgetStatePropertyAll(
            TextStyle(fontSize: 9, fontFamily: 'monospace'),
          ),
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
                  const Center(child: _PlantaoShieldLogo(size: 168)),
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
                  const SizedBox(height: 32),
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          controller: _email,
                          label: 'E-mail',
                          icon: Icons.email_outlined,
                          validator: _validateEmail,
                        ),
                        const SizedBox(height: 12),
                        _field(
                          controller: _password,
                          label: 'Senha',
                          icon: Icons.lock_outline,
                          obscure: true,
                          validator: (value) => (value == null || value.isEmpty)
                              ? 'Informe sua senha.'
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
                          onPressed: _loading ? null : _login,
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
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: obscure ? TextInputType.text : TextInputType.emailAddress,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: _panelColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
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

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _loading = false;
  String? _error;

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
      await user.updateDisplayName(_name.text.trim());
      await firestore.collection('usuarios').doc(user.uid).set({
        'uid': user.uid,
        'nome': _name.text.trim(),
        'email': user.email,
        'role': 'pessoal',
        'status': 'pending',
        'employeeId': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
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
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                    const Icon(
                      Icons.person_add_alt_1,
                      size: 48,
                      color: _blueColor,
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
                      validator: _validateEmail,
                    ),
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
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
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
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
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

class MainPage extends StatefulWidget {
  const MainPage({super.key, required this.auth, required this.firestore});

  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _index = 0;
  late final PlantaoRepository _repository = PlantaoRepository(
    firestore: widget.firestore,
    auth: widget.auth,
  );
  late final EmployeeRepository _employeeRepository = EmployeeRepository(
    firestore: widget.firestore,
    auth: widget.auth,
  );
  List<Plantao> _records = [];
  List<Employee> _employees = [];
  UserProfile? _profile;
  bool _profileLoading = true;
  String? _profileError;
  bool _employeesLoading = true;
  String? _employeeLoadError;
  bool _isWifi = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _connectivity = Connectivity().onConnectivityChanged.listen(
      (results) => _updateConnectivity(results),
    );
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
    try {
      final records = await _repository.load(
        isRh: profile.isRh,
        employeeId: profile.employeeId,
      );
      if (mounted) setState(() => _records = records);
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
      final employees = await _employeeRepository.load(
        employeeId: profile.isRh ? null : profile.employeeId,
      );
      if (!mounted) return;
      setState(() {
        _employees = employees;
        _employeesLoading = false;
        _employeeLoadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _employeesLoading = false;
        _employeeLoadError = 'Não foi possível carregar a equipe: $error';
      });
    }
  }

  Future<void> _updateConnectivity(List<ConnectivityResult> results) async {
    final wifi = results.contains(ConnectivityResult.wifi);
    setState(() => _isWifi = wifi);
    final firestore = widget.firestore;
    if (firestore == null) return;
    if (wifi) {
      await firestore.enableNetwork();
    } else {
      await firestore.disableNetwork();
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
    if (!profile.isRh && record.employeeId != profile.employeeId) {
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
  }

  Future<void> _delete(Plantao record) async {
    if (!(_profile?.isRh ?? false)) {
      throw StateError('Somente o RH pode arquivar plantões.');
    }
    await _repository.archive(record.id);
    setState(() {
      _records.removeWhere((item) => item.id == record.id);
    });
  }

  double get _weeklyHours {
    final now = DateTime.now();
    final start = now.subtract(Duration(days: now.weekday - 1));
    final day = DateTime(start.year, start.month, start.day);
    return _records
        .where(
          (item) => item.date.isAfter(day.subtract(const Duration(seconds: 1))),
        )
        .fold(0.0, (total, item) => total + item.effectiveHours);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      SummaryPage(
        records: _records,
        weeklyHours: _weeklyHours,
        isWifi: _isWifi,
        onNewPlantao: () => setState(() => _index = 1),
        onOpenMonth: () => setState(() => _index = 2),
        onOpenReport: () => setState(() => _index = 3),
      ),
      AddPlantaoPage(
        employees: _employees,
        employeesLoading: _employeesLoading,
        employeeLoadError: _employeeLoadError,
        onSave: _save,
      ),
      MonthlyPage(
        records: _records,
        employees: _employees,
        isRh: _profile?.isRh ?? false,
        onDelete: _delete,
      ),
      ReportPage(records: _records, employees: _employees),
      EmployeeManagementPage(
        firestore: widget.firestore,
        auth: widget.auth,
        onEmployeesChanged: (employees) {
          setState(() {
            _employees = employees;
            _employeeLoadError = null;
          });
        },
      ),
      if (widget.firestore != null && widget.auth != null)
        ProfileAccessPage(
          repository: UserProfileRepository(widget.firestore!),
          employees: _employees,
          currentUid: widget.auth?.currentUser?.uid,
        )
      else
        const SizedBox.shrink(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _index == 5
              ? 'ACESSOS'
              : _index == 4
              ? 'EQUIPE'
              : _index == 0
              ? 'PLANTÃO LEGAL'
              : _index == 1
              ? 'NOVO PLANTÃO'
              : _index == 2
              ? 'CALENDÁRIO'
              : _index == 3
              ? 'RELATÓRIO'
              : 'PLANTÃO LEGAL',
        ),
        actions: [
          if (_index == 4 || _index == 5)
            IconButton(
              tooltip: 'Voltar ao resumo',
              onPressed: () => setState(() => _index = 0),
              icon: const Icon(Icons.arrow_back),
            )
          else if (_profile?.isRh ?? false)
            IconButton(
              tooltip: 'Equipe',
              onPressed: () => setState(() => _index = 4),
              icon: const Icon(Icons.groups_outlined),
            ),
          if (_index == 4 && widget.firestore != null && widget.auth != null)
            IconButton(
              tooltip: 'Gerenciar acessos',
              onPressed: () => setState(() => _index = 5),
              icon: const Icon(Icons.manage_accounts_outlined),
            ),
          IconButton(
            tooltip: 'Sair',
            onPressed: () async {
              await widget.auth?.signOut();
              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      LoginPage(auth: widget.auth, firestore: widget.firestore),
                ),
                (_) => false,
              );
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: _profileLoading
            ? const Center(child: CircularProgressIndicator())
            : _profileError != null
            ? _ProfileStatusPage(
                title: 'Não foi possível abrir sua conta',
                message: _profileError!,
              )
            : !(_profile?.isReady ?? false)
            ? _ProfileStatusPage(
                title: _profile?.status == 'disabled'
                    ? 'Acesso desativado'
                    : 'Aguardando liberação do RH',
                message: _profile?.status == 'disabled'
                    ? 'Entre em contato com o administrador do hospital.'
                    : 'Sua conta foi criada como Pessoal. O RH precisa ativar seu acesso e vinculá-lo ao seu cadastro de funcionário.',
              )
            : pages[_index],
      ),
      bottomNavigationBar: (_profile?.isReady ?? false) && _index < 4
          ? NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (value) => setState(() => _index = value),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  label: 'Resumo',
                ),
                NavigationDestination(
                  icon: Icon(Icons.access_time),
                  label: 'Plantão',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  label: 'Mensal',
                ),
                NavigationDestination(
                  icon: Icon(Icons.file_upload_outlined),
                  label: 'Exportar',
                ),
              ],
            )
          : null,
    );
  }
}

class _ProfileStatusPage extends StatelessWidget {
  const _ProfileStatusPage({required this.title, required this.message});

  final String title;
  final String message;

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
          ],
        ),
      ),
    ),
  );
}

class SummaryPage extends StatelessWidget {
  const SummaryPage({
    super.key,
    required this.records,
    required this.weeklyHours,
    required this.isWifi,
    required this.onNewPlantao,
    required this.onOpenMonth,
    required this.onOpenReport,
  });
  final List<Plantao> records;
  final double weeklyHours;
  final bool isWifi;
  final VoidCallback onNewPlantao;
  final VoidCallback onOpenMonth;
  final VoidCallback onOpenReport;

  @override
  Widget build(BuildContext context) {
    const percent = 100;
    final monthlyWorked = records
        .where(
          (item) =>
              item.date.year == DateTime.now().year &&
              item.date.month == DateTime.now().month,
        )
        .fold(0.0, (total, item) => total + item.effectiveHours);
    final now = DateTime.now();
    final weekStart = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - 1),
    );
    final weekRecords =
        records.where((item) => !item.date.isBefore(weekStart)).toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              DateFormat('EEE dd MMM', 'pt_BR').format(now).toUpperCase(),

              style: const TextStyle(
                color: _mutedColor,
                fontSize: 10,
                letterSpacing: 1.2,
              ),
            ),
            Row(
              children: [
                Icon(
                  isWifi ? Icons.wifi : Icons.cloud_off_outlined,
                  size: 13,
                  color: isWifi ? _greenColor : _mutedColor,
                ),
                const SizedBox(width: 5),
                Text(
                  isWifi ? 'SINCRONIZADO' : 'OFFLINE',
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
        const SizedBox(height: 10),
        _card(
          child: Row(
            children: [
              Expanded(
                child: _metric('${weeklyHours.toStringAsFixed(0)}h', 'SEMANA'),
              ),
              _divider(),
              Expanded(
                child: _metric('${monthlyWorked.toStringAsFixed(0)}h', 'MÊS'),
              ),
              _divider(),
              Expanded(child: _metric('${weekRecords.length}', 'PLANTÕES')),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _card(
          title: 'BATERIA DA PRIORIDADE',
          child: Row(
            children: [
              Container(
                width: 52,
                height: 96,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  border: Border.all(color: _panelBorderColor, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: percent / 100,
                          widthFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: _greenColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: Text(
                          '$percent%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${weeklyHours.toStringAsFixed(0)}h',
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'HORAS REGISTRADAS NA SEMANA',
                      style: TextStyle(
                        color: _mutedColor,
                        fontSize: 9,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: percent / 100,
                        minHeight: 5,
                        backgroundColor: _panelBorderColor,
                        color: _greenColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'CÁLCULO DE PRIORIDADE PENDENTE',
                      style: TextStyle(
                        color: _mutedColor,
                        fontSize: 9,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _sectionLabel('PLANTÕES DESTA SEMANA'),
        const SizedBox(height: 8),
        if (weekRecords.isEmpty)
          _card(
            child: const Text(
              'Nenhum plantão registrado nesta semana.',
              style: TextStyle(color: _mutedColor, fontSize: 11),
            ),
          ),
        ...weekRecords
            .take(3)
            .map(
              (record) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _card(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  DateFormat(
                                    'EEE dd MMM',
                                    'pt_BR',
                                  ).format(record.date).toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  record.activity.toUpperCase(),
                                  style: const TextStyle(
                                    color: _mutedColor,
                                    fontSize: 8,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${DateFormat('HH:mm').format(record.start)} → ${DateFormat('HH:mm').format(record.end)}',
                              style: const TextStyle(
                                color: _mutedColor,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${record.effectiveHours.toStringAsFixed(1)}h',
                        style: const TextStyle(
                          color: _orangeColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: onNewPlantao,
          icon: const Icon(Icons.add, size: 17),
          label: const Text('NOVO PLANTÃO'),
          style: FilledButton.styleFrom(
            backgroundColor: _blueColor,
            foregroundColor: _backgroundColor,
            minimumSize: const Size.fromHeight(42),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onOpenMonth,
                child: const Text('VER MÊS'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: onOpenReport,
                child: const Text('RELATÓRIO PDF'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _metric(String value, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      Text(
        label,
        style: const TextStyle(
          fontSize: 8,
          color: _mutedColor,
          letterSpacing: 0.8,
        ),
      ),
    ],
  );

  Widget _divider() =>
      Container(width: 1, height: 32, color: _panelBorderColor);

  Widget _sectionLabel(String text) => Text(
    text,
    style: const TextStyle(
      color: _mutedColor,
      fontSize: 9,
      letterSpacing: 1.3,
      fontWeight: FontWeight.w700,
    ),
  );

  Widget _card({
    String? title,
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(11),
      border: Border.all(color: _panelBorderColor),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(
            title,
            style: const TextStyle(
              fontSize: 9,
              letterSpacing: 1.1,
              color: _mutedColor,
            ),
          ),
          const SizedBox(height: 10),
        ],
        child,
      ],
    ),
  );
}

class AddPlantaoPage extends StatefulWidget {
  const AddPlantaoPage({
    super.key,
    required this.onSave,
    this.employees = const [],
    this.employeesLoading = false,
    this.employeeLoadError,
  });

  final Future<void> Function(Plantao) onSave;
  final List<Employee> employees;
  final bool employeesLoading;
  final String? employeeLoadError;

  @override
  State<AddPlantaoPage> createState() => _AddPlantaoPageState();
}

class _AddPlantaoPageState extends State<AddPlantaoPage> {
  DateTime _date = DateTime.now();
  TimeOfDay _start = const TimeOfDay(hour: 12, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 18, minute: 0);
  TimeOfDay? _intervalStart;
  TimeOfDay? _intervalEnd;
  String? _employeeId;
  bool _noInterval = false;
  String _activity = 'Médico';
  static const _activities = [
    'Médico',
    'Enfermeiro',
    'Técnico',
    'Segurança',
    'Motorista',
    'Bombeiro',
  ];
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final employee in widget.employees) {
      if (employee.active) {
        _employeeId = employee.id;
        _activity = employee.role;
        break;
      }
    }
  }

  Employee? get _selectedEmployee {
    for (final employee in widget.employees) {
      if (employee.id == _employeeId && employee.active) return employee;
    }
    return null;
  }

  DateTime get _shiftStart =>
      DateTime(_date.year, _date.month, _date.day, _start.hour, _start.minute);

  DateTime get _shiftEnd {
    var end = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _end.hour,
      _end.minute,
    );
    if (!end.isAfter(_shiftStart)) end = end.add(const Duration(days: 1));
    return end;
  }

  DateTime _dateTimeFor(TimeOfDay time, {DateTime? after}) {
    var value = DateTime(
      _date.year,
      _date.month,
      _date.day,
      time.hour,
      time.minute,
    );
    if (after != null) {
      if (!value.isAfter(after)) value = value.add(const Duration(days: 1));
    } else if (value.isBefore(_shiftStart)) {
      value = value.add(const Duration(days: 1));
    }
    return value;
  }

  Duration get _grossDuration => _shiftEnd.difference(_shiftStart);

  Duration get _intervalDuration {
    if (_intervalStart == null || _intervalEnd == null) return Duration.zero;
    final start = _dateTimeFor(_intervalStart!);
    final end = _dateTimeFor(_intervalEnd!, after: start);
    return end.difference(start);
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
      for (final employee in widget.employees) {
        if (employee.active) {
          _employeeId = employee.id;
          _activity = employee.role;
          _intervalStart = null;
          _intervalEnd = null;
          _noInterval = false;
          return;
        }
      }
      _employeeId = null;
      _activity = 'Médico';
    }
  }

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
    final value = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
    );
    if (value != null) setState(() => isStart ? _start = value : _end = value);
  }

  Future<void> _pickIntervalStart() async {
    final defaultStart = _shiftStart.add(const Duration(hours: 4));
    final value = await showTimePicker(
      context: context,
      initialTime: _intervalStart ?? TimeOfDay.fromDateTime(defaultStart),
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
    final value = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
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
        _error = 'Selecione um funcionário ativo para registrar o plantão.';
        _saving = false;
      });
      return;
    }
    if (_start.hour == _end.hour && _start.minute == _end.minute) {
      setState(() {
        _error = 'Início e término não podem ser iguais.';
        _saving = false;
      });
      return;
    }
    if (_date.isAfter(DateTime.now())) {
      setState(() {
        _error = 'Não é possível cadastrar uma data futura.';
        _saving = false;
      });
      return;
    }
    if (_grossDuration.inMinutes > 24 * 60) {
      setState(() {
        _error = 'A jornada não pode ultrapassar 24 horas.';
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
    DateTime? intervalStart;
    DateTime? intervalEnd;
    if (_intervalStart != null && _intervalEnd != null) {
      intervalStart = _dateTimeFor(_intervalStart!);
      intervalEnd = _dateTimeFor(_intervalEnd!, after: intervalStart);
      if (intervalStart.isBefore(_shiftStart) ||
          intervalEnd.isAfter(_shiftEnd)) {
        setState(() {
          _error = 'O intervalo deve acontecer dentro do horário do plantão.';
          _saving = false;
        });
        return;
      }
    }
    final record = Plantao(
      id: '${employee.id}-${DateTime.now().microsecondsSinceEpoch}',
      date: _date,
      start: _shiftStart,
      end: _shiftEnd,
      regularHours: employee.jornada.dailyHours,
      activity: _activity,
      employeeId: employee.id,
      employeeName: employee.name,
      intervalStart: intervalStart,
      intervalEnd: intervalEnd,
    );
    try {
      await widget.onSave(record);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Não foi possível salvar o plantão: $error';
        _saving = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Plantão salvo')));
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
          );
    final activeEmployees = widget.employees
        .where((employee) => employee.active)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      children: [
        _box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.access_time, color: _orangeColor, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    '${effectiveHours.toStringAsFixed(1)}H',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              const Text(
                'HORAS EFETIVAS',
                style: TextStyle(
                  color: _mutedColor,
                  fontSize: 9,
                  letterSpacing: 1.4,
                ),
              ),
              if (nightHours != null) ...[
                const SizedBox(height: 5),
                Text(
                  'Noturnas: ${(nightHours.clock.inMinutes / 60).toStringAsFixed(1)}h relógio • '
                  '${(nightHours.reduced.inMinutes / 60).toStringAsFixed(1)}h reduzidas',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _mutedColor, fontSize: 9),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        _box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _eyebrow('DADOS DO PLANTÃO'),
              const SizedBox(height: 10),
              if (widget.employeesLoading)
                const LinearProgressIndicator()
              else if (widget.employeeLoadError != null)
                Text(
                  widget.employeeLoadError!,
                  style: const TextStyle(
                    color: Color(0xFFFF737D),
                    fontSize: 11,
                  ),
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
                      for (final employee in activeEmployees) {
                        if (employee.id == value) {
                          _activity = employee.role;
                          break;
                        }
                      }
                    }
                    _employeeId = value;
                  }),
                ),
              const SizedBox(height: 10),
              _choice(
                'DATA DO PLANTÃO',
                DateFormat('dd/MM/yyyy').format(_date),
                Icons.calendar_today,
                _pickDate,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _choice(
                      'INÍCIO DO PLANTÃO',
                      _start.format(context),
                      Icons.schedule,
                      () => _pickTime(true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _choice(
                      'FIM DO PLANTÃO',
                      _end.format(context),
                      Icons.schedule,
                      () => _pickTime(false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _eyebrow('INTERVALO EFETIVAMENTE REALIZADO'),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: _choice(
                      'INÍCIO DO INTERVALO',
                      _intervalStart?.format(context) ?? 'Não informado',
                      Icons.free_breakfast_outlined,
                      _pickIntervalStart,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _choice(
                      'FIM DO INTERVALO',
                      _intervalEnd?.format(context) ?? 'Não informado',
                      Icons.free_breakfast_outlined,
                      _pickIntervalEnd,
                    ),
                  ),
                ],
              ),
              if (_selectedEmployee != null) ...[
                const SizedBox(height: 5),
                Text(
                  'Padrão cadastrado: ${_selectedEmployee!.jornada.defaultBreakMinutes} min; ajuste os horários ao intervalo real.',
                  style: const TextStyle(color: _mutedColor, fontSize: 10),
                ),
              ],
              if ((_selectedEmployee?.jornada.defaultBreakMinutes ?? 0) > 0)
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
              const SizedBox(height: 12),
              _eyebrow('TIPO DE ATIVIDADE'),
              const SizedBox(height: 7),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _activities
                    .map(
                      (activity) => ChoiceChip(
                        label: Text(activity),
                        selected: _activity == activity,
                        selectedColor: const Color(0xFF1D2D40),
                        side: BorderSide(
                          color: _activity == activity
                              ? _blueColor
                              : _panelBorderColor,
                        ),
                        labelStyle: TextStyle(
                          color: _activity == activity
                              ? _blueColor
                              : _mutedColor,
                          fontSize: 10,
                        ),
                        onSelected: (_) => setState(() => _activity = activity),
                      ),
                    )
                    .toList(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFF737D),
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            Expanded(
              child: _summaryValue(
                'DURAÇÃO BRUTA',
                '${grossHours.toStringAsFixed(1)}h',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _summaryValue(
                'INTERVALO',
                '${intervalHours.toStringAsFixed(1)}h',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _summaryValue(
                'TRABALHADAS',
                '${effectiveHours.toStringAsFixed(1)}h',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed:
              _saving ||
                  widget.employeesLoading ||
                  activeEmployees.isEmpty ||
                  widget.employeeLoadError != null
              ? null
              : _save,
          style: FilledButton.styleFrom(
            backgroundColor: _blueColor,
            foregroundColor: _backgroundColor,
            minimumSize: const Size.fromHeight(44),
            textStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('SALVAR PLANTÃO'),
        ),
      ],
    );
  }

  Widget _choice(
    String label,
    String value,
    IconData icon,
    VoidCallback action,
  ) => InkWell(
    onTap: action,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: _backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _panelBorderColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 15, color: _blueColor),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 8,
                    color: _mutedColor,
                    letterSpacing: 0.8,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _summaryValue(String label, String value) => _box(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _eyebrow(label),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  Widget _eyebrow(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 9,
      color: _mutedColor,
      letterSpacing: 1.1,
      fontWeight: FontWeight.w600,
    ),
  );

  Widget _box({required Widget child}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(10),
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
  });

  final List<Plantao> records;
  final List<Employee> employees;
  final bool isRh;
  final Future<void> Function(Plantao) onDelete;

  @override
  State<MonthlyPage> createState() => _MonthlyPageState();
}

class _MonthlyPageState extends State<MonthlyPage> {
  DateTime _month = DateTime.now();
  DateTime? _selectedDay;
  String _selectedEmployeeId = '';

  @override
  Widget build(BuildContext context) {
    Employee? selectedEmployee;
    for (final employee in widget.employees) {
      if (employee.id == _selectedEmployeeId) {
        selectedEmployee = employee;
        break;
      }
    }
    final monthRecords = widget.records
        .where(
          (item) =>
              item.date.year == _month.year && item.date.month == _month.month,
        )
        .toList();
    final selectedEmployeeId = selectedEmployee?.id;
    final items = selectedEmployeeId == null
        ? monthRecords
        : monthRecords
              .where((item) => item.employeeId == selectedEmployeeId)
              .toList();
    final total = items.fold(0.0, (hours, item) => hours + item.effectiveHours);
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
        : '${workload.balanceHours >= 0 ? '+' : ''}${workload.balanceHours.toStringAsFixed(1)}h';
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      children: [
        _box(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Mês anterior',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _month = DateTime(_month.year, _month.month - 1);
                      _selectedDay = null;
                    }),
                    icon: const Icon(Icons.chevron_left, size: 20),
                  ),
                  Text(
                    DateFormat(
                      'MMMM yyyy',
                      'pt_BR',
                    ).format(_month).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Próximo mês',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _month = DateTime(_month.year, _month.month + 1);
                      _selectedDay = null;
                    }),
                    icon: const Icon(Icons.chevron_right, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: const ['S', 'T', 'Q', 'Q', 'S', 'S', 'D']
                    .map(
                      (day) => Expanded(
                        child: Center(
                          child: Text(
                            day,
                            style: const TextStyle(
                              color: _mutedColor,
                              fontSize: 9,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 4),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 42,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisExtent: 34,
                ),
                itemBuilder: (context, index) {
                  final dayNumber = index - leadingDays + 1;
                  final daysInMonth = DateUtils.getDaysInMonth(
                    _month.year,
                    _month.month,
                  );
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
                            ? const Color(0xFF1D2D40)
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
                              fontSize: 10,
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
              const Divider(height: 16, color: _panelBorderColor),
              Row(
                children: [
                  _legendDot(_blueColor),
                  const SizedBox(width: 5),
                  const Text(
                    'PLANTÃO',
                    style: TextStyle(color: _mutedColor, fontSize: 8),
                  ),
                  const SizedBox(width: 14),
                  _legendDot(_orangeColor),
                  const SizedBox(width: 5),
                  const Text(
                    '12H OU MAIS',
                    style: TextStyle(color: _mutedColor, fontSize: 8),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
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
        const SizedBox(height: 9),
        Row(
          children: [
            Expanded(
              child: _metric('${total.toStringAsFixed(0)}h', 'HORAS NO MÊS'),
            ),
            const SizedBox(width: 8),
            Expanded(child: _metric('${items.length}', 'PLANTÕES')),
            const SizedBox(width: 8),
            Expanded(
              child: _metric(
                thirdMetric,
                workload == null ? 'FUNCIONÁRIOS' : 'SALDO REF.',
              ),
            ),
          ],
        ),
        if (workload != null) ...[
          const SizedBox(height: 8),
          _box(
            child: Text(
              'Previsto proporcional: ${workload.expectedHours.toStringAsFixed(1)}h • '
              'Trabalhado: ${workload.workedHours.toStringAsFixed(1)}h\n'
              'Saldo comparativo, sem classificação automática de horas extras. '
              'A previsão é uma referência proporcional à carga semanal.',
              style: const TextStyle(color: _mutedColor, fontSize: 10),
            ),
          ),
        ],
        if (selectedEmployee == null && unlinkedHours > 0) ...[
          const SizedBox(height: 8),
          _box(
            child: Text(
              '${unlinkedHours.toStringAsFixed(1)}h de registros antigos sem funcionário vinculado aparecem apenas no total geral.',
              style: const TextStyle(color: _mutedColor, fontSize: 10),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          _selectedDay == null
              ? 'REGISTROS DO MÊS'
              : 'REGISTROS • ${DateFormat('dd/MM').format(_selectedDay!)}',
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 9,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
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
        ...visibleItems.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: _box(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              DateFormat(
                                'EEE dd MMM',
                                'pt_BR',
                              ).format(item.date).toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              item.activity.toUpperCase(),
                              style: const TextStyle(
                                color: _mutedColor,
                                fontSize: 8,
                              ),
                            ),
                          ],
                        ),
                        if (selectedEmployee == null &&
                            item.employeeName != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            item.employeeName!,
                            style: const TextStyle(
                              color: _mutedColor,
                              fontSize: 9,
                            ),
                          ),
                        ],
                        const SizedBox(height: 3),
                        Text(
                          '${DateFormat('HH:mm').format(item.start)} → ${DateFormat('HH:mm').format(item.end)}',
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 9,
                          ),
                        ),
                        if (item.intervalStart != null &&
                            item.intervalEnd != null)
                          Text(
                            'Intervalo ${DateFormat('HH:mm').format(item.intervalStart!)}–${DateFormat('HH:mm').format(item.intervalEnd!)}',
                            style: const TextStyle(
                              color: _mutedColor,
                              fontSize: 9,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    '${item.effectiveHours.toStringAsFixed(1)}h',
                    style: const TextStyle(
                      color: _orangeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.isRh)
                    IconButton(
                      tooltip: 'Arquivar plantão',
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        await widget.onDelete(item);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Plantão arquivado')),
                        );
                      },
                      icon: const Icon(
                        Icons.archive_outlined,
                        size: 16,
                        color: _mutedColor,
                      ),
                    ),
                ],
              ),
            ),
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

  Widget _metric(String value, String label) => Column(
    children: [
      _box(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: _mutedColor,
                fontSize: 7,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _box({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(12),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _panelBorderColor),
    ),
    child: child,
  );
}

class ReportPage extends StatelessWidget {
  const ReportPage({super.key, required this.records, required this.employees});

  final List<Plantao> records;
  final List<Employee> employees;

  Future<void> _generate(BuildContext context) async {
    final pdf = pw.Document();
    final now = DateTime.now();
    final items = records
        .where(
          (item) => item.date.year == now.year && item.date.month == now.month,
        )
        .toList();
    final workloads = employees
        .map(
          (employee) => (
            employee: employee,
            workload: calculateEmployeeMonthlyWorkload(
              employee: employee,
              records: records,
              month: now,
            ),
          ),
        )
        .toList();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text('Plantão Legal - Relatório Mensal'),
          ),
          pw.Text(DateFormat('MMMM yyyy', 'pt_BR').format(now)),
          pw.SizedBox(height: 16),
          pw.Text(
            'Apuração de horas efetivas e comparação proporcional com a jornada semanal contratada.',
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: const [
              'Funcionário',
              'Previsto (h)',
              'Trabalhado (h)',
              'Saldo (h)',
              'Plantões',
            ],
            data: workloads
                .map(
                  (entry) => [
                    entry.employee.name,
                    entry.workload.expectedHours.toStringAsFixed(1),
                    entry.workload.workedHours.toStringAsFixed(1),
                    '${entry.workload.balanceHours >= 0 ? '+' : ''}${entry.workload.balanceHours.toStringAsFixed(1)}',
                    '${entry.workload.shiftCount}',
                  ],
                )
                .toList(),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'O saldo é comparativo e não classifica horas extras nem define remuneração.',
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const [
              'Data',
              'Funcionário',
              'Atividade',
              'Início',
              'Fim',
              'Intervalo',
              'Efetivas',
            ],
            data: items
                .map(
                  (item) => [
                    DateFormat('dd/MM/yyyy').format(item.date),
                    item.employeeName ?? 'Sem vínculo',
                    item.activity,
                    DateFormat('HH:mm').format(item.start),
                    DateFormat('HH:mm').format(item.end),
                    item.intervalStart == null || item.intervalEnd == null
                        ? '—'
                        : '${DateFormat('HH:mm').format(item.intervalStart!)}–${DateFormat('HH:mm').format(item.intervalEnd!)}',
                    '${item.effectiveHours.toStringAsFixed(1)}h',
                  ],
                )
                .toList(),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(
      onLayout: (_) => pdf.save(),
      name: 'plantao-legal-${DateFormat('yyyy-MM').format(now)}.pdf',
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final items = records
        .where(
          (item) => item.date.year == now.year && item.date.month == now.month,
        )
        .toList();
    final total = items.fold(0.0, (hours, item) => hours + item.effectiveHours);
    final averageShift = items.isEmpty ? 0.0 : total / items.length;
    final unlinkedHours = items
        .where((item) => item.employeeId == null)
        .fold(0.0, (hours, item) => hours + item.effectiveHours);
    final workloads = employees
        .map(
          (employee) => (
            employee: employee,
            workload: calculateEmployeeMonthlyWorkload(
              employee: employee,
              records: records,
              month: now,
            ),
          ),
        )
        .toList();
    final expectedTotal = workloads.fold(
      0.0,
      (hours, entry) => hours + entry.workload.expectedHours,
    );
    final balance = workloads.fold(
      0.0,
      (hours, entry) => hours + entry.workload.balanceHours,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      children: [
        Text(
          DateFormat('MMMM yyyy', 'pt_BR').format(now).toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                '${total.toStringAsFixed(0)}h',
                'HORAS NO MÊS',
              ),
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
                '${balance >= 0 ? '+' : ''}${balance.toStringAsFixed(1)}h',
                'SALDO DE REFERÊNCIA',
                valueColor: _blueColor,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _metricCard(
                '${averageShift.toStringAsFixed(1)}h',
                'MÉDIA/PLANTÃO',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _statusCard(
          icon: Icons.assessment_outlined,
          color: _blueColor,
          title: 'RESUMO DO PERÍODO',
          description:
              'Horas efetivamente trabalhadas; previsão proporcional da equipe: ${expectedTotal.toStringAsFixed(1)}h.',
        ),
        const SizedBox(height: 8),
        _statusCard(
          icon: Icons.info_outline,
          color: _blueColor,
          title: 'APURAÇÃO INFORMATIVA',
          description: unlinkedHours > 0
              ? 'O saldo não classifica horas extras nem aplica adicionais. '
                    '${unlinkedHours.toStringAsFixed(1)}h de registros antigos sem funcionário não entram no saldo individual.'
              : 'O saldo não classifica horas extras nem aplica adicionais. A previsão mensal é proporcional à jornada semanal.',
        ),
        const SizedBox(height: 14),
        const Text(
          'FECHAMENTO POR FUNCIONÁRIO',
          style: TextStyle(
            color: _mutedColor,
            fontSize: 9,
            letterSpacing: 1.1,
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
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${workload.workedHours.toStringAsFixed(1)}h trabalhadas • '
                    '${workload.expectedHours.toStringAsFixed(1)}h previstas • '
                    '${workload.shiftCount} plantões',
                    style: const TextStyle(color: _mutedColor, fontSize: 10),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Saldo comparativo: ${entryBalance >= 0 ? '+' : ''}${entryBalance.toStringAsFixed(1)}h',
                    style: const TextStyle(color: _blueColor, fontSize: 10),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 14),
        const Text(
          'REGISTROS DO MÊS',
          style: TextStyle(
            color: _mutedColor,
            fontSize: 9,
            letterSpacing: 1.1,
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
            padding: const EdgeInsets.only(bottom: 7),
            child: _reportCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${DateFormat('EEE dd MMM', 'pt_BR').format(item.date).toUpperCase()}  ${item.activity.toUpperCase()}',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          item.employeeName ?? 'Sem vínculo com funcionário',
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 9,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${DateFormat('HH:mm').format(item.start)} → ${DateFormat('HH:mm').format(item.end)}',
                          style: const TextStyle(
                            color: _mutedColor,
                            fontSize: 9,
                          ),
                        ),
                        if (item.intervalStart != null &&
                            item.intervalEnd != null)
                          Text(
                            'Intervalo ${DateFormat('HH:mm').format(item.intervalStart!)}–${DateFormat('HH:mm').format(item.intervalEnd!)}',
                            style: const TextStyle(
                              color: _mutedColor,
                              fontSize: 9,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    '${item.effectiveHours.toStringAsFixed(1)}h',
                    style: const TextStyle(
                      color: _orangeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        FilledButton.icon(
          onPressed: () => _generate(context),
          icon: const Icon(Icons.file_download_outlined, size: 17),
          label: const Text('GERAR RELATÓRIO PDF'),
          style: FilledButton.styleFrom(
            backgroundColor: _blueColor,
            foregroundColor: _backgroundColor,
            minimumSize: const Size.fromHeight(42),
            textStyle: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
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
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _mutedColor,
            fontSize: 8,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );

  Widget _statusCard({
    required IconData icon,
    required Color color,
    required String title,
    required String description,
  }) => _reportCard(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 8,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: const TextStyle(color: _mutedColor, fontSize: 9),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _reportCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(10),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: _panelColor,
      borderRadius: BorderRadius.circular(10),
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

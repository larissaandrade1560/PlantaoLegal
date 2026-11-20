import 'dart:async';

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

import 'models/plantao.dart';
import 'services/plantao_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  FirebaseAuth? auth;
  FirebaseFirestore? firestore;
  try {
    await Firebase.initializeApp();
    auth = FirebaseAuth.instance;
    firestore = FirebaseFirestore.instance;
  } catch (_) {
    debugPrint('Firebase não configurado. Usando modo local demonstrativo.');
  }
  runApp(PlantaoLegalApp(auth: auth, firestore: firestore));
}

class PlantaoLegalApp extends StatelessWidget {
  const PlantaoLegalApp({super.key, required this.auth, required this.firestore});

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
        scaffoldBackgroundColor: const Color(0xFF111A2E),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF74A8F7),
          secondary: Color(0xFF5ED0A6),
          surface: Color(0xFF18243A),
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
        if (!mounted) return;
        _openMainPage();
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
                  const Icon(Icons.local_hospital_rounded,
                      size: 58, color: Color(0xFF74A8F7)),
                  const SizedBox(height: 12),
                  const Text('Plantão Legal',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                  const SizedBox(height: 8),
                  const Text('Controle sua jornada com segurança',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF9FB0CC))),
                  if (widget.auth == null) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Modo demonstrativo: informe e-mail e senha para continuar. O Firebase ainda não está configurado.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF9FB0CC), fontSize: 12),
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
                          Text(_error!,
                              style: const TextStyle(color: Color(0xFFFF8A91))),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _loading ? null : _login,
                          child: _loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2))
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
        fillColor: const Color(0xFF18243A),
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
        _error =
            'Cadastro indisponível no modo demonstrativo. Configure o Firebase para criar uma conta.';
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
      await credential.user?.updateDisplayName(_name.text.trim());
      await widget.firestore
          ?.collection('usuarios')
          .doc(credential.user!.uid)
          .set({
        'nome': _name.text.trim(),
        'email': credential.user!.email,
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
      setState(() => _error =
          'A conta foi criada, mas o perfil não foi salvo: ${e.message ?? e.code}');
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
                    const Icon(Icons.person_add_alt_1,
                        size: 48, color: Color(0xFF74A8F7)),
                    const SizedBox(height: 12),
                    const Text(
                      'Crie sua conta',
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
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
                      validator: (value) =>
                          value != _password.text ? 'As senhas não conferem.' : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!,
                          style: const TextStyle(color: Color(0xFFFF8A91))),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _loading ? null : _createAccount,
                      child: _loading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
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
        fillColor: const Color(0xFF18243A),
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
  late final PlantaoRepository _repository =
      PlantaoRepository(firestore: widget.firestore, auth: widget.auth);
  List<Plantao> _records = [];
  bool _isWifi = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  @override
  void initState() {
    super.initState();
    _load();
    _connectivity = Connectivity()
        .onConnectivityChanged
        .listen((results) => _updateConnectivity(results));
  }

  Future<void> _load() async {
    final records = await _repository.load();
    if (mounted) setState(() => _records = records);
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
    await _repository.save(record);
    setState(() {
      _records.removeWhere((item) => item.id == record.id);
      _records.add(record);
      _records.sort((a, b) => b.date.compareTo(a.date));
    });
  }

  Future<void> _delete(Plantao record) async {
    await _repository.delete(record.id);
    setState(() {
      _records.removeWhere((item) => item.id == record.id);
    });
  }

  double get _weeklyHours {
    final now = DateTime.now();
    final start = now.subtract(Duration(days: now.weekday - 1));
    final day = DateTime(start.year, start.month, start.day);
    return _records
        .where((item) =>
            item.date.isAfter(day.subtract(const Duration(seconds: 1))))
        .fold(0.0, (total, item) => total + item.durationHours);
  }

  double get _monthlyExtra {
    final now = DateTime.now();
    return _records
        .where((item) => item.date.year == now.year && item.date.month == now.month)
        .fold(0.0, (total, item) => total + item.extraHours);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      SummaryPage(records: _records, weeklyHours: _weeklyHours, isWifi: _isWifi),
      AddPlantaoPage(onSave: _save),
      MonthlyPage(records: _records, onDelete: _delete),
      ReportPage(records: _records, extraHours: _monthlyExtra),
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF111A2E),
        title: Text(_index == 0
            ? 'Tela Resumo'
            : _index == 1
                ? 'Novo Plantão'
                : _index == 2
                    ? 'Tela Calendário'
                    : 'Tela Exportar'),
        actions: [
          IconButton(
            tooltip: 'Sair',
            onPressed: () async {
              await widget.auth?.signOut();
              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(
                  builder: (_) => LoginPage(
                    auth: widget.auth,
                    firestore: widget.firestore,
                  ),
                ),
                (_) => false,
              );
            },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(child: pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        backgroundColor: const Color(0xFF111A2E),
        indicatorColor: const Color(0xFF293C5D),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.grid_view_outlined), label: 'Resumo'),
          NavigationDestination(
              icon: Icon(Icons.access_time), label: 'Plantão'),
          NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined), label: 'Mensal'),
          NavigationDestination(
              icon: Icon(Icons.upload_outlined), label: 'Exportar'),
        ],
      ),
    );
  }
}

class SummaryPage extends StatelessWidget {
  const SummaryPage({
    super.key,
    required this.records,
    required this.weeklyHours,
    required this.isWifi,
  });
  final List<Plantao> records;
  final double weeklyHours;
  final bool isWifi;

  @override
  Widget build(BuildContext context) {
    final percent = (weeklyHours / 36 * 100).clamp(0, 100).toInt();
    final monthlyExtra = records
        .where((item) =>
            item.date.year == DateTime.now().year &&
            item.date.month == DateTime.now().month)
        .fold(0.0, (total, item) => total + item.extraHours);
    final now = DateFormat('MMMM yyyy', 'pt_BR').format(DateTime.now());

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _card(
          child: Column(
            children: [
              Text(DateFormat('dd/MM - HH:mm').format(DateTime.now()).toUpperCase(),
                  style: const TextStyle(fontSize: 10, letterSpacing: 1)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _metric('${records.length}', 'PLANTÕES'),
                  _metric('${weeklyHours.toStringAsFixed(0)}h', 'TOTAL DO MÊS'),
                  _metric('${monthlyExtra.toStringAsFixed(0)}h', 'H. EXTRAS'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          title: 'CARGA SEMANAL',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$percent%', style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: percent / 100,
                  minHeight: 12,
                  backgroundColor: const Color(0xFF263650),
                  color: percent > 85
                      ? const Color(0xFFFFA56B)
                      : const Color(0xFF74A8F7),
                ),
              ),
              const SizedBox(height: 8),
              Text(percent > 85 ? 'Atividade elevada' : 'CARGA REGULAR',
                  style: const TextStyle(color: Color(0xFF9FB0CC))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _card(
                title: 'ÚLTIMOS 30 DIAS',
                child: Text('${monthlyExtra.toStringAsFixed(0)}h',
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _card(
                title: 'SINCRONIZAÇÃO',
                child: Text(isWifi ? 'Wi-Fi ativo' : 'Offline',
                    style: TextStyle(
                        fontSize: 14,
                        color:
                            isWifi ? const Color(0xFF5ED0A6) : const Color(0xFFFFA56B))),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(now.toUpperCase(),
            style: const TextStyle(
                color: Color(0xFF9FB0CC),
                fontSize: 11,
                letterSpacing: 1)),
        const SizedBox(height: 8),
        ...records.take(5).map((record) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _card(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(DateFormat('EEE, dd/MM', 'pt_BR')
                        .format(record.date)
                        .toUpperCase()),
                    Text('${record.durationHours.toStringAsFixed(1)}h',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _metric(String value, String label) => Column(
        children: [
          Text(value,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label,
              style:
                  const TextStyle(fontSize: 9, color: Color(0xFF9FB0CC))),
        ],
      );

  Widget _card({String? title, required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF18243A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF263650)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Text(title,
                  style: const TextStyle(
                      fontSize: 10,
                      letterSpacing: 1,
                      color: Color(0xFF9FB0CC))),
              const SizedBox(height: 8),
            ],
            child,
          ],
        ),
      );
}

class AddPlantaoPage extends StatefulWidget {
  const AddPlantaoPage({super.key, required this.onSave});
  final Future<void> Function(Plantao) onSave;

  @override
  State<AddPlantaoPage> createState() => _AddPlantaoPageState();
}

class _AddPlantaoPageState extends State<AddPlantaoPage> {
  DateTime _date = DateTime.now();
  TimeOfDay _start = const TimeOfDay(hour: 12, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 18, minute: 0);
  double _regularHours = 12;
  String? _error;
  bool _saving = false;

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

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final start = DateTime(_date.year, _date.month, _date.day,
        _start.hour, _start.minute);
    final end = DateTime(
        _date.year, _date.month, _date.day, _end.hour, _end.minute);
    if (start == end) {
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
    var finish = end;
    if (!finish.isAfter(start)) finish = finish.add(const Duration(days: 1));
    final duration = finish.difference(start);
    if (duration.inMinutes > 24 * 60) {
      setState(() {
        _error = 'A jornada não pode ultrapassar 24 horas.';
        _saving = false;
      });
      return;
    }
    final record = Plantao(
      id: '${_date.microsecondsSinceEpoch}-${_start.hour}-${_start.minute}',
      date: _date,
      start: start,
      end: end,
      regularHours: _regularHours,
    );
    await widget.onSave(record);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Plantão salvo')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final start = DateTime(2026, 1, 1, _start.hour, _start.minute);
    final end = DateTime(2026, 1, 1, _end.hour, _end.minute);
    var finish = end;
    if (!finish.isAfter(start)) finish = finish.add(const Duration(days: 1));
    final duration = finish.difference(start).inMinutes / 60;
    final extras = (duration - _regularHours).clamp(0, 24).toDouble();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('DADOS DO PLANTÃO',
                  style: TextStyle(
                      color: Color(0xFF9FB0CC),
                      letterSpacing: 1,
                      fontSize: 11)),
              const SizedBox(height: 12),
              _choice('Data', DateFormat('dd/MM/yyyy').format(_date),
                  Icons.calendar_today, _pickDate),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _choice('Início', _start.format(context),
                        Icons.schedule, () => _pickTime(true)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _choice('Término', _end.format(context),
                        Icons.schedule, () => _pickTime(false)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<double>(
                initialValue: _regularHours,
                decoration: const InputDecoration(
                  labelText: 'Jornada regular',
                  filled: true,
                  fillColor: Color(0xFF111A2E),
                ),
                items: const [
                  DropdownMenuItem(value: 6, child: Text('6 horas')),
                  DropdownMenuItem(value: 12, child: Text('12 horas')),
                  DropdownMenuItem(value: 24, child: Text('24 horas')),
                ],
                onChanged: (value) =>
                    setState(() => _regularHours = value ?? 12),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!,
                    style: const TextStyle(color: Color(0xFFFF8A91))),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _summaryValue('DURAÇÃO', '${duration.toStringAsFixed(1)}h')),
            const SizedBox(width: 10),
            Expanded(child: _summaryValue('EXTRAS', '${extras.toStringAsFixed(1)}h')),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('SALVAR PLANTÃO'),
        ),
      ],
    );
  }

  Widget _choice(String label, String value, IconData icon, VoidCallback action) =>
      InkWell(
        onTap: action,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF111A2E),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: const Color(0xFF74A8F7)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            fontSize: 9, color: Color(0xFF9FB0CC))),
                    Text(value,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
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
            Text(label,
                style: const TextStyle(
                    fontSize: 9, color: Color(0xFF9FB0CC))),
            const SizedBox(height: 5),
            Text(value,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          ],
        ),
      );

  Widget _box({required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF18243A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF263650)),
        ),
        child: child,
      );
}

class MonthlyPage extends StatefulWidget {
  const MonthlyPage({super.key, required this.records, required this.onDelete});
  final List<Plantao> records;
  final Future<void> Function(Plantao) onDelete;

  @override
  State<MonthlyPage> createState() => _MonthlyPageState();
}

class _MonthlyPageState extends State<MonthlyPage> {
  DateTime _month = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final items = widget.records
        .where((item) =>
            item.date.year == _month.year && item.date.month == _month.month)
        .toList();
    final total =
        items.fold(0.0, (hours, item) => hours + item.durationHours);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: () => setState(() =>
                  _month = DateTime(_month.year, _month.month - 1)),
              icon: const Icon(Icons.chevron_left),
            ),
            Text(DateFormat('MMMM yyyy', 'pt_BR').format(_month).toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            IconButton(
              onPressed: () => setState(() =>
                  _month = DateTime(_month.year, _month.month + 1)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF18243A),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _metric('${items.length}', 'PLANTÕES'),
              _metric('${total.toStringAsFixed(0)}h', 'HORAS'),
              _metric(
                  '${items.fold(0.0, (hours, item) => hours + item.extraHours).toStringAsFixed(0)}h',
                  'EXTRAS'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text('Nenhum plantão neste mês',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF9FB0CC))),
          ),
        ...items.map((item) => Card(
              color: const Color(0xFF18243A),
              child: ListTile(
                title: Text(DateFormat('dd/MM/yyyy').format(item.date)),
                subtitle: Text(
                    '${DateFormat('HH:mm').format(item.start)} - ${DateFormat('HH:mm').format(item.end)}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${item.durationHours.toStringAsFixed(1)}h'),
                    IconButton(
                      tooltip: 'Excluir',
                      onPressed: () async {
                        await widget.onDelete(item);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Plantão excluído')));
                      },
                      icon: const Icon(Icons.delete_outline,
                          color: Color(0xFFFF8A91)),
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Widget _metric(String value, String label) => Column(
        children: [
          Text(value,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          Text(label,
              style:
                  const TextStyle(fontSize: 9, color: Color(0xFF9FB0CC))),
        ],
      );
}

class ReportPage extends StatelessWidget {
  const ReportPage({super.key, required this.records, required this.extraHours});
  final List<Plantao> records;
  final double extraHours;

  Future<void> _generate(BuildContext context) async {
    final pdf = pw.Document();
    final now = DateTime.now();
    final items = records
        .where((item) => item.date.year == now.year && item.date.month == now.month)
        .toList();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Header(
              level: 0,
              child: pw.Text('Plantão Legal - Relatório Mensal')),
          pw.Text(DateFormat('MMMM yyyy', 'pt_BR').format(now)),
          pw.SizedBox(height: 16),
          pw.Text('Horas extras: ${extraHours.toStringAsFixed(1)}h'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const ['Data', 'Início', 'Fim', 'Duração'],
            data: items
                .map((item) => [
                      DateFormat('dd/MM/yyyy').format(item.date),
                      DateFormat('HH:mm').format(item.start),
                      DateFormat('HH:mm').format(item.end),
                      '${item.durationHours.toStringAsFixed(1)}h',
                    ])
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
        .where((item) => item.date.year == now.year && item.date.month == now.month)
        .toList();
    final total =
        items.fold(0.0, (hours, item) => hours + item.durationHours);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF18243A),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF263650)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('RELATÓRIO DO MÊS',
                  style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1,
                      color: Color(0xFF9FB0CC))),
              const SizedBox(height: 16),
              Text(DateFormat('MMMM yyyy', 'pt_BR').format(now).toUpperCase(),
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('TOTAL DE HORAS\n${total.toStringAsFixed(0)}h'),
                  Text('HORAS EXTRAS\n${extraHours.toStringAsFixed(0)}h'),
                  Text('PLANTÕES\n${items.length}'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => _generate(context),
          icon: const Icon(Icons.picture_as_pdf),
          label: const Text('GERAR RELATÓRIO PDF'),
        ),
        const SizedBox(height: 8),
        if (items.isNotEmpty)
          const Text('Seu relatório está pronto para visualizar ou compartilhar.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9FB0CC))),
      ],
    );
  }
}

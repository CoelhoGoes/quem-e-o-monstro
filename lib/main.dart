import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'partida.dart';
import 'ranking.dart';

/// Id do jogador: login anônimo do Firebase, mantido entre reinícios do app.
late final String uid;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Erros não tratados do Flutter e do Dart viram crashes no Crashlytics.
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (e, s) {
    FirebaseCrashlytics.instance.recordError(e, s, fatal: true);
    return true;
  };
  final auth = FirebaseAuth.instance;
  uid = (auth.currentUser ?? (await auth.signInAnonymously()).user!).uid;
  FirebaseCrashlytics.instance.setUserIdentifier(uid);
  runApp(
    MaterialApp(
      title: 'Quem é o Monstro?',
      theme: ThemeData(colorSchemeSeed: Colors.deepPurple),
      home: const InicioPage(),
    ),
  );
}

const regras = '''Cada jogador recebe um monstro secreto sorteado entre os 24 do tabuleiro.

Na sua vez, escolha UMA ação:
• Perguntar: escolha uma pergunta de sim/não. O app responde com base no monstro do adversário e a vez passa.
• Chutar: escolha um monstro. Acertou, você vence; errou, você perde.

Toque nos monstros para abaixá-los e ir eliminando as opções.''';

class InicioPage extends StatefulWidget {
  const InicioPage({super.key});

  @override
  State<InicioPage> createState() => _InicioPageState();
}

class _InicioPageState extends State<InicioPage> {
  final codigo = TextEditingController();

  void _abrir(String c) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => PartidaPage.online(c, uid)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Quem é o Monstro?')),
    body: StreamBuilder(
      stream: jogadores.doc(uid).snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final perfil = snap.data!.data();
        return perfil?['nome'] == null ? _semPerfil() : _menu(perfil!);
      },
    ),
  );

  void _ir(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

  Widget _semPerfil() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Crie seu perfil para jogar e entrar no ranking.'),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => _ir(PerfilPage(uid, null)), child: const Text('Criar perfil')),
      ],
    ),
  );

  Widget _menu(Map<String, dynamic> perfil) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      ListTile(
        leading: CircleAvatar(backgroundImage: fotoDe(perfil)),
        title: Text('Olá, ${perfil['nome']}!'),
        subtitle: Text('${perfil['vitorias'] ?? 0} vitórias · ${perfil['derrotas'] ?? 0} derrotas'),
        trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () => _ir(PerfilPage(uid, perfil))),
      ),
      FilledButton.tonal(onPressed: () => _ir(RankingPage(uid)), child: const Text('Ranking')),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: () => comErro(context, () async => _abrir(await criarSala(uid))),
        child: const Text('Criar sala'),
      ),
      const SizedBox(height: 8),
      FilledButton.tonal(
        onPressed: () =>
            Navigator.push(context, MaterialPageRoute(builder: (_) => PartidaPage.cpu(PartidaCpu(uid), uid))),
        child: const Text('Jogar contra a CPU'),
      ),
      const SizedBox(height: 32),
      TextField(
        controller: codigo,
        textCapitalization: TextCapitalization.characters,
        maxLength: 4,
        decoration: const InputDecoration(labelText: 'Código da sala', border: OutlineInputBorder()),
      ),
      OutlinedButton(
        onPressed: () {
          final c = codigo.text.trim().toUpperCase();
          comErro(context, () async {
            await entrarSala(c, uid);
            _abrir(c);
          });
        },
        child: const Text('Entrar na sala'),
      ),
      const SizedBox(height: 32),
      TextButton(
        onPressed: () => showDialog(
          context: context,
          builder: (_) => const AlertDialog(title: Text('Como jogar'), content: Text(regras)),
        ),
        child: const Text('Como jogar'),
      ),
      // Demonstração do Crashlytics (seção 4 do trabalho). Use só em desenvolvimento.
      const Divider(height: 48),
      const Text('Testes do Crashlytics', textAlign: TextAlign.center),
      TextButton(
        onPressed: () {
          FirebaseCrashlytics.instance.recordError(
            Exception('Erro não fatal de teste'),
            StackTrace.current,
            reason: 'botão de teste',
          );
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Erro não fatal enviado')));
        },
        child: const Text('Registrar erro não fatal'),
      ),
      TextButton(onPressed: () => FirebaseCrashlytics.instance.crash(), child: const Text('Forçar crash')),
    ],
  );
}

import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';

import 'jogo.dart';
import 'monstro.dart';
import 'ranking.dart';

final salas = FirebaseFirestore.instance.collection('salas');
final _r = Random();

/// Lê a sala, aplica uma regra de jogo.dart e grava, tudo numa transação:
/// os dois aparelhos nunca sobrescrevem o estado um do outro.
Future<void> acao(String codigo, Regra regra) {
  FirebaseCrashlytics.instance.setCustomKey('sala', codigo);
  return FirebaseFirestore.instance.runTransaction((t) async {
    final ref = salas.doc(codigo);
    final snap = await t.get(ref);
    if (!snap.exists) throw StateError('Sala não encontrada');
    t.update(ref, regra(snap.data()!));
  });
}

Future<String> criarSala(String uid) async {
  const letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  // ponytail: colisão de código ignorada (331 mil combinações); checar existência se virar problema
  final codigo = List.generate(4, (_) => letras[_r.nextInt(letras.length)]).join();
  await salas.doc(codigo).set(novaSala(uid, _r));
  return codigo;
}

Future<void> entrarSala(String codigo, String uid) => acao(codigo, (s) => entrar(s, uid, _r));

/// Roda uma ação mostrando o erro na tela; falhas inesperadas viram erro não fatal no Crashlytics.
Future<void> comErro(BuildContext context, Future<void> Function() f) async {
  try {
    await f();
  } on StateError catch (e) {
    if (context.mounted) _aviso(context, e.message);
  } catch (e, s) {
    FirebaseCrashlytics.instance.recordError(e, s, reason: 'falha em ação de partida');
    if (context.mounted) _aviso(context, 'Falha de conexão: $e');
  }
}

void _aviso(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

typedef Regra = Map<String, dynamic> Function(Map<String, dynamic>);

/// Partida contra a CPU: mesmo estado e mesmas regras da sala online, só que em memória.
class PartidaCpu {
  final _mudou = StreamController<Map<String, dynamic>>.broadcast();
  late Map<String, dynamic> s;

  PartidaCpu(String uid) {
    s = novaSala(uid, _r);
    s = {...s, ...entrar(s, cpu, _r)};
  }

  Stream<Map<String, dynamic>> get estado async* {
    yield s;
    yield* _mudou.stream;
  }

  Future<void> aplicar(Regra regra) async {
    s = {...s, ...regra(s)};
    _mudou.add(s);
    if (s['estado'] == 'jogando' && s['vez'] == cpu) {
      await Future.delayed(const Duration(milliseconds: 1200)); // dá tempo de ver a vez passar
      s = {...s, ...jogadaCpu(s)};
      _mudou.add(s);
    }
  }
}

class PartidaPage extends StatefulWidget {
  final String titulo, uid;
  final Stream<Map<String, dynamic>?> estado;
  final Future<void> Function(Regra) aplicar;

  PartidaPage.online(String codigo, this.uid, {super.key})
    : titulo = 'Sala $codigo',
      estado = salas.doc(codigo).snapshots().map((d) => d.data()),
      aplicar = ((r) => acao(codigo, r));

  PartidaPage.cpu(PartidaCpu p, this.uid, {super.key})
    : titulo = 'Contra a CPU',
      estado = p.estado,
      aplicar = p.aplicar;

  @override
  State<PartidaPage> createState() => _PartidaPageState();
}

class _PartidaPageState extends State<PartidaPage> {
  final abaixados = <int>{}; // só local: cada jogador organiza o próprio tabuleiro
  bool modoChute = false;
  bool _registrado = false; // conta o resultado só uma vez por partida

  String get uid => widget.uid;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.titulo)),
    body: StreamBuilder(
      stream: widget.estado,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Erro: ${snap.error}'));
        final s = snap.data;
        if (s == null) return const Center(child: CircularProgressIndicator());
        if (s['estado'] == 'aguardando') return _aguardando();
        return _jogo(s);
      },
    ),
  );

  Widget _aguardando() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Passe este código para o adversário:'),
        SelectableText(
          widget.titulo.split(' ').last,
          style: const TextStyle(fontSize: 48, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        const CircularProgressIndicator(),
      ],
    ),
  );

  Widget _jogo(Map<String, dynamic> s) {
    final fim = s['estado'] == 'fim';
    if (fim && !_registrado) {
      _registrado = true;
      registrarResultado(uid, s['vencedor'] == uid).catchError(
        (e, st) => FirebaseCrashlytics.instance.recordError(e, st, reason: 'falha ao salvar ranking'),
      );
    }
    final minhaVez = !fim && s['vez'] == uid;
    final adv = adversario(s, uid);
    final historico = (s['historico'] as List).reversed.toList();

    final titulo = fim
        ? '${s['vencedor'] == uid ? '🏆 Você venceu!' : 'Você perdeu.'} '
              'O monstro do adversário era ${monstros[s['segredos'][adv]].nome}.'
        : modoChute
        ? 'Toque no monstro que você acha que é o do adversário'
        : minhaVez
        ? 'Sua vez: pergunte ou chute'
        : adv == cpu
        ? 'A CPU está pensando...'
        : 'Vez do adversário...';

    return Column(
      children: [
        ListTile(
          leading: SizedBox(width: 48, child: MonstroCard(monstros[s['segredos'][uid]])),
          title: Text(titulo),
          subtitle: const Text('À esquerda, o seu monstro secreto'),
        ),
        Expanded(
          child: GridView.count(
            crossAxisCount: 6,
            childAspectRatio: .75,
            padding: const EdgeInsets.all(8),
            children: [
              for (var i = 0; i < monstros.length; i++)
                MonstroCard(monstros[i], abaixado: abaixados.contains(i), onTap: () => _tocar(i)),
            ],
          ),
        ),
        SizedBox(
          height: 100,
          child: ListView(
            children: [for (final e in historico) Text(_descrever(e), textAlign: TextAlign.center)],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: fim
              ? FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Voltar ao início'))
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    FilledButton(
                      onPressed: minhaVez && !modoChute ? _perguntar : null,
                      child: const Text('Perguntar'),
                    ),
                    OutlinedButton(
                      onPressed: minhaVez ? () => setState(() => modoChute = !modoChute) : null,
                      child: Text(modoChute ? 'Cancelar chute' : 'Chutar'),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  String _descrever(Map e) {
    final quem = e['por'] == uid
        ? 'Você'
        : e['por'] == cpu
        ? 'CPU'
        : 'Adversário';
    if (e.containsKey('chute')) {
      return '$quem chutou ${monstros[e['chute']].nome} e ${e['r'] ? 'acertou' : 'errou'}!';
    }
    return '$quem: ${perguntas[e['p']].texto} → ${e['r'] ? 'Sim' : 'Não'}';
  }

  Future<void> _tocar(int i) async {
    if (!modoChute) return setState(() => abaixados.contains(i) ? abaixados.remove(i) : abaixados.add(i));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Chutar ${monstros[i].nome}?'),
        content: const Text('Se errar, você perde a partida.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Chutar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => modoChute = false);
    await comErro(context, () => widget.aplicar((s) => chutar(s, uid, i)));
  }

  Future<void> _perguntar() async {
    final p = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => ListView(
        children: [
          for (var i = 0; i < perguntas.length; i++)
            ListTile(title: Text(perguntas[i].texto), onTap: () => Navigator.pop(c, i)),
        ],
      ),
    );
    if (p == null || !mounted) return;
    await comErro(context, () => widget.aplicar((s) => perguntar(s, uid, p)));
  }
}

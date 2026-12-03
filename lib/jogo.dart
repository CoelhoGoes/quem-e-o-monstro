// Regras puras do jogo (sem Flutter nem Firebase), testáveis isoladamente.
// A sala é um Map igual ao documento do Firestore; cada ação devolve os campos a atualizar.
import 'dart:math';

const cores = ['vermelho', 'azul', 'verde', 'roxo'];

const _nomes = [
  'Bolota',
  'Fumaça',
  'Gorgo',
  'Zuzu',
  'Tico',
  'Brutus',
  'Nhoque',
  'Pipoca',
  'Rabisco',
  'Torresmo',
  'Xodó',
  'Bafo',
  'Grude',
  'Lelé',
  'Mingau',
  'Quiabo',
  'Ranzinza',
  'Sabugo',
  'Tufo',
  'Vavá',
  'Farofa',
  'Jiló',
  'Cocada',
  'Paçoca',
];

class Monstro {
  final String nome;
  final int cor, olhos;
  final bool chifres, chapeu, oculos, sorrindo;
  const Monstro(this.nome, this.cor, this.olhos, this.chifres, this.chapeu, this.oculos, this.sorrindo);
  String get _chave => '$cor$olhos$chifres$chapeu$oculos$sorrindo';
}

// Seed fixa: todos os aparelhos geram o mesmo tabuleiro.
final List<Monstro> monstros = () {
  final r = Random(7);
  final vistos = <String>{};
  final lista = <Monstro>[];
  while (lista.length < _nomes.length) {
    final m = Monstro(
      _nomes[lista.length],
      r.nextInt(4),
      1 + r.nextInt(3),
      r.nextBool(),
      r.nextBool(),
      r.nextBool(),
      r.nextBool(),
    );
    if (vistos.add(m._chave)) lista.add(m);
  }
  return lista;
}();

class Pergunta {
  final String texto;
  final bool Function(Monstro) teste;
  const Pergunta(this.texto, this.teste);
}

final perguntas = [
  for (var i = 0; i < cores.length; i++) Pergunta('É ${cores[i]}?', (m) => m.cor == i),
  for (var n = 1; n <= 3; n++) Pergunta('Tem $n olho${n > 1 ? 's' : ''}?', (m) => m.olhos == n),
  Pergunta('Tem chifres?', (m) => m.chifres),
  Pergunta('Usa chapéu?', (m) => m.chapeu),
  Pergunta('Usa óculos?', (m) => m.oculos),
  Pergunta('Está sorrindo?', (m) => m.sorrindo),
];

// ponytail: os segredos ficam no documento e um cliente adulterado poderia lê-los;
// mover para Cloud Functions se trapaça importar.
Map<String, dynamic> novaSala(String uid, Random r) => {
  'jogadores': [uid],
  'segredos': {uid: r.nextInt(monstros.length)},
  'vez': uid,
  'estado': 'aguardando', // aguardando -> jogando -> fim
  'historico': [],
  'vencedor': null,
};

Map<String, dynamic> entrar(Map<String, dynamic> s, String uid, Random r) {
  if (s['estado'] != 'aguardando') throw StateError('Essa sala já está cheia ou encerrada');
  int segredo;
  do {
    segredo = r.nextInt(monstros.length);
  } while ((s['segredos'] as Map).containsValue(segredo)); // monstros diferentes evitam confusão
  return {
    'jogadores': [...s['jogadores'], uid],
    'segredos': {...s['segredos'], uid: segredo},
    'estado': 'jogando',
  };
}

String adversario(Map<String, dynamic> s, String uid) => (s['jogadores'] as List).firstWhere((j) => j != uid);

void _exigirVez(Map<String, dynamic> s, String uid) {
  if (s['estado'] != 'jogando') throw StateError('A partida não está em andamento');
  if (s['vez'] != uid) throw StateError('Não é a sua vez');
}

Map<String, dynamic> perguntar(Map<String, dynamic> s, String uid, int p) {
  _exigirVez(s, uid);
  final adv = adversario(s, uid);
  final resposta = perguntas[p].teste(monstros[s['segredos'][adv]]);
  return {
    'historico': [
      ...s['historico'],
      {'por': uid, 'p': p, 'r': resposta},
    ],
    'vez': adv,
  };
}

Map<String, dynamic> chutar(Map<String, dynamic> s, String uid, int m) {
  _exigirVez(s, uid);
  final adv = adversario(s, uid);
  final acertou = s['segredos'][adv] == m;
  return {
    'historico': [
      ...s['historico'],
      {'por': uid, 'chute': m, 'r': acertou},
    ],
    'estado': 'fim',
    'vencedor': acertou ? uid : adv,
  };
}

// ---- CPU ----
const cpu = 'cpu';

/// Monstros ainda possíveis para o segredo do adversário, dadas as respostas que a CPU recebeu.
List<int> candidatosCpu(Map<String, dynamic> s) => [
  for (var i = 0; i < monstros.length; i++)
    if ((s['historico'] as List)
        .where((e) => e['por'] == cpu && e.containsKey('p'))
        .every((e) => perguntas[e['p']].teste(monstros[i]) == e['r']))
      i,
];

/// Busca binária: com 1 candidato, chuta; senão faz a pergunta que divide os candidatos mais perto da metade.
Map<String, dynamic> jogadaCpu(Map<String, dynamic> s) {
  final c = candidatosCpu(s);
  if (c.length == 1) return chutar(s, cpu, c.first);
  int sims(int p) => c.where((i) => perguntas[p].teste(monstros[i])).length;
  final melhor = List.generate(
    perguntas.length,
    (p) => p,
  ).reduce((a, b) => (sims(a) * 2 - c.length).abs() <= (sims(b) * 2 - c.length).abs() ? a : b);
  return perguntar(s, cpu, melhor);
}

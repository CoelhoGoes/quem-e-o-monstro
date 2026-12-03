import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quem_e_o_monstro/jogo.dart';

void main() {
  test('tabuleiro tem 24 monstros e toda pergunta divide o tabuleiro', () {
    expect(monstros.length, 24);
    for (final p in perguntas) {
      final sim = monstros.where(p.teste).length;
      expect(sim, inInclusiveRange(1, 23), reason: p.texto);
    }
  });

  test('partida completa: pergunta, turnos e chute errado', () {
    final r = Random(1);
    var s = novaSala('a', r);
    s = {...s, ...entrar(s, 'b', r)};
    expect(s['estado'], 'jogando');
    expect(s['segredos']['a'], isNot(s['segredos']['b']));
    expect(() => entrar(s, 'c', r), throwsStateError);
    expect(() => perguntar(s, 'b', 0), throwsStateError); // vez de 'a'

    s = {...s, ...perguntar(s, 'a', 0)};
    final resposta = (s['historico'] as List).last['r'];
    expect(resposta, perguntas[0].teste(monstros[s['segredos']['b']]));
    expect(s['vez'], 'b');

    final errado = (s['segredos']['a'] + 1) % monstros.length;
    s = {...s, ...chutar(s, 'b', errado)};
    expect(s['estado'], 'fim');
    expect(s['vencedor'], 'a');
    expect(() => perguntar(s, 'a', 0), throwsStateError);
  });

  test('CPU acha qualquer segredo sem chutar errado', () {
    for (var segredo = 0; segredo < monstros.length; segredo++) {
      var s = novaSala('h', Random(segredo));
      s = {
        ...s,
        ...entrar(s, cpu, Random()),
        'segredos': {'h': segredo, cpu: 0},
      };
      var jogadas = 0;
      while (s['estado'] == 'jogando') {
        s = {...s, ...perguntar(s, 'h', 0)}; // humano só faz uma pergunta inútil
        if (s['estado'] == 'jogando') s = {...s, ...jogadaCpu(s)};
        jogadas++;
      }
      expect(s['vencedor'], cpu, reason: 'segredo $segredo');
      expect(jogadas, lessThanOrEqualTo(8));
    }
  });
}

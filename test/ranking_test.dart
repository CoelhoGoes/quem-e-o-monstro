import 'package:flutter_test/flutter_test.dart';
import 'package:quem_e_o_monstro/ranking.dart';

void main() {
  test('ranking: vitórias, depois menos derrotas, filtrando por região', () {
    final js = [
      {'nome': 'Ana', 'vitorias': 2, 'derrotas': 3, 'uf': 'SP', 'cidade': 'Campinas'},
      {'nome': 'Beto', 'vitorias': 2, 'derrotas': 1, 'uf': 'RJ', 'cidade': 'Niterói'},
      {'nome': 'Caio', 'vitorias': 5, 'uf': 'SP', 'cidade': 'Santos'},
      {'nome': 'Duda', 'uf': 'SP', 'cidade': 'Campinas'}, // ainda sem partidas
    ];
    expect(ordenar(js).map((j) => j['nome']), ['Caio', 'Beto', 'Ana', 'Duda']);
    expect(ordenar(js.where((j) => naRegiao(j, 'SP'))).map((j) => j['nome']), ['Caio', 'Ana', 'Duda']);
    expect(js.where((j) => naRegiao(j, 'SP · Campinas')).map((j) => j['nome']), ['Ana', 'Duda']);
  });
}

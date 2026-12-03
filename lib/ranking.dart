import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

final jogadores = FirebaseFirestore.instance.collection('jogadores');

const ufs = [
  'AC',
  'AL',
  'AM',
  'AP',
  'BA',
  'CE',
  'DF',
  'ES',
  'GO',
  'MA',
  'MG',
  'MS',
  'MT',
  'PA',
  'PB',
  'PE',
  'PI',
  'PR',
  'RJ',
  'RN',
  'RO',
  'RR',
  'RS',
  'SC',
  'SE',
  'SP',
  'TO',
];

/// Chamado uma vez por jogador ao fim de cada partida (online ou contra a CPU).
Future<void> registrarResultado(String uid, bool venceu) => jogadores.doc(uid).set({
  'vitorias': FieldValue.increment(venceu ? 1 : 0),
  'derrotas': FieldValue.increment(venceu ? 0 : 1),
}, SetOptions(merge: true));

/// Critério: mais vitórias primeiro; empate, menos derrotas; depois ordem alfabética.
List<Map<String, dynamic>> ordenar(Iterable<Map<String, dynamic>> js) => js.toList()
  ..sort((a, b) {
    final v = (b['vitorias'] ?? 0).compareTo(a['vitorias'] ?? 0);
    if (v != 0) return v;
    final d = (a['derrotas'] ?? 0).compareTo(b['derrotas'] ?? 0);
    return d != 0 ? d : '${a['nome']}'.compareTo('${b['nome']}');
  });

/// Filtros: 'Geral', 'UF' ou 'UF · Cidade'.
bool naRegiao(Map<String, dynamic> j, String filtro) =>
    filtro == 'Geral' || filtro == j['uf'] || filtro == '${j['uf']} · ${j['cidade']}';

ImageProvider? fotoDe(Map<String, dynamic>? j) =>
    j?['foto'] == null ? null : MemoryImage(base64Decode(j!['foto']));

class PerfilPage extends StatefulWidget {
  final String uid;
  final Map<String, dynamic>? atual;
  const PerfilPage(this.uid, this.atual, {super.key});

  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage> {
  late final nome = TextEditingController(text: widget.atual?['nome']);
  late final cidade = TextEditingController(text: widget.atual?['cidade']);
  late String? uf = widget.atual?['uf'];
  late String? foto = widget.atual?['foto'];
  late bool consentiu = widget.atual?['consentiu'] ?? false;

  Future<void> _escolherFoto(ImageSource origem) async {
    // Miniatura pequena guardada no próprio documento: o Storage exige plano pago.
    final img = await ImagePicker().pickImage(
      source: origem,
      maxWidth: 160,
      maxHeight: 160,
      imageQuality: 60,
    );
    if (img != null) {
      final bytes = await img.readAsBytes();
      setState(() => foto = base64Encode(bytes));
    }
  }

  Future<void> _salvar() async {
    if (nome.text.trim().isEmpty || cidade.text.trim().isEmpty || uf == null) {
      return _aviso('Preencha apelido, cidade e estado');
    }
    if (!consentiu) return _aviso('É preciso aceitar para aparecer no ranking');
    await jogadores.doc(widget.uid).set({
      'nome': nome.text.trim(),
      'cidade': cidade.text.trim(),
      'uf': uf,
      'foto': foto,
      'consentiu': true,
    }, SetOptions(merge: true));
    if (mounted) Navigator.pop(context);
  }

  void _aviso(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Seu perfil')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        CircleAvatar(
          radius: 48,
          backgroundImage: fotoDe({'foto': foto}),
          child: foto == null ? const Icon(Icons.person, size: 48) : null,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => _escolherFoto(ImageSource.camera),
              icon: const Icon(Icons.photo_camera),
              label: const Text('Câmera'),
            ),
            TextButton.icon(
              onPressed: () => _escolherFoto(ImageSource.gallery),
              icon: const Icon(Icons.photo),
              label: const Text('Galeria'),
            ),
            if (foto != null)
              IconButton(onPressed: () => setState(() => foto = null), icon: const Icon(Icons.delete)),
          ],
        ),
        TextField(
          controller: nome,
          maxLength: 20,
          decoration: const InputDecoration(labelText: 'Apelido (não use seu nome completo)'),
        ),
        TextField(
          controller: cidade,
          decoration: const InputDecoration(labelText: 'Cidade'),
        ),
        DropdownButtonFormField<String>(
          initialValue: uf,
          decoration: const InputDecoration(labelText: 'Estado'),
          items: [for (final u in ufs) DropdownMenuItem(value: u, child: Text(u))],
          onChanged: (v) => setState(() => uf = v),
        ),
        const SizedBox(height: 16),
        CheckboxListTile(
          value: consentiu,
          onChanged: (v) => setState(() => consentiu = v!),
          title: const Text(
            'Autorizo que meu apelido, foto (se houver), cidade e estado '
            'apareçam no ranking público do jogo.',
          ),
          subtitle: const Text('Não coletamos GPS, e-mail nem nome real.'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _salvar, child: const Text('Salvar')),
      ],
    ),
  );
}

class RankingPage extends StatefulWidget {
  final String uid;
  const RankingPage(this.uid, {super.key});

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  String filtro = 'Geral';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ranking')),
    body: StreamBuilder(
      // ponytail: lê todos os jogadores e filtra/ordena no aparelho; com milhares de
      // jogadores, trocar por where('uf') + orderBy('vitorias') com índice composto.
      stream: jogadores.where('consentiu', isEqualTo: true).snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Erro: ${snap.error}'));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final todos = [
          for (final d in snap.data!.docs) {...d.data(), 'id': d.id},
        ];
        final regioes = {
          for (final j in todos) ...[j['uf'] as String, '${j['uf']} · ${j['cidade']}'],
        }.toList()..sort();
        final lista = ordenar(todos.where((j) => naRegiao(j, filtro)));
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: DropdownButtonFormField<String>(
                initialValue: filtro,
                decoration: const InputDecoration(labelText: 'Região'),
                items: [
                  for (final r in ['Geral', ...regioes]) DropdownMenuItem(value: r, child: Text(r)),
                ],
                onChanged: (v) => setState(() => filtro = v!),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Ordem: mais vitórias; no empate, menos derrotas.'),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (var i = 0; i < lista.length; i++)
                    ListTile(
                      selected: lista[i]['id'] == widget.uid,
                      leading: CircleAvatar(
                        backgroundImage: fotoDe(lista[i]),
                        child: lista[i]['foto'] == null ? Text('${lista[i]['nome']}'[0]) : null,
                      ),
                      title: Text('${i + 1}º  ${lista[i]['nome']}'),
                      subtitle: Text('${lista[i]['cidade']}/${lista[i]['uf']}'),
                      trailing: Text('${lista[i]['vitorias'] ?? 0} V · ${lista[i]['derrotas'] ?? 0} D'),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

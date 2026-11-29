import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/servico_model.dart';
import 'gravacoes_firestore.dart';

class ServicoRepository {
  final _col = FirebaseFirestore.instance.collection('servicos');

  Future<CriacaoConfirmada> inserir(Servico servico, {String? operacaoId}) =>
      criarCadastro(_col, servico.toFirestore(), operacaoId);

  Future<List<Servico>> listarTodos() async {
    final snapshot = await _col
        .orderBy('nome')
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.map(Servico.fromFirestore).toList();
  }

  Future<void> atualizar(Servico servico) async {
    if (servico.id == null) {
      throw ArgumentError('Serviço sem id não pode ser atualizado.');
    }
    await atualizarCadastro(
      _col.doc(servico.id),
      servico.toFirestore(),
      servico.versaoEdicao,
    );
  }

  Future<void> desativar(String id, {int versao = 0}) =>
      atualizarCadastro(_col.doc(id), {'ativo': false}, versao);
}

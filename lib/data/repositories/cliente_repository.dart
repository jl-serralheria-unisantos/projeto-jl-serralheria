import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/cliente_model.dart';
import 'gravacoes_firestore.dart';

class ClienteRepository {
  final _col = FirebaseFirestore.instance.collection('clientes');

  Future<CriacaoConfirmada> inserir(Cliente cliente, {String? operacaoId}) =>
      criarCadastro(_col, cliente.toFirestore(), operacaoId);

  Future<List<Cliente>> listarTodos() async {
    final snapshot = await _col
        .orderBy('nome')
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.map(Cliente.fromFirestore).toList();
  }

  Future<Cliente?> buscarPorId(String id, {bool noServidor = false}) async {
    final doc = await _col
        .doc(id)
        .get(noServidor ? const GetOptions(source: Source.server) : null);
    if (!doc.exists) return null;
    return Cliente.fromFirestore(doc);
  }

  Future<void> atualizar(Cliente cliente) async {
    if (cliente.id == null) {
      throw ArgumentError('Cliente sem id não pode ser atualizado.');
    }
    // A edição do cadastro não altera seu estado de arquivamento.
    await atualizarCadastro(
      _col.doc(cliente.id),
      cliente.toFirestore()..remove('arquivado'),
      cliente.versaoEdicao,
    );
  }

  Future<void> definirArquivamento(
    String id,
    bool arquivado, {
    int versao = 0,
  }) => atualizarCadastro(_col.doc(id), {'arquivado': arquivado}, versao);
}

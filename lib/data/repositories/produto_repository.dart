import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/produto_model.dart';
import 'gravacoes_firestore.dart';

class ProdutoRepository {
  final _col = FirebaseFirestore.instance.collection('produtos');

  Future<CriacaoConfirmada> inserir(Produto produto, {String? operacaoId}) =>
      criarCadastro(_col, produto.toFirestore(), operacaoId);

  Future<List<Produto>> listarTodos() async {
    final snapshot = await _col
        .orderBy('nome')
        .get(const GetOptions(source: Source.server));
    final lista = snapshot.docs.map(Produto.fromFirestore).toList();
    // Ordena localmente por categoria depois nome (evita índice composto)
    lista.sort((a, b) {
      final cat = a.categoria.compareTo(b.categoria);
      if (cat != 0) return cat;
      return (a.codigo ?? a.nome).compareTo(b.codigo ?? b.nome);
    });
    return lista;
  }

  Future<void> atualizar(Produto produto) async {
    if (produto.id == null) {
      throw ArgumentError('Produto sem id não pode ser atualizado.');
    }
    await atualizarCadastro(
      _col.doc(produto.id),
      produto.toFirestore(),
      produto.versaoEdicao,
    );
  }

  Future<void> desativar(String id, {int versao = 0}) =>
      atualizarCadastro(_col.doc(id), {'ativo': false}, versao);
}

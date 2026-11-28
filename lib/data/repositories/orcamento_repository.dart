import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/orcamento_model.dart';

class OrcamentoConflito implements Exception {
  const OrcamentoConflito(this.mensagem);
  final String mensagem;

  @override
  String toString() => mensagem;
}

sealed class ResultadoEmissao {
  const ResultadoEmissao();
}

final class EmissaoAutorizada extends ResultadoEmissao {
  const EmissaoAutorizada(this.orcamento);

  final Orcamento orcamento;
}

final class EmissaoDivergente extends ResultadoEmissao {
  const EmissaoDivergente();
}

class OrcamentoRepository {
  final _firestore = FirebaseFirestore.instance;
  final _col = FirebaseFirestore.instance.collection('orcamentos');

  Future<String> inserir(Orcamento orcamento) async {
    final doc = await _col.add(orcamento.toFirestore());
    return doc.id;
  }

  Future<void> atualizar(Orcamento orcamento) async {
    final id = orcamento.id;
    if (id == null) {
      throw ArgumentError('Orcamento sem id nao pode ser atualizado.');
    }
    await _transacao(id, (tx, ref, atual) {
      if (!atual.vigente || atual.conteudoProtegido) {
        throw const OrcamentoConflito(
          'A versão mudou. Recarregue os orçamentos antes de editar.',
        );
      }
      tx.update(ref, {
        ...orcamento.toFirestore(preservarTotalOriginal: true),
        if (orcamento.observacoesParaCliente.isEmpty)
          'observacoes_para_cliente': FieldValue.delete(),
      });
    });
  }

  Future<Orcamento> inserirRevisao(String anteriorId, Orcamento revisao) {
    final novaRef = _col.doc();
    return _transacao(anteriorId, (tx, anteriorRef, atual) {
      if (!atual.vigente ||
          !atual.conteudoProtegido ||
          revisao.revisao != atual.revisao + 1) {
        throw const OrcamentoConflito(
          'A versão mudou. Recarregue os orçamentos antes de criar uma revisão.',
        );
      }
      tx.set(novaRef, revisao.toFirestore());
      tx.update(anteriorRef, {'substituido_por_id': novaRef.id});
      return revisao.copyWith(id: novaRef.id);
    });
  }

  Future<ResultadoEmissao> registrarEmissao(
    Orcamento conferido,
    DateTime instante,
  ) async {
    final id = conferido.id;
    if (id == null) {
      throw const OrcamentoConflito('O orçamento ainda não foi salvo.');
    }
    final ref = _col.doc(id);
    final resultado = await _firestore.runTransaction<ResultadoEmissao?>((
      tx,
    ) async {
      final doc = await tx.get(ref);
      if (!doc.exists) return null;
      final atual = Orcamento.fromFirestore(doc);
      // O FlutterFire Web encapsula exceções da aplicação lançadas no callback.
      if (!conferido.mesmoConteudoComercial(atual)) {
        return const EmissaoDivergente();
      }
      if (atual.emitidoEm != null || !atual.vigente) {
        return EmissaoAutorizada(atual);
      }
      tx.update(ref, {'emitido_em': Timestamp.fromDate(instante)});
      return EmissaoAutorizada(atual.copyWith(emitidoEm: instante));
    });
    if (resultado == null) {
      throw const OrcamentoConflito('Orçamento não encontrado.');
    }
    return resultado;
  }

  Future<List<Orcamento>> listarTodos() async {
    // orderBy omitiria documentos históricos sem data_criacao.
    final snapshot = await _col.get();
    return snapshot.docs.map(Orcamento.fromFirestore).toList()
      ..sort(Orcamento.maisRecentePrimeiro);
  }

  Future<Orcamento?> buscarPorId(String id, {bool noServidor = false}) async {
    final doc = await _col
        .doc(id)
        .get(noServidor ? const GetOptions(source: Source.server) : null);
    if (!doc.exists) return null;
    return Orcamento.fromFirestore(doc);
  }

  Future<Orcamento> atualizarStatus({
    required String orcamentoId,
    required String status,
  }) async {
    final instante = DateTime.now();
    return _transacao(orcamentoId, (tx, ref, atual) {
      if (!atual.vigente) {
        throw const OrcamentoConflito(
          'A revisão substituída é somente leitura.',
        );
      }
      final marcarEmissao =
          atual.emitidoEm == null &&
          (atual.status != 'em_aberto' || status != 'em_aberto');
      tx.update(ref, {
        'status': status,
        if (marcarEmissao) 'emitido_em': Timestamp.fromDate(instante),
      });
      return atual.copyWith(
        status: status,
        emitidoEm: marcarEmissao ? instante : null,
      );
    });
  }

  Future<void> excluir(String id) async {
    await _transacao(id, (tx, ref, atual) {
      if (!atual.podeExcluir) {
        throw const OrcamentoConflito('O orçamento faz parte do histórico.');
      }
      tx.delete(ref);
    });
  }

  Future<T> _transacao<T>(
    String id,
    T Function(Transaction, DocumentReference<Map<String, dynamic>>, Orcamento)
    operar,
  ) {
    final ref = _col.doc(id);
    return _firestore.runTransaction((tx) async {
      final doc = await tx.get(ref);
      if (!doc.exists) {
        throw const OrcamentoConflito('Orçamento não encontrado.');
      }
      return operar(tx, ref, Orcamento.fromFirestore(doc));
    });
  }
}

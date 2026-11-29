import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/orcamento_model.dart';
import '../models/cliente_model.dart';
import 'gravacoes_firestore.dart';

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

  Future<CriacaoConfirmada> inserir(
    Orcamento orcamento, {
    String? operacaoId,
  }) => _criar(orcamento, operacaoId: operacaoId);

  Future<void> atualizar(Orcamento orcamento) async {
    final id = orcamento.id;
    if (id == null) {
      throw ArgumentError('Orcamento sem id nao pode ser atualizado.');
    }
    await _transacao<void>(id, orcamento.versaoEdicao, (
      tx,
      ref,
      atual,
      _,
    ) async {
      if (!atual.vigente) return const Rejeitado(MotivoGravacao.conflito);
      if (atual.conteudoProtegido) {
        return atual.mesmaEdicao(orcamento)
            ? const Gravado(null)
            : const Rejeitado(MotivoGravacao.conflito);
      }
      final problema = await _validarCliente(tx, orcamento, atual);
      if (problema != null) return Rejeitado(problema);
      tx.update(ref, {
        ...orcamento.toFirestore(preservarTotalOriginal: true),
        'versao_edicao': atual.versaoEdicao + 1,
        if (orcamento.observacoesParaCliente.isEmpty)
          'observacoes_para_cliente': FieldValue.delete(),
      });
      return const Gravado(null);
    });
  }

  Future<CriacaoConfirmada> inserirRevisao(
    Orcamento anterior,
    Orcamento revisao, {
    String? operacaoId,
  }) => _criar(revisao, anterior: anterior, operacaoId: operacaoId);

  Future<CriacaoConfirmada> _criar(
    Orcamento proposta, {
    Orcamento? anterior,
    String? operacaoId,
  }) {
    final ref = _col.doc(operacaoId);
    final anteriorRef = anterior == null ? null : _col.doc(anterior.id!);
    final dados = proposta.toFirestore();
    final identidade = identidadeCriacao(
      dados,
      ref.id,
      anterior == null ? 'orcamentos' : 'revisoes',
    );
    return transacionar(_firestore, (tx) async {
      final doc = await tx.get(ref);
      final existente = criacaoExistente(doc, identidade);
      if (existente != null) {
        if (doc.data()?['revisao_anterior_id'] != anterior?.id) {
          return const Rejeitado(MotivoGravacao.identificadorOcupado);
        }
        return existente;
      }
      Orcamento? atual;
      if (anteriorRef != null) {
        final base = await tx.get(anteriorRef);
        if (!base.exists || base.data()?['excluido'] == true) {
          return const Rejeitado(MotivoGravacao.inexistente);
        }
        atual = Orcamento.fromFirestore(base);
        if (atual.historicoInconsistente ||
            atual.versaoEdicao != anterior!.versaoEdicao ||
            !atual.vigente ||
            !atual.conteudoProtegido ||
            proposta.revisaoAnteriorId != atual.id ||
            proposta.revisao != atual.revisao + 1) {
          return const Rejeitado(MotivoGravacao.conflito);
        }
      }
      final problema = await _validarCliente(tx, proposta, atual);
      if (problema != null) return Rejeitado(problema);
      tx.set(ref, dadosDaCriacao(dados, ref.id, identidade));
      if (anteriorRef != null) {
        tx.update(anteriorRef, {
          'substituido_por_id': ref.id,
          'versao_edicao': atual!.versaoEdicao + 1,
        });
      }
      return Gravado(CriacaoConfirmada(ref.id));
    });
  }

  Future<MotivoGravacao?> _validarCliente(
    Transaction tx,
    Orcamento proposta,
    Orcamento? anterior,
  ) async {
    final mesmoCliente = anterior?.clienteId == proposta.clienteId;
    final snapshot = proposta.clienteSnapshot;
    if (mesmoCliente &&
        snapshot?.mesmoContato(anterior?.clienteSnapshot) == true) {
      return null;
    }
    final doc = await tx.get(
      _firestore.collection('clientes').doc(proposta.clienteId),
    );
    if (!doc.exists) return MotivoGravacao.inexistente;
    final cliente = Cliente.fromFirestore(doc);
    if (!mesmoCliente && cliente.arquivado) {
      return MotivoGravacao.clienteArquivado;
    }
    if (!ClienteSnapshot.deCadastro(cliente).mesmoContato(snapshot)) {
      return MotivoGravacao.contatoAlterado;
    }
    return null;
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
    final resultado = await transacionar<ResultadoEmissao?>(_firestore, (
      tx,
    ) async {
      final doc = await tx.get(ref);
      if (!doc.exists || doc.data()?['excluido'] == true) {
        return const Gravado(null);
      }
      final atual = Orcamento.fromFirestore(doc);
      // O FlutterFire Web encapsula exceções da aplicação lançadas no callback.
      if (atual.historicoInconsistente ||
          !conferido.mesmoConteudoComercial(atual)) {
        return const Gravado(EmissaoDivergente());
      }
      if (atual.emitidoEm != null || !atual.vigente) {
        return Gravado(EmissaoAutorizada(atual));
      }
      final versao = atual.versaoEdicao + 1;
      tx.update(ref, {
        'emitido_em': Timestamp.fromDate(instante),
        'versao_edicao': versao,
      });
      return Gravado(
        EmissaoAutorizada(
          atual.copyWith(emitidoEm: instante, versaoEdicao: versao),
        ),
      );
    });
    if (resultado == null) {
      throw const OrcamentoConflito('Orçamento não encontrado.');
    }
    return resultado;
  }

  Future<List<Orcamento>> listarTodos() async {
    // orderBy omitiria documentos históricos sem data_criacao.
    final snapshot = await _col.get(const GetOptions(source: Source.server));
    return snapshot.docs
        .where((doc) => doc.data()['excluido'] != true)
        .map(Orcamento.fromFirestore)
        .toList()
      ..sort(Orcamento.maisRecentePrimeiro);
  }

  Future<Orcamento?> buscarPorId(String id, {bool noServidor = false}) async {
    final doc = await _col
        .doc(id)
        .get(noServidor ? const GetOptions(source: Source.server) : null);
    if (!doc.exists || doc.data()?['excluido'] == true) return null;
    return Orcamento.fromFirestore(doc);
  }

  Future<Orcamento> atualizarStatus({
    required String orcamentoId,
    required String status,
    int versao = 0,
  }) async {
    final instante = DateTime.now();
    return _transacao(orcamentoId, versao, (tx, ref, atual, _) async {
      if (!atual.vigente) {
        return const Rejeitado(MotivoGravacao.conflito);
      }
      final marcarEmissao =
          atual.emitidoEm == null &&
          (atual.status != 'em_aberto' || status != 'em_aberto');
      if (status == atual.status && !marcarEmissao) return Gravado(atual);
      tx.update(ref, {
        'status': status,
        if (marcarEmissao) 'emitido_em': Timestamp.fromDate(instante),
        'versao_edicao': atual.versaoEdicao + 1,
      });
      return Gravado(
        atual.copyWith(
          status: status,
          emitidoEm: marcarEmissao ? instante : null,
          versaoEdicao: atual.versaoEdicao + 1,
        ),
      );
    });
  }

  Future<void> excluir(String id, {int versao = 0}) async {
    await _transacao<void>(id, versao, (tx, ref, atual, dados) async {
      if (!atual.podeExcluir) {
        return const Rejeitado(MotivoGravacao.conflito);
      }
      // Mantém apenas o recibo técnico, para que um reenvio não recrie o rascunho.
      tx.set(ref, {
        'excluido': true,
        'versao_edicao': atual.versaoEdicao + 1,
        'operacao_criacao': ?dados['operacao_criacao'],
        'identidade_criacao': ?dados['identidade_criacao'],
      });
      return const Gravado(null);
    });
  }

  Future<T> _transacao<T>(
    String id,
    int versao,
    Future<ResultadoGravacao<T>> Function(
      Transaction,
      DocumentReference<DadosFirestore>,
      Orcamento,
      DadosFirestore,
    )
    operar,
  ) {
    final ref = _col.doc(id);
    return transacionar(_firestore, (tx) async {
      final doc = await tx.get(ref);
      final dados = doc.data();
      if (dados == null || dados['excluido'] == true) {
        return const Rejeitado(MotivoGravacao.inexistente);
      }
      if (versaoDosDados(dados) != versao) {
        return const Rejeitado(MotivoGravacao.conflito);
      }
      final atual = Orcamento.fromFirestore(doc);
      if (atual.historicoInconsistente) {
        return const Rejeitado(MotivoGravacao.conflito);
      }
      return operar(tx, ref, atual, dados);
    });
  }
}

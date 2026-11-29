import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

import '../models/versao_edicao.dart';

enum MotivoGravacao {
  conflito,
  inexistente,
  clienteArquivado,
  contatoAlterado,
  identificadorOcupado,
  criacaoExcluida,
}

class GravacaoRejeitada implements Exception {
  const GravacaoRejeitada(this.motivo);

  final MotivoGravacao motivo;

  @override
  String toString() => switch (motivo) {
    MotivoGravacao.conflito =>
      'O registro mudou em outra operação. Confira a versão atual antes de salvar.',
    MotivoGravacao.inexistente => 'O registro não existe mais.',
    MotivoGravacao.clienteArquivado =>
      'O cliente foi arquivado. Selecione um cliente ativo.',
    MotivoGravacao.contatoAlterado =>
      'Os dados do cliente mudaram. Confira o contato atualizado antes de salvar.',
    MotivoGravacao.identificadorOcupado =>
      'O identificador da operação já pertence a outro registro.',
    MotivoGravacao.criacaoExcluida =>
      'A criação foi confirmada, mas o orçamento foi excluído depois.',
  };
}

sealed class ResultadoGravacao<T> {
  const ResultadoGravacao();
}

final class Gravado<T> extends ResultadoGravacao<T> {
  const Gravado(this.valor);
  final T valor;
}

final class Rejeitado<T> extends ResultadoGravacao<T> {
  const Rejeitado(this.motivo);
  final MotivoGravacao motivo;
}

Future<T> transacionar<T>(
  FirebaseFirestore firestore,
  Future<ResultadoGravacao<T>> Function(Transaction) operar,
) async {
  var leituraAutorizada = false;
  Future<ResultadoGravacao<T>> executar() async {
    leituraAutorizada = false;
    ({FirebaseException erro, StackTrace pilha})? falhaLeitura;
    try {
      return await firestore.runTransaction((tx) async {
        leituraAutorizada = false;
        falhaLeitura = null;
        try {
          final resultado = await operar(tx);
          leituraAutorizada = resultado is Gravado<T>;
          return resultado;
        } on FirebaseException catch (erro, pilha) {
          falhaLeitura = (erro: erro, pilha: pilha);
          rethrow;
        }
      });
    } catch (_) {
      // A rejeição aborta a transação. Preserve o erro original da leitura
      // quando a ponte Web devolver somente a exceção encapsulada.
      if (falhaLeitura case final falha?) {
        Error.throwWithStackTrace(falha.erro, falha.pilha);
      }
      rethrow;
    }
  }

  ResultadoGravacao<T> resultado;
  try {
    resultado = await executar();
  } on FirebaseException catch (erro) {
    if (erro.code != 'permission-denied' || !leituraAutorizada) rethrow;
    // As regras podem avaliar a escrita após uma mudança concorrente. Repete
    // a transação uma vez para verificar as precondições no servidor. Só o
    // callback pode indicar conflito. Uma nova negativa conserva o erro Firebase.
    resultado = await executar();
  }
  // A ponte Web encapsula exceções da aplicação lançadas no callback.
  return switch (resultado) {
    Gravado(:final valor) => valor,
    Rejeitado(:final motivo) => throw GravacaoRejeitada(motivo),
  };
}

class CriacaoConfirmada {
  const CriacaoConfirmada(
    this.id, {
    this.jaConcluida = false,
    this.excluida = false,
  });
  final String id;
  final bool jaConcluida;
  final bool excluida;
}

typedef DadosFirestore = Map<String, dynamic>;

int versaoDosDados(DadosFirestore dados) => lerVersaoEdicao(dados);

String identidadeCriacao(DadosFirestore dados, String id, String tipo) {
  final canonico = jsonEncode(['v1', id, tipo, _canonizar(dados)]);
  return sha256.convert(utf8.encode(canonico)).toString();
}

Object? _canonizar(Object? valor) => switch (valor) {
  Timestamp() => ['timestamp', valor.seconds, valor.nanoseconds],
  Map<String, dynamic>() => [
    'map',
    for (final chave in valor.keys.toList()..sort())
      [chave, _canonizar(valor[chave])],
  ],
  List() => ['list', for (final item in valor) _canonizar(item)],
  num() when valor.isFinite && valor == valor.truncateToDouble() =>
    valor.toInt(),
  _ => valor,
};

DadosFirestore dadosDaCriacao(
  DadosFirestore dados,
  String id,
  String identidade,
) => {
  ...dados,
  'versao_edicao': 1,
  'operacao_criacao': id,
  'identidade_criacao': identidade,
};

ResultadoGravacao<CriacaoConfirmada>? criacaoExistente(
  DocumentSnapshot<DadosFirestore> doc,
  String identidade,
) {
  final dados = doc.data();
  if (dados == null) return null;
  if (!confereIdentidadeCriacao(dados, doc.id, identidade)) {
    return const Rejeitado(MotivoGravacao.identificadorOcupado);
  }
  return Gravado(
    CriacaoConfirmada(
      doc.id,
      jaConcluida: true,
      excluida: dados['excluido'] == true,
    ),
  );
}

bool confereIdentidadeCriacao(
  DadosFirestore dados,
  String id,
  String? identidade,
) =>
    identidade != null &&
    dados['operacao_criacao'] == id &&
    dados['identidade_criacao'] == identidade;

Future<CriacaoConfirmada> criarCadastro(
  CollectionReference<DadosFirestore> colecao,
  DadosFirestore dados,
  String? operacaoId,
) {
  final ref = colecao.doc(operacaoId);
  final identidade = identidadeCriacao(dados, ref.id, colecao.id);
  return transacionar(colecao.firestore, (tx) async {
    final existente = criacaoExistente(await tx.get(ref), identidade);
    if (existente != null) return existente;
    tx.set(ref, dadosDaCriacao(dados, ref.id, identidade));
    return Gravado(CriacaoConfirmada(ref.id));
  });
}

Future<void> atualizarCadastro(
  DocumentReference<DadosFirestore> ref,
  DadosFirestore alteracoes,
  int versaoEsperada,
) => transacionar<void>(ref.firestore, (tx) async {
  final atual = (await tx.get(ref)).data();
  if (atual == null) return const Rejeitado(MotivoGravacao.inexistente);
  if (versaoEsperada < 0 || versaoDosDados(atual) != versaoEsperada) {
    return const Rejeitado(MotivoGravacao.conflito);
  }
  tx.update(ref, {...alteracoes, 'versao_edicao': versaoEsperada + 1});
  return const Gravado(null);
});

import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../repositories/gravacoes_firestore.dart';
import 'armazenamento_criacoes.dart';

enum TipoCriacao {
  clientes('Cliente', 'clientes'),
  produtos('Produto', 'produtos'),
  servicos('Serviço', 'servicos'),
  orcamentos('Orçamento', 'orcamentos'),
  revisoes('Revisão', 'orcamentos');

  const TipoCriacao(this.rotulo, this.colecao);
  final String rotulo;
  final String colecao;
}

enum EstadoCriacao {
  preparada('Ainda não enviada'),
  enviada('Aguardando confirmação'),
  desconhecida('Resultado desconhecido'),
  confirmada('Confirmada pelo servidor'),
  excluida('Criação confirmada, mas o orçamento foi excluído depois'),
  conflitoIdentidade(
    'O identificador pertence a outra criação ou não pôde ser verificado',
  ),
  rejeitada('Rejeitada');

  const EstadoCriacao(this.rotulo);
  final String rotulo;

  bool get definitivo => switch (this) {
    confirmada || excluida || conflitoIdentidade || rejeitada => true,
    _ => false,
  };
}

typedef _OperacaoLocal = ({TipoCriacao tipo, String id, String? identidade});
typedef CriacaoPendente = ({
  TipoCriacao tipo,
  String id,
  String? identidade,
  EstadoCriacao estado,
});
typedef VerificarCriacao = Future<EstadoCriacao> Function(CriacaoPendente);

class ResultadoDesconhecido implements Exception {
  const ResultadoDesconhecido({this.falhaDeConexao = false});
  final bool falhaDeConexao;

  @override
  String toString() {
    final inicio = falhaDeConexao ? 'Conexão indisponível. ' : '';
    return '${inicio}O servidor ainda não confirmou a operação. Consulte as gravações pendentes ou tente novamente neste formulário.';
  }
}

class TentativaCriacao {
  TentativaCriacao() : id = _novoId();

  final String id;
  late final DateTime instante = DateTime.now();
  String? _identidadeIncerta;

  static String _novoId() {
    const alfabeto =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final aleatorio = Random.secure();
    return List.generate(
      20,
      (_) => alfabeto[aleatorio.nextInt(alfabeto.length)],
    ).join();
  }
}

class CriacoesPendentes {
  CriacoesPendentes({
    required String projeto,
    required String uid,
    required this.armazenamento,
    required this.verificar,
    required this.sessaoAtiva,
    this.limite = const Duration(seconds: 15),
  }) : _prefixo =
           'jl.criacoes.${Uri.encodeComponent(projeto)}.${Uri.encodeComponent(uid)}/';

  final ArmazenamentoCriacoes armazenamento;
  final VerificarCriacao verificar;
  final bool Function() sessaoAtiva;
  final Duration limite;
  final String _prefixo;
  final _enviando = <String>{};
  static final _idValido = RegExp(r'^[a-zA-Z0-9]{20}$');
  static final _hashValido = RegExp(r'^[a-f0-9]{64}$');

  String _chave(TipoCriacao tipo, String id) => '$_prefixo${tipo.name}/$id';
  String _chaveIdentidade(_OperacaoLocal operacao) =>
      '${_chave(operacao.tipo, operacao.id)}/${operacao.identidade}/';

  Future<List<CriacaoPendente>> listar() async {
    _conferirSessao();
    final dados = await armazenamento.ler(_prefixo);
    _conferirSessao();
    final pendencias = <_OperacaoLocal, EstadoCriacao>{};
    for (final registro in dados.entries) {
      if (!registro.key.startsWith(_prefixo)) continue;
      final partes = registro.key.substring(_prefixo.length).split('/');
      final legado = partes.length == 2;
      if ((!legado && partes.length != 4) || !_idValido.hasMatch(partes[1])) {
        continue;
      }
      if (!legado &&
          (!_hashValido.hasMatch(partes[2]) ||
              !_idValido.hasMatch(partes[3]))) {
        continue;
      }
      final tipo = TipoCriacao.values
          .where((tipo) => tipo.name == partes[0])
          .firstOrNull;
      if (tipo == null) continue;
      final id = partes[1];
      final operacao = (
        tipo: tipo,
        id: id,
        identidade: legado ? null : partes[2],
      );
      pendencias[operacao] =
          legado && registro.value == EstadoCriacao.preparada.name
          ? EstadoCriacao.preparada
          : _enviando.contains(_chave(tipo, id))
          ? EstadoCriacao.enviada
          : EstadoCriacao.desconhecida;
    }
    return [
      for (final MapEntry(key: o, value: estado) in pendencias.entries)
        (tipo: o.tipo, id: o.id, identidade: o.identidade, estado: estado),
    ];
  }

  Future<EstadoCriacao> consultar(CriacaoPendente pendencia) async {
    _conferirSessao();
    final estado = await verificar(pendencia).timeout(limite);
    _conferirSessao();
    // Ausência, cache e os estados locais legados não autorizam remoção.
    if (estado.definitivo) {
      await _limpar((
        tipo: pendencia.tipo,
        id: pendencia.id,
        identidade: pendencia.identidade,
      ));
    }
    return estado == EstadoCriacao.desconhecida &&
            pendencia.estado == EstadoCriacao.preparada
        ? EstadoCriacao.preparada
        : estado;
  }

  Future<CriacaoConfirmada> enviar(
    TipoCriacao tipo,
    TentativaCriacao tentativa,
    DadosFirestore dados,
    Future<CriacaoConfirmada> Function(String) gravar,
  ) async {
    _conferirSessao();
    final chave = _chave(tipo, tentativa.id);
    if (!_enviando.add(chave)) throw const ResultadoDesconhecido();
    try {
      final identidade = identidadeCriacao(dados, tentativa.id, tipo.name);
      final anterior = tentativa._identidadeIncerta;
      if (anterior != null && anterior != identidade) {
        throw StateError(
          'Os dados da tentativa pendente foram alterados. Consulte a operação anterior antes de criar outra.',
        );
      }
      final operacao = (tipo: tipo, id: tentativa.id, identidade: identidade);
      // Uma tentativa possui seu próprio marcador imutável. Outra aba jamais
      // depende deste marcador para recuperar um envio que ela iniciou.
      final marcador =
          '${_chaveIdentidade(operacao)}${TentativaCriacao._novoId()}';
      _conferirSessao();
      await armazenamento.gravar(marcador, EstadoCriacao.enviada.name);
      try {
        _conferirSessao();
        final confirmado = await gravar(tentativa.id).timeout(limite);
        tentativa._identidadeIncerta = null;
        // Uma falha de limpeza local não desfaz uma confirmação do servidor.
        await _limpar(operacao);
        return confirmado;
      } catch (erro) {
        final rejeitado =
            erro is GravacaoRejeitada ||
            (erro is FirebaseException &&
                const {
                  'permission-denied',
                  'unauthenticated',
                  'invalid-argument',
                }.contains(erro.code));
        if (rejeitado) {
          if (erro is GravacaoRejeitada &&
              erro.motivo == MotivoGravacao.identificadorOcupado) {
            await _limpar(operacao);
            tentativa._identidadeIncerta = null;
          } else {
            // Esta tentativa falhou. Tentativas anteriores ou de outra sessão
            // ainda podem concluir com o mesmo ID.
            await _remover(marcador);
          }
          rethrow;
        }
        tentativa._identidadeIncerta = identidade;
        throw ResultadoDesconhecido(
          falhaDeConexao:
              erro is FirebaseException &&
              const {
                'unavailable',
                'network-request-failed',
              }.contains(erro.code),
        );
      }
    } finally {
      _enviando.remove(chave);
    }
  }

  Future<void> _limpar(_OperacaoLocal operacao) async {
    if (!sessaoAtiva()) return;
    if (operacao.identidade == null) {
      await _remover(_chave(operacao.tipo, operacao.id));
      return;
    }
    try {
      final prefixo = _chaveIdentidade(operacao);
      final registros = await armazenamento.ler(prefixo);
      for (final chave in registros.keys) {
        if (chave.startsWith(prefixo)) await _remover(chave);
      }
    } catch (_) {
      // A confirmação do servidor permite repetir a limpeza depois.
    }
  }

  Future<void> _remover(String chave) async {
    if (!sessaoAtiva()) return;
    try {
      await armazenamento.remover(chave);
    } catch (_) {
      // A marca de envio anterior ainda permite verificar o ID no servidor.
    }
  }

  void _conferirSessao() {
    if (!sessaoAtiva()) throw StateError('A sessão foi encerrada.');
  }
}

Future<EstadoCriacao> consultarCriacaoNoFirestore(
  FirebaseFirestore firestore,
  CriacaoPendente pendencia,
) async {
  final doc = await firestore
      .collection(pendencia.tipo.colecao)
      .doc(pendencia.id)
      .get(const GetOptions(source: Source.server));
  if (doc.metadata.isFromCache ||
      doc.metadata.hasPendingWrites ||
      !doc.exists) {
    return EstadoCriacao.desconhecida;
  }
  final dados = doc.data()!;
  if (!confereIdentidadeCriacao(dados, pendencia.id, pendencia.identidade)) {
    return EstadoCriacao.conflitoIdentidade;
  }
  return dados['excluido'] == true
      ? EstadoCriacao.excluida
      : EstadoCriacao.confirmada;
}

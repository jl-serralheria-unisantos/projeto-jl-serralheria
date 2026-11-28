import 'dart:async';

import 'package:flutter/widgets.dart';

import 'data/models/cliente_model.dart';
import 'data/models/cadeias_orcamento.dart';
import 'data/models/orcamento_model.dart';
import 'data/models/produto_model.dart';
import 'data/models/servico_model.dart';
import 'data/operacoes/criacoes_pendentes.dart';
import 'data/repositories/cliente_repository.dart';
import 'data/repositories/gravacoes_firestore.dart';
import 'data/repositories/orcamento_repository.dart';
import 'data/repositories/produto_repository.dart';
import 'data/repositories/servico_repository.dart';
import 'shared/calculo_orcamento.dart';
import 'shared/formatters.dart';
import 'shared/firebase_failure.dart';

class AppStateScope extends InheritedWidget {
  const AppStateScope({super.key, required this.state, required super.child});

  final AppState state;

  static AppState of(BuildContext context) {
    return read(context);
  }

  static AppState read(BuildContext context) {
    final scope = context.findAncestorWidgetOfExactType<AppStateScope>();
    assert(scope != null, 'AppStateScope nao encontrado na arvore.');
    return scope!.state;
  }

  @override
  bool updateShouldNotify(AppStateScope oldWidget) => state != oldWidget.state;
}

// Item usado apenas na UI durante montagem do orçamento (antes de salvar)
class OrcamentoItem {
  const OrcamentoItem({
    required this.id,
    required this.tipo,
    required this.descricao,
    required this.quantidade,
    required this.unidade,
    required this.valorUnitario,
    this.origemId,
    this.observacoes,
    this.detalhesParaCliente,
  });

  final int id;
  final String tipo;
  final String? origemId;
  final String descricao;
  final double quantidade;
  final String unidade;
  final double valorUnitario;
  final String? observacoes;
  final String? detalhesParaCliente;

  BigInt get subtotalCentavos =>
      CalculoOrcamento.centavosLinha(quantidade, valorUnitario);
  double get subtotal => quantidade.isFinite && valorUnitario.isFinite
      ? CalculoOrcamento.reais(subtotalCentavos)
      : double.nan;

  OrcamentoItem copyWith({
    int? id,
    String? tipo,
    String? origemId,
    String? descricao,
    double? quantidade,
    String? unidade,
    double? valorUnitario,
    String? observacoes,
    String? detalhesParaCliente,
  }) {
    return OrcamentoItem(
      id: id ?? this.id,
      tipo: tipo ?? this.tipo,
      origemId: origemId ?? this.origemId,
      descricao: descricao ?? this.descricao,
      quantidade: quantidade ?? this.quantidade,
      unidade: unidade ?? this.unidade,
      valorUnitario: valorUnitario ?? this.valorUnitario,
      observacoes: observacoes ?? this.observacoes,
      detalhesParaCliente: detalhesParaCliente ?? this.detalhesParaCliente,
    );
  }
}

class ResumoPropostas {
  const ResumoPropostas(this.centavos, this.conhecidos, this.invalidos);
  final BigInt centavos;
  final int conhecidos;
  final List<Orcamento> invalidos;

  String get rotulo => invalidos.isEmpty
      ? 'Em propostas'
      : 'Total parcial • a revisar: ${invalidos.length}';
  String get valorFormatado => conhecidos == 0 && invalidos.isNotEmpty
      ? 'Sem valor conhecido'
      : formatarCentavos(centavos);
}

class AppState extends ChangeNotifier {
  AppState({
    ClienteRepository? clientesRepo,
    ProdutoRepository? produtosRepo,
    ServicoRepository? servicosRepo,
    OrcamentoRepository? orcamentosRepo,
    CriacoesPendentes? criacoes,
  }) : _clienteRepo = clientesRepo ?? ClienteRepository(),
       _produtoRepo = produtosRepo ?? ProdutoRepository(),
       _servicoRepo = servicosRepo ?? ServicoRepository(),
       _orcamentoRepo = orcamentosRepo ?? OrcamentoRepository(),
       _criacoes = criacoes {
    carregarTudo();
    if (criacoes != null) unawaited(_verificarPendencias());
  }

  final ClienteRepository _clienteRepo;
  final ProdutoRepository _produtoRepo;
  final ServicoRepository _servicoRepo;
  final OrcamentoRepository _orcamentoRepo;
  final CriacoesPendentes? _criacoes;
  List<CriacaoPendente> pendenciasCriacao = const [];
  final avisosPendencias =
      <({TipoCriacao tipo, String id, EstadoCriacao estado})>{};
  String? erroPendencias;

  final List<Cliente> clientes = [];
  final List<Produto> produtos = [];
  final List<Servico> servicos = [];
  final List<Orcamento> orcamentos = [];

  bool carregando = true;
  String? erroCarregamento;
  int _tempItemId = -1;

  CadeiasOrcamento get _cadeias => CadeiasOrcamento.analisar(orcamentos);

  List<Orcamento> get orcamentosVigentes => _cadeias.vigentes;
  List<Orcamento> get orcamentosNaLista => _cadeias.naLista;
  bool cadeiaInconsistente(Orcamento orcamento) =>
      _cadeias.versoesInconsistentes.contains(orcamento);

  ResumoPropostas get resumoEmPropostas {
    final cadeias = _cadeias;
    var soma = BigInt.zero;
    var conhecidos = 0;
    final invalidos = [...cadeias.inconsistentes];
    for (final proposta in cadeias.vigentes.where(
      (o) => o.status != 'recusado',
    )) {
      final centavos = proposta.totalRegistradoCentavos;
      if (centavos == null) {
        invalidos.add(proposta);
      } else {
        soma += centavos;
        conhecidos++;
      }
    }
    return ResumoPropostas(soma, conhecidos, List.unmodifiable(invalidos));
  }

  List<Produto> get produtosAtivos =>
      produtos.where((p) => p.ativo).toList(growable: false);

  List<Servico> get servicosAtivos =>
      servicos.where((s) => s.ativo).toList(growable: false);

  List<String> get categoriasProdutos {
    final cats = produtos.map((p) => p.categoria).toSet().toList()..sort();
    return cats;
  }

  Cliente? clientePorId(String id) {
    for (final c in clientes) {
      if (c.id == id) return c;
    }
    return null;
  }

  Produto? produtoPorId(String id) {
    for (final p in produtos) {
      if (p.id == id) return p;
    }
    return null;
  }

  Servico? servicoPorId(String id) {
    for (final s in servicos) {
      if (s.id == id) return s;
    }
    return null;
  }

  Orcamento? orcamentoPorId(String id) {
    for (final o in orcamentos) {
      if (o.id == id) return o;
    }
    return null;
  }

  bool _disposed = false;
  int _idCarga = 0;
  int _mutacoes = 0;
  int _idCargaPendencias = 0;
  final _orcamentosExcluidos = <String>{};

  @override
  void dispose() {
    _disposed = true;
    clientes.clear();
    produtos.clear();
    servicos.clear();
    orcamentos.clear();
    pendenciasCriacao = const [];
    avisosPendencias.clear();
    erroPendencias = null;
    erroCarregamento = null;
    super.dispose();
  }

  Future<T> _write<T>(Future<T> Function() operation) async {
    if (_disposed) throw StateError('A sessão foi encerrada.');
    try {
      return await operation().timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const ResultadoDesconhecido();
    } on GravacaoRejeitada {
      rethrow;
    } on ResultadoDesconhecido {
      rethrow;
    } on OrcamentoConflito {
      rethrow;
    } catch (error) {
      throw FirebaseFailure.forOperation(
        error,
        'Não foi possível salvar a alteração.',
      );
    }
  }

  Future<void> carregarTudo() async {
    if (_disposed) return;
    final carga = ++_idCarga;
    final mutacoes = _mutacoes;
    carregando = true;
    erroCarregamento = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _clienteRepo.listarTodos(),
        _produtoRepo.listarTodos(),
        _servicoRepo.listarTodos(),
        _orcamentoRepo.listarTodos(),
      ]);

      if (_disposed || carga != _idCarga) return;
      if (mutacoes != _mutacoes) return carregarTudo();
      _aplicarCarga(
        clientes,
        results[0] as List<Cliente>,
        (c) => c.id,
        (c) => c.versaoEdicao,
      );
      clientes.sort((a, b) => a.nome.compareTo(b.nome));
      _aplicarCarga(
        produtos,
        results[1] as List<Produto>,
        (p) => p.id,
        (p) => p.versaoEdicao,
      );
      _ordenarProdutos();
      _aplicarCarga(
        servicos,
        results[2] as List<Servico>,
        (s) => s.id,
        (s) => s.versaoEdicao,
      );
      servicos.sort((a, b) => a.nome.compareTo(b.nome));
      _aplicarCarga(
        orcamentos,
        (results[3] as List<Orcamento>).where(
          (o) => !_orcamentosExcluidos.contains(o.id),
        ),
        (o) => o.id,
        (o) => o.versaoEdicao,
      );
      orcamentos.sort(Orcamento.maisRecentePrimeiro);
    } catch (e) {
      if (_disposed || carga != _idCarga) return;
      erroCarregamento = FirebaseFailure.forOperation(
        e,
        'Não foi possível carregar os dados.',
      ).message;
    }

    carregando = false;
    if (hasListeners) notifyListeners();
  }

  void _aplicarCarga<T>(
    List<T> lista,
    Iterable<T> carregados,
    String? Function(T) id,
    int Function(T) versao,
  ) {
    final locais = {for (final registro in lista) id(registro): registro};
    lista.clear();
    for (final registro in carregados) {
      final local = locais[id(registro)];
      lista.add(
        local != null && versao(local) > versao(registro) ? local : registro,
      );
    }
  }

  Future<void> _carregarPendencias() async {
    final criacoes = _criacoes;
    if (criacoes == null || _disposed) return;
    final carga = ++_idCargaPendencias;
    try {
      final lista = await criacoes.listar();
      if (_disposed || carga != _idCargaPendencias) return;
      pendenciasCriacao = List.unmodifiable(lista);
      erroPendencias = null;
    } catch (_) {
      if (_disposed || carga != _idCargaPendencias) return;
      erroPendencias = 'Não foi possível consultar as gravações locais.';
    }
    _notify();
  }

  Future<void> _verificarPendencias() async {
    await _carregarPendencias();
    var confirmou = false;
    for (final pendencia in pendenciasCriacao) {
      if (_disposed) return;
      try {
        final estado = await _criacoes!.consultar(pendencia);
        if (_disposed) return;
        if (estado == EstadoCriacao.confirmada ||
            estado == EstadoCriacao.excluida) {
          confirmou = true;
        }
        if (estado == EstadoCriacao.excluida ||
            estado == EstadoCriacao.conflitoIdentidade) {
          avisosPendencias.add((
            tipo: pendencia.tipo,
            id: pendencia.id,
            estado: estado,
          ));
        }
      } catch (_) {
        // A pendência continua disponível para uma consulta explícita.
      }
    }
    await _carregarPendencias();
    if (confirmou && !_disposed) await carregarTudo();
  }

  Future<void> verificarPendencias() => _verificarPendencias();

  void dispensarAvisosPendencias() {
    avisosPendencias.clear();
    _notify();
  }

  Future<EstadoCriacao> consultarPendencia(CriacaoPendente pendencia) async {
    final estado = await _write(() => _criacoes!.consultar(pendencia));
    await _carregarPendencias();
    if (estado == EstadoCriacao.confirmada ||
        estado == EstadoCriacao.excluida) {
      await carregarTudo();
    }
    return estado;
  }

  Future<CriacaoConfirmada> _criar(
    TipoCriacao tipo,
    TentativaCriacao tentativa,
    DadosFirestore dados,
    Future<CriacaoConfirmada> Function(String) enviar,
  ) async {
    final criacoes = _criacoes;
    try {
      final resultado = await _write(
        () => criacoes == null
            ? enviar(tentativa.id)
            : criacoes.enviar(tipo, tentativa, dados, (id) {
                unawaited(_carregarPendencias());
                return enviar(id);
              }),
      );
      if (resultado.jaConcluida && !_disposed) await carregarTudo();
      if (resultado.excluida) {
        throw const GravacaoRejeitada(MotivoGravacao.criacaoExcluida);
      }
      return resultado;
    } finally {
      await _carregarPendencias();
    }
  }

  // ── Clientes ──────────────────────────────────────────────────────────────

  Future<String> salvarCliente(
    Cliente cliente, {
    TentativaCriacao? tentativa,
  }) async {
    if (cliente.id == null) {
      final confirmacao = await _criar(
        TipoCriacao.clientes,
        tentativa ?? TentativaCriacao(),
        cliente.toFirestore(),
        (id) => _clienteRepo.inserir(cliente, operacaoId: id),
      );
      if (!_disposed && !confirmacao.jaConcluida) {
        _guardarCliente(
          Cliente.fromMap(confirmacao.id, {
            ...cliente.toFirestore(),
            'versao_edicao': 1,
          }),
        );
      }
      return confirmacao.id;
    }
    await _write(() => _clienteRepo.atualizar(cliente));
    if (_disposed) return cliente.id!;
    _guardarCliente(
      Cliente.fromMap(cliente.id!, {
        ...cliente.toFirestore(),
        'arquivado': clientePorId(cliente.id!)?.arquivado ?? cliente.arquivado,
        'versao_edicao': cliente.versaoEdicao + 1,
      }),
    );
    return cliente.id!;
  }

  Future<void> definirArquivamentoCliente(
    String id,
    bool arquivado, {
    Cliente? base,
  }) async {
    final cliente = base ?? clientePorId(id);
    if (cliente == null) {
      throw const GravacaoRejeitada(MotivoGravacao.inexistente);
    }
    await _write(
      () => _clienteRepo.definirArquivamento(
        id,
        arquivado,
        versao: cliente.versaoEdicao,
      ),
    );
    if (_disposed) return;
    _guardarCliente(
      Cliente.fromMap(id, {
        ...cliente.toFirestore(),
        'arquivado': arquivado,
        'versao_edicao': cliente.versaoEdicao + 1,
      }),
    );
  }

  void _guardarCliente(Cliente cliente) {
    if (!_guardar(clientes, cliente, (c) => c.id, (c) => c.versaoEdicao)) {
      return;
    }
    clientes.sort((a, b) => a.nome.compareTo(b.nome));
    _notify();
  }

  Future<Cliente?> recarregarClienteDaProposta(String id) async {
    final cliente = await _write(
      () => _clienteRepo.buscarPorId(id, noServidor: true),
    );
    if (!_disposed && cliente != null) _guardarCliente(cliente);
    return cliente;
  }

  // ── Produtos ──────────────────────────────────────────────────────────────

  Future<String> salvarProduto(
    Produto produto, {
    TentativaCriacao? tentativa,
  }) async {
    if (!CalculoOrcamento.valorValido(produto.valorBase)) {
      throw StateError(CalculoOrcamento.mensagemValor);
    }
    if (produto.id == null) {
      final confirmacao = await _criar(
        TipoCriacao.produtos,
        tentativa ?? TentativaCriacao(),
        produto.toFirestore(),
        (id) => _produtoRepo.inserir(produto, operacaoId: id),
      );
      if (!_disposed && !confirmacao.jaConcluida) {
        _guardarProduto(
          Produto.fromMap(confirmacao.id, {
            ...produto.toFirestore(),
            'versao_edicao': 1,
          }),
        );
      }
      return confirmacao.id;
    }
    await _write(() => _produtoRepo.atualizar(produto));
    if (_disposed) return produto.id!;
    _guardarProduto(
      Produto.fromMap(produto.id!, {
        ...produto.toFirestore(),
        'versao_edicao': produto.versaoEdicao + 1,
      }),
    );
    return produto.id!;
  }

  Future<void> desativarProduto(String id, {Produto? base}) async {
    final produto = base ?? produtoPorId(id);
    if (produto == null) {
      throw const GravacaoRejeitada(MotivoGravacao.inexistente);
    }
    await _write(
      () => _produtoRepo.desativar(id, versao: produto.versaoEdicao),
    );
    if (_disposed) return;
    _guardarProduto(
      Produto.fromMap(id, {
        ...produto.toFirestore(),
        'ativo': false,
        'versao_edicao': produto.versaoEdicao + 1,
      }),
    );
  }

  void _guardarProduto(Produto produto) {
    if (!_guardar(produtos, produto, (p) => p.id, (p) => p.versaoEdicao)) {
      return;
    }
    _ordenarProdutos();
    _notify();
  }

  // ── Serviços ──────────────────────────────────────────────────────────────

  Future<String> salvarServico(
    Servico servico, {
    TentativaCriacao? tentativa,
  }) async {
    if (!CalculoOrcamento.valorValido(servico.valorBase)) {
      throw StateError(CalculoOrcamento.mensagemValor);
    }
    if (servico.id == null) {
      final confirmacao = await _criar(
        TipoCriacao.servicos,
        tentativa ?? TentativaCriacao(),
        servico.toFirestore(),
        (id) => _servicoRepo.inserir(servico, operacaoId: id),
      );
      if (!_disposed && !confirmacao.jaConcluida) {
        _guardarServico(
          Servico.fromMap(confirmacao.id, {
            ...servico.toFirestore(),
            'versao_edicao': 1,
          }),
        );
      }
      return confirmacao.id;
    }
    await _write(() => _servicoRepo.atualizar(servico));
    if (_disposed) return servico.id!;
    _guardarServico(
      Servico.fromMap(servico.id!, {
        ...servico.toFirestore(),
        'versao_edicao': servico.versaoEdicao + 1,
      }),
    );
    return servico.id!;
  }

  Future<void> desativarServico(String id, {Servico? base}) async {
    final servico = base ?? servicoPorId(id);
    if (servico == null) {
      throw const GravacaoRejeitada(MotivoGravacao.inexistente);
    }
    await _write(
      () => _servicoRepo.desativar(id, versao: servico.versaoEdicao),
    );
    if (_disposed) return;
    _guardarServico(
      Servico.fromMap(id, {
        ...servico.toFirestore(),
        'ativo': false,
        'versao_edicao': servico.versaoEdicao + 1,
      }),
    );
  }

  void _guardarServico(Servico servico) {
    if (!_guardar(servicos, servico, (s) => s.id, (s) => s.versaoEdicao)) {
      return;
    }
    servicos.sort((a, b) => a.nome.compareTo(b.nome));
    _notify();
  }

  // ── Orçamentos ────────────────────────────────────────────────────────────

  Future<String> salvarOrcamento({
    required String clienteId,
    required List<OrcamentoItem> itens,
    required double desconto,
    required int validadeDias,
    required String observacoes,
    String observacoesParaCliente = '',
    TentativaCriacao? tentativa,
    ClienteSnapshot? contatoConferido,
  }) async {
    _validarDadosOrcamento(itens: itens, validadeDias: validadeDias);
    final operacao = tentativa ?? TentativaCriacao();
    final snapshot =
        contatoConferido ??
        ClienteSnapshot.deCadastro(_clienteParaOrcamento(clienteId));
    final itensEmbutidos = _itensEmbutidos(itens);

    final valorFinal = CalculoOrcamento.total(
      CalculoOrcamento.somar(itensEmbutidos.map((i) => i.subtotalCentavos)),
      desconto,
    );

    final orcamento = Orcamento(
      clienteId: clienteId,
      clienteSnapshot: snapshot,
      dataCriacao: operacao.instante,
      status: 'em_aberto',
      desconto: desconto,
      valorTotal: valorFinal,
      validadeDias: validadeDias,
      observacoes: observacoes,
      observacoesParaCliente: observacoesParaCliente,
      itens: itensEmbutidos,
    );

    final confirmacao = await _criar(
      TipoCriacao.orcamentos,
      operacao,
      orcamento.toFirestore(),
      (id) => _orcamentoRepo.inserir(orcamento, operacaoId: id),
    );
    if (!_disposed && !confirmacao.jaConcluida) {
      _guardarOrcamento(
        orcamento.copyWith(id: confirmacao.id, versaoEdicao: 1),
      );
      _ordenarOrcamentos();
      _notify();
    }
    return confirmacao.id;
  }

  Future<String> atualizarOrcamento({
    required String id,
    required String clienteId,
    required List<OrcamentoItem> itens,
    required double desconto,
    required int validadeDias,
    required String observacoes,
    String? observacoesParaCliente,
    bool atualizarDadosCliente = false,
    Orcamento? base,
    TentativaCriacao? tentativa,
    ClienteSnapshot? contatoConferido,
  }) async {
    _validarDadosOrcamento(itens: itens, validadeDias: validadeDias);

    final anterior = base ?? orcamentoPorId(id);
    if (anterior == null || !anterior.vigente) {
      throw StateError('Abra a revisão vigente para fazer alterações.');
    }
    if (cadeiaInconsistente(anterior)) {
      throw StateError('Os vínculos desta proposta precisam de revisão.');
    }

    final mesmoCliente = anterior.clienteId == clienteId;
    final snapshotAnterior = mesmoCliente ? anterior.clienteSnapshot : null;
    final snapshot = snapshotAnterior != null && !atualizarDadosCliente
        ? snapshotAnterior
        : contatoConferido ??
              ClienteSnapshot.deCadastro(
                _clienteParaOrcamento(
                  clienteId,
                  permitirArquivado: mesmoCliente,
                ),
              );
    final itensEmbutidos = _itensEmbutidos(itens);
    final valorFinal = CalculoOrcamento.total(
      CalculoOrcamento.somar(itensEmbutidos.map((i) => i.subtotalCentavos)),
      desconto,
    );

    final atualizado = anterior.copyWith(
      clienteId: clienteId,
      clienteSnapshot: snapshot,
      desconto: desconto,
      valorTotal: valorFinal,
      validadeDias: validadeDias,
      observacoes: observacoes,
      observacoesParaCliente: observacoesParaCliente,
      itens: itensEmbutidos,
    );

    if (anterior.conteudoProtegido && anterior.mesmaEdicao(atualizado)) {
      await _write(() => _orcamentoRepo.atualizar(atualizado));
      return id;
    }

    if (anterior.conteudoProtegido) {
      final operacao = tentativa ?? TentativaCriacao();
      final revisao = Orcamento(
        clienteId: clienteId,
        clienteSnapshot: snapshot,
        dataCriacao: operacao.instante,
        revisao: anterior.revisao + 1,
        revisaoAnteriorId: id,
        desconto: desconto,
        valorTotal: valorFinal,
        validadeDias: validadeDias,
        observacoes: observacoes,
        observacoesParaCliente:
            observacoesParaCliente ?? anterior.observacoesParaCliente,
        itens: itensEmbutidos,
      );
      final confirmacao = await _criar(
        TipoCriacao.revisoes,
        operacao,
        revisao.toFirestore(),
        (operacaoId) => _orcamentoRepo.inserirRevisao(
          anterior,
          revisao,
          operacaoId: operacaoId,
        ),
      );
      if (!_disposed && !confirmacao.jaConcluida) {
        _guardarOrcamento(
          anterior.copyWith(
            substituidoPorId: confirmacao.id,
            versaoEdicao: anterior.versaoEdicao + 1,
          ),
        );
        _guardarOrcamento(
          revisao.copyWith(id: confirmacao.id, versaoEdicao: 1),
        );
        _ordenarOrcamentos();
        _notify();
      }
      return confirmacao.id;
    }

    await _write(() => _orcamentoRepo.atualizar(atualizado));
    if (_disposed) return id;
    _guardarOrcamento(
      atualizado.copyWith(versaoEdicao: anterior.versaoEdicao + 1),
    );
    _ordenarOrcamentos();
    _notify();
    return id;
  }

  Future<void> atualizarStatusOrcamento(
    String id,
    String status, {
    int? versao,
  }) async {
    final esperada = versao ?? orcamentoPorId(id)?.versaoEdicao;
    if (esperada == null) {
      throw const GravacaoRejeitada(MotivoGravacao.inexistente);
    }
    final atualizado = await _write(
      () => _orcamentoRepo.atualizarStatus(
        orcamentoId: id,
        status: status,
        versao: esperada,
      ),
    );
    if (_disposed) return;
    _guardarOrcamento(atualizado);
    _notify();
  }

  Future<ResultadoEmissao> registrarEmissaoOrcamento(
    Orcamento conferido,
  ) async {
    try {
      final resultado = await _write(
        () => _orcamentoRepo.registrarEmissao(conferido, DateTime.now()),
      );
      if (resultado case EmissaoAutorizada(:final orcamento) when !_disposed) {
        _guardarOrcamento(orcamento);
        _notify();
      }
      return resultado;
    } on OrcamentoConflito {
      await carregarTudo();
      rethrow;
    }
  }

  Future<void> recarregarOrcamentoParaEmissao(String id) async {
    if (_disposed) return;
    final base = orcamentoPorId(id);
    final Orcamento? atualizado;
    try {
      atualizado = await _orcamentoRepo
          .buscarPorId(id, noServidor: true)
          .timeout(const Duration(seconds: 15));
    } catch (erro) {
      throw FirebaseFailure.forOperation(
        erro,
        'Não foi possível recarregar o orçamento.',
      );
    }
    if (_disposed) return;
    if (atualizado == null) {
      if (identical(orcamentoPorId(id), base)) {
        _orcamentosExcluidos.add(id);
        orcamentos.removeWhere((orcamento) => orcamento.id == id);
        _mutacoes++;
      }
    } else {
      _guardarOrcamento(atualizado);
    }
    _notify();
  }

  Future<void> excluirOrcamento(String id, {Orcamento? base}) async {
    final orcamento = orcamentoPorId(id);
    if (orcamento != null && cadeiaInconsistente(orcamento)) {
      throw StateError('Os vínculos desta proposta precisam de revisão.');
    }
    final versao = (base ?? orcamento)?.versaoEdicao;
    if (versao == null) {
      throw const GravacaoRejeitada(MotivoGravacao.inexistente);
    }
    await _write(() => _orcamentoRepo.excluir(id, versao: versao));
    if (_disposed) return;
    _orcamentosExcluidos.add(id);
    orcamentos.removeWhere((o) => o.id == id);
    _mutacoes++;
    _notify();
  }

  int nextTempItemId() => _tempItemId--;

  void _notify() {
    if (!hasListeners) return;
    Future.microtask(() {
      if (hasListeners) notifyListeners();
    });
  }

  void _ordenarProdutos() {
    produtos.sort((a, b) {
      final cat = a.categoria.compareTo(b.categoria);
      if (cat != 0) return cat;
      return (a.codigo ?? a.nome).compareTo(b.codigo ?? b.nome);
    });
  }

  void _ordenarOrcamentos() {
    orcamentos.sort(Orcamento.maisRecentePrimeiro);
  }

  void _guardarOrcamento(Orcamento orcamento) {
    if (_orcamentosExcluidos.contains(orcamento.id)) return;
    _guardar(orcamentos, orcamento, (o) => o.id, (o) => o.versaoEdicao);
  }

  bool _guardar<T>(
    List<T> lista,
    T registro,
    String? Function(T) id,
    int Function(T) versao,
  ) {
    final index = lista.indexWhere((item) => id(item) == id(registro));
    if (index < 0) {
      lista.add(registro);
    } else {
      if (versao(lista[index]) > versao(registro)) return false;
      lista[index] = registro;
    }
    _mutacoes++;
    return true;
  }

  Cliente _clienteParaOrcamento(String id, {bool permitirArquivado = false}) {
    final cliente = clientePorId(id);
    if (cliente == null || (cliente.arquivado && !permitirArquivado)) {
      throw StateError('Selecione um cliente ativo para o orçamento.');
    }
    return cliente;
  }

  void _validarDadosOrcamento({
    required List<OrcamentoItem> itens,
    required int validadeDias,
  }) {
    if (itens.isEmpty) {
      throw StateError('Inclua pelo menos um item no orcamento.');
    }
    if (validadeDias <= 0) {
      throw StateError('Validade deve ser maior que zero.');
    }
    for (final item in itens) {
      if (!CalculoOrcamento.quantidadeValida(item.quantidade)) {
        throw StateError(CalculoOrcamento.mensagemQuantidade);
      }
      if (!CalculoOrcamento.valorValido(item.valorUnitario)) {
        throw StateError(CalculoOrcamento.mensagemValor);
      }
    }
  }

  List<ItemOrcamentoEmbutido> _itensEmbutidos(List<OrcamentoItem> itens) {
    return itens
        .map(
          (item) => ItemOrcamentoEmbutido(
            tipo: item.tipo,
            origemId: item.origemId,
            descricao: item.descricao,
            quantidade: item.quantidade,
            unidade: item.unidade,
            valorUnitario: item.valorUnitario,
            observacoes: item.observacoes,
            detalhesParaCliente: item.detalhesParaCliente,
          ),
        )
        .toList();
  }
}

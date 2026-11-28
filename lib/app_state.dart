import 'package:flutter/widgets.dart';

import 'data/models/cliente_model.dart';
import 'data/models/cadeias_orcamento.dart';
import 'data/models/orcamento_model.dart';
import 'data/models/produto_model.dart';
import 'data/models/servico_model.dart';
import 'data/repositories/cliente_repository.dart';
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
  }) : _clienteRepo = clientesRepo ?? ClienteRepository(),
       _produtoRepo = produtosRepo ?? ProdutoRepository(),
       _servicoRepo = servicosRepo ?? ServicoRepository(),
       _orcamentoRepo = orcamentosRepo ?? OrcamentoRepository() {
    carregarTudo();
  }

  final ClienteRepository _clienteRepo;
  final ProdutoRepository _produtoRepo;
  final ServicoRepository _servicoRepo;
  final OrcamentoRepository _orcamentoRepo;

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

  @override
  void dispose() {
    _disposed = true;
    clientes.clear();
    produtos.clear();
    servicos.clear();
    orcamentos.clear();
    erroCarregamento = null;
    super.dispose();
  }

  Future<T> _write<T>(Future<T> Function() operation) async {
    if (_disposed) throw StateError('A sessão foi encerrada.');
    try {
      return await operation();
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

      if (_disposed) return;
      clientes
        ..clear()
        ..addAll(results[0] as List<Cliente>);
      produtos
        ..clear()
        ..addAll(results[1] as List<Produto>);
      servicos
        ..clear()
        ..addAll(results[2] as List<Servico>);
      orcamentos
        ..clear()
        ..addAll(results[3] as List<Orcamento>);
    } catch (e) {
      if (_disposed) return;
      erroCarregamento = FirebaseFailure.forOperation(
        e,
        'Não foi possível carregar os dados.',
      ).message;
    }

    carregando = false;
    if (hasListeners) notifyListeners();
  }

  // ── Clientes ──────────────────────────────────────────────────────────────

  Future<String> salvarCliente(Cliente cliente) async {
    if (cliente.id == null) {
      final id = await _write(() => _clienteRepo.inserir(cliente));
      if (_disposed) return id;
      final novo = Cliente(
        id: id,
        nome: cliente.nome,
        telefone: cliente.telefone,
        endereco: cliente.endereco,
        observacoes: cliente.observacoes,
        arquivado: cliente.arquivado,
      );
      clientes.add(novo);
      clientes.sort((a, b) => a.nome.compareTo(b.nome));
      _notify();
      return id;
    }
    await _write(() => _clienteRepo.atualizar(cliente));
    if (_disposed) return cliente.id!;
    final index = clientes.indexWhere((c) => c.id == cliente.id);
    if (index >= 0) {
      clientes[index] = Cliente.fromMap(cliente.id!, {
        ...cliente.toFirestore(),
        'arquivado': clientes[index].arquivado,
      });
      clientes.sort((a, b) => a.nome.compareTo(b.nome));
      _notify();
    }
    return cliente.id!;
  }

  Future<void> definirArquivamentoCliente(String id, bool arquivado) async {
    await _write(() => _clienteRepo.definirArquivamento(id, arquivado));
    if (_disposed) return;
    final index = clientes.indexWhere((c) => c.id == id);
    if (index < 0) return;
    final cliente = clientes[index];
    clientes[index] = Cliente.fromMap(id, {
      ...cliente.toFirestore(),
      'arquivado': arquivado,
    });
    _notify();
  }

  // ── Produtos ──────────────────────────────────────────────────────────────

  Future<String> salvarProduto(Produto produto) async {
    if (!CalculoOrcamento.valorValido(produto.valorBase)) {
      throw StateError(CalculoOrcamento.mensagemValor);
    }
    if (produto.id == null) {
      final id = await _write(() => _produtoRepo.inserir(produto));
      if (_disposed) return id;
      final novo = Produto(
        id: id,
        nome: produto.nome,
        codigo: produto.codigo,
        categoria: produto.categoria,
        unidade: produto.unidade,
        valorBase: produto.valorBase,
        observacoes: produto.observacoes,
        ativo: produto.ativo,
      );
      produtos.add(novo);
      _ordenarProdutos();
      _notify();
      return id;
    }
    await _write(() => _produtoRepo.atualizar(produto));
    if (_disposed) return produto.id!;
    final index = produtos.indexWhere((p) => p.id == produto.id);
    if (index >= 0) {
      produtos[index] = produto;
      _ordenarProdutos();
      _notify();
    }
    return produto.id!;
  }

  Future<void> desativarProduto(String id) async {
    await _write(() => _produtoRepo.desativar(id));
    if (_disposed) return;
    final index = produtos.indexWhere((p) => p.id == id);
    if (index < 0) return;
    produtos[index] = Produto.fromMap(id, {
      ...produtos[index].toFirestore(),
      'ativo': false,
    });
    _notify();
  }

  // ── Serviços ──────────────────────────────────────────────────────────────

  Future<String> salvarServico(Servico servico) async {
    if (!CalculoOrcamento.valorValido(servico.valorBase)) {
      throw StateError(CalculoOrcamento.mensagemValor);
    }
    if (servico.id == null) {
      final id = await _write(() => _servicoRepo.inserir(servico));
      if (_disposed) return id;
      final novo = Servico(
        id: id,
        nome: servico.nome,
        unidade: servico.unidade,
        valorBase: servico.valorBase,
        observacoes: servico.observacoes,
        ativo: servico.ativo,
      );
      servicos.add(novo);
      servicos.sort((a, b) => a.nome.compareTo(b.nome));
      _notify();
      return id;
    }
    await _write(() => _servicoRepo.atualizar(servico));
    if (_disposed) return servico.id!;
    final index = servicos.indexWhere((s) => s.id == servico.id);
    if (index >= 0) {
      servicos[index] = servico;
      servicos.sort((a, b) => a.nome.compareTo(b.nome));
      _notify();
    }
    return servico.id!;
  }

  Future<void> desativarServico(String id) async {
    await _write(() => _servicoRepo.desativar(id));
    if (_disposed) return;
    final index = servicos.indexWhere((s) => s.id == id);
    if (index < 0) return;
    servicos[index] = Servico.fromMap(id, {
      ...servicos[index].toFirestore(),
      'ativo': false,
    });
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
  }) async {
    _validarDadosOrcamento(itens: itens, validadeDias: validadeDias);
    final cliente = _clienteParaOrcamento(clienteId);
    final itensEmbutidos = _itensEmbutidos(itens);

    final valorFinal = CalculoOrcamento.total(
      CalculoOrcamento.somar(itensEmbutidos.map((i) => i.subtotalCentavos)),
      desconto,
    );

    final orcamento = Orcamento(
      clienteId: clienteId,
      clienteSnapshot: ClienteSnapshot.deCadastro(cliente),
      dataCriacao: DateTime.now(),
      status: 'em_aberto',
      desconto: desconto,
      valorTotal: valorFinal,
      validadeDias: validadeDias,
      observacoes: observacoes,
      observacoesParaCliente: observacoesParaCliente,
      itens: itensEmbutidos,
    );

    final id = await _write(() => _orcamentoRepo.inserir(orcamento));
    if (_disposed) return id;
    orcamentos.insert(0, orcamento.copyWith(id: id));
    _notify();
    return id;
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
  }) async {
    _validarDadosOrcamento(itens: itens, validadeDias: validadeDias);

    final anterior = orcamentoPorId(id);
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
        : ClienteSnapshot.deCadastro(
            _clienteParaOrcamento(clienteId, permitirArquivado: mesmoCliente),
          );
    final itensEmbutidos = _itensEmbutidos(itens);
    final valorFinal = CalculoOrcamento.total(
      CalculoOrcamento.somar(itensEmbutidos.map((i) => i.subtotalCentavos)),
      desconto,
    );

    if (anterior.conteudoProtegido) {
      final revisao = Orcamento(
        clienteId: clienteId,
        clienteSnapshot: snapshot,
        dataCriacao: DateTime.now(),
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
      final nova = await _write(
        () => _orcamentoRepo.inserirRevisao(id, revisao),
      );
      if (!_disposed) {
        _guardarOrcamento(anterior.copyWith(substituidoPorId: nova.id));
        _guardarOrcamento(nova);
        _ordenarOrcamentos();
        _notify();
      }
      return nova.id!;
    }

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

    await _write(() => _orcamentoRepo.atualizar(atualizado));
    if (_disposed) return id;
    _guardarOrcamento(atualizado);
    _ordenarOrcamentos();
    _notify();
    return id;
  }

  Future<void> atualizarStatusOrcamento(String id, String status) async {
    final atualizado = await _write(
      () => _orcamentoRepo.atualizarStatus(orcamentoId: id, status: status),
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
    final Orcamento? atualizado;
    try {
      atualizado = await _orcamentoRepo.buscarPorId(id, noServidor: true);
    } catch (erro) {
      throw FirebaseFailure.forOperation(
        erro,
        'Não foi possível recarregar o orçamento.',
      );
    }
    if (_disposed) return;
    if (atualizado == null) {
      orcamentos.removeWhere((orcamento) => orcamento.id == id);
    } else {
      _guardarOrcamento(atualizado);
    }
    _notify();
  }

  Future<void> excluirOrcamento(String id) async {
    final orcamento = orcamentoPorId(id);
    if (orcamento != null && cadeiaInconsistente(orcamento)) {
      throw StateError('Os vínculos desta proposta precisam de revisão.');
    }
    await _write(() => _orcamentoRepo.excluir(id));
    if (_disposed) return;
    orcamentos.removeWhere((o) => o.id == id);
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
    final index = orcamentos.indexWhere((o) => o.id == orcamento.id);
    if (index < 0) {
      orcamentos.add(orcamento);
    } else {
      orcamentos[index] = orcamento;
    }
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

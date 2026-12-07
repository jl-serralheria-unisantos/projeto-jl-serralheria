import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../data/models/cliente_model.dart';
import '../../../data/models/orcamento_model.dart';
import '../../../data/operacoes/criacoes_pendentes.dart';
import '../../../data/repositories/gravacoes_firestore.dart';
import '../../../shared/calculo_orcamento.dart';
import '../../../shared/formatters.dart';
import '../../../shared/estados_de_lista.dart';
import '../../../shared/seletor_cadastro.dart';
import 'orcamento_detalhe_page.dart';

class OrcamentoFormPage extends StatefulWidget {
  const OrcamentoFormPage({super.key, this.orcamentoId});

  final String? orcamentoId;

  @override
  State<OrcamentoFormPage> createState() => _OrcamentoFormPageState();
}

class _OrcamentoFormPageState extends State<OrcamentoFormPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _descontoController = TextEditingController(
    text: '0,00',
  );
  final TextEditingController _validadeController = TextEditingController(
    text: '7',
  );
  final TextEditingController _observacoesController = TextEditingController();
  final _observacoesParaClienteController = TextEditingController();

  final List<OrcamentoItem> _itens = [];
  final _tentativa = TentativaCriacao();
  int _tempItemId = -1;
  String? _clienteId;
  bool _salvando = false;
  bool _resultadoDesconhecido = false;
  bool _carregouOrcamentoInicial = false;
  bool _atualizarDadosCliente = false;
  Orcamento? _anterior;
  ClienteSnapshot? _contatoExibido;
  MotivoGravacao? _conflito;
  late AppState _state;

  bool get _editando => widget.orcamentoId != null;
  ClienteSnapshot? _contatoDoCadastro(String? id) {
    final cliente = _state.clientes
        .where((cliente) => cliente.id == id)
        .firstOrNull;
    return cliente == null ? null : ClienteSnapshot.deCadastro(cliente);
  }

  Map<String, String> get _clientesDisponiveis {
    final anterior = _anterior;
    final clientes = {
      for (final cliente in _state.clientes)
        if (cliente.id != null &&
            !cliente.arquivado &&
            cliente.versaoEdicao >= 0)
          cliente.id!: cliente.nome,
    };
    if (anterior != null) {
      final id = anterior.clienteId;
      final cadastro = _state.clientes
          .where((cliente) => cliente.id == id)
          .firstOrNull;
      final nome = anterior.clienteSnapshot?.nome ?? cadastro?.nome;
      if (id.isNotEmpty && nome != null) {
        clientes[id] = cadastro?.arquivado == true ? '$nome (arquivado)' : nome;
      }
    }
    return clientes;
  }

  BigInt? get _subtotalCentavos =>
      _itens.any((i) => !i.quantidade.isFinite || !i.valorUnitario.isFinite)
      ? null
      : CalculoOrcamento.somar(_itens.map((i) => i.subtotalCentavos));
  double? get _desconto => parseDecimalOrNull(_descontoController.text);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppStateScope.read(context);
    _preencherOrcamentoParaEdicao();
  }

  @override
  void dispose() {
    _descontoController.dispose();
    _validadeController.dispose();
    _observacoesController.dispose();
    _observacoesParaClienteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        _preencherOrcamentoParaEdicao();
        final orcamentoId = widget.orcamentoId;
        if (orcamentoId != null && !_carregouOrcamentoInicial) {
          return Scaffold(
            appBar: AppBar(title: const Text('Editar orçamento')),
            body:
                state.cargaDe(ColecaoDados.orcamentos).temDados &&
                    state.cargaDe(ColecaoDados.orcamentos).erro == null
                ? const Center(child: Text('Orçamento não encontrado.'))
                : AvisoColecao(state, ColecaoDados.orcamentos),
          );
        }

        final anterior = _anterior;
        if (anterior != null && !anterior.vigente) {
          return Scaffold(
            appBar: AppBar(title: const Text('Revisão substituída')),
            body: const Center(
              child: Text('Abra a revisão vigente para editar.'),
            ),
          );
        }
        final criandoRevisao = anterior?.conteudoProtegido ?? false;
        final clientes = _clientesDisponiveis;
        final podeSalvar = _editando
            ? state.podeEditarOrcamento
            : state.podeCriarOrcamento;
        if (anterior?.historicoInconsistente == true) {
          return Scaffold(
            appBar: AppBar(title: const Text('Editar orçamento')),
            body: const Center(
              child: Text(
                'Confira os problemas do registro na tela de detalhes.',
              ),
            ),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(
              criandoRevisao
                  ? 'Nova revisão'
                  : _editando
                  ? 'Editar orçamento'
                  : 'Novo orçamento',
            ),
          ),
          body: SafeArea(
            child: !_editando && !state.cargaDe(ColecaoDados.clientes).temDados
                ? AvisoColecao(state, ColecaoDados.clientes)
                : Form(
                    key: _formKey,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 980;
                        return SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1180),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AvisoColecao(state, ColecaoDados.clientes),
                                  if (_editando)
                                    AvisoColecao(
                                      state,
                                      ColecaoDados.orcamentos,
                                    ),
                                  if (clientes.isEmpty && podeSalvar)
                                    const _SemClientes(),
                                  Text(
                                    criandoRevisao
                                        ? 'Ao salvar, você criará a revisão ${anterior!.revisao + 1}. A versão anterior ficará disponível no histórico.'
                                        : _editando
                                        ? 'Edição de orçamento'
                                        : 'Criação de orçamento',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _editando
                                        ? 'Atualize cliente, itens, desconto e observações da proposta.'
                                        : 'Monte a proposta com cliente, múltiplos itens, desconto e observações.',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyLarge,
                                  ),
                                  const SizedBox(height: 16),
                                  if (isWide)
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: _buildDadosOrcamento(clientes),
                                        ),
                                        const SizedBox(width: 16),
                                        SizedBox(
                                          width: 340,
                                          child: _buildResumoOrcamento(),
                                        ),
                                      ],
                                    )
                                  else
                                    Column(
                                      children: [
                                        _buildDadosOrcamento(clientes),
                                        const SizedBox(height: 16),
                                        _buildResumoOrcamento(),
                                      ],
                                    ),
                                  const SizedBox(height: 16),
                                  _ItensSection(
                                    itens: _itens,
                                    onAdd: () => _abrirItemDialog(),
                                    onEdit: _abrirItemDialog,
                                    onDelete: (item) =>
                                        setState(() => _itens.remove(item)),
                                  ),
                                  const SizedBox(height: 20),
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pop(),
                                        child: Text(
                                          _salvando || _resultadoDesconhecido
                                              ? 'Sair e aguardar'
                                              : 'Cancelar',
                                        ),
                                      ),
                                      FilledButton.icon(
                                        onPressed:
                                            _salvando ||
                                                _conflito != null ||
                                                !podeSalvar
                                            ? null
                                            : () => _salvar(context),
                                        icon: const Icon(Icons.save_outlined),
                                        label: Text(
                                          _salvando
                                              ? 'Salvando...'
                                              : criandoRevisao
                                              ? 'Salvar revisão'
                                              : _editando
                                              ? 'Salvar alterações'
                                              : 'Salvar orçamento',
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_conflito != null)
                                    TextButton(
                                      onPressed: _salvando
                                          ? null
                                          : _recarregarParaConferencia,
                                      child: const Text(
                                        'Recarregar para conferência',
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        );
      },
    );
  }

  void _preencherOrcamentoParaEdicao() {
    final orcamentoId = widget.orcamentoId;
    if (_carregouOrcamentoInicial || orcamentoId == null) return;

    final orcamento = _state.orcamentoPorId(orcamentoId);
    if (orcamento == null) return;

    _anterior = orcamento;
    _clienteId = orcamento.clienteId;
    _contatoExibido =
        orcamento.clienteSnapshot ?? _contatoDoCadastro(_clienteId);
    _descontoController.text = decimalText(orcamento.desconto);
    _validadeController.text = '${orcamento.validadeDias}';
    _observacoesController.text = orcamento.observacoes;
    _observacoesParaClienteController.text = orcamento.observacoesParaCliente;
    _itens
      ..clear()
      ..addAll(
        orcamento.itens.map((item) {
          return OrcamentoItem(
            id: _tempItemId--,
            tipo: item.tipo,
            origemId: item.origemId,
            descricao: item.descricao,
            quantidade: item.quantidade,
            unidade: item.unidade,
            valorUnitario: item.valorUnitario,
            observacoes: item.observacoes,
            detalhesParaCliente: item.detalhesParaCliente,
          );
        }),
      );
    _carregouOrcamentoInicial = true;
  }

  Widget _buildDadosOrcamento(Map<String, String> clientes) {
    final anterior = _anterior;
    final podeAtualizarContato =
        anterior?.clienteSnapshot != null &&
        anterior?.clienteId == _clienteId &&
        _clienteId != null &&
        _state.clientes.any((cliente) => cliente.id == _clienteId);
    void selecionarCliente(String? value) => setState(() {
      _clienteId = value;
      _atualizarDadosCliente = false;
      _contatoExibido = value == anterior?.clienteId
          ? anterior?.clienteSnapshot ?? _contatoDoCadastro(value)
          : _contatoDoCadastro(value);
    });
    return _DadosOrcamento(
      clientes: clientes,
      clienteId: clientes.containsKey(_clienteId) ? _clienteId : null,
      onClienteChanged: selecionarCliente,
      buscarCliente: () async {
        final telefones = {
          for (final cliente in _state.clientes) cliente.id: cliente.telefone,
        };
        final selecionado = await escolherCadastro(
          context,
          titulo: 'Selecione um cliente',
          buscarTelefone: true,
          opcoes: [
            for (final entrada in clientes.entries)
              (
                id: entrada.key,
                nome: entrada.value,
                detalhe:
                    entrada.key == anterior?.clienteId &&
                        anterior?.clienteSnapshot != null
                    ? anterior!.clienteSnapshot!.telefone
                    : telefones[entrada.key] ?? '',
              ),
          ],
        );
        if (mounted &&
            selecionado != null &&
            _clientesDisponiveis.containsKey(selecionado)) {
          selecionarCliente(selecionado);
        }
      },
      contato: _contatoExibido,
      atualizarContato: podeAtualizarContato
          ? CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _atualizarDadosCliente,
              title: const Text(
                'Usar os dados atuais do cadastro nesta versão',
              ),
              onChanged: (value) => setState(() {
                _atualizarDadosCliente = value == true;
                _contatoExibido = _atualizarDadosCliente
                    ? _contatoDoCadastro(_clienteId)
                    : anterior?.clienteSnapshot;
              }),
            )
          : null,
      subtotalCentavos: _subtotalCentavos,
      descontoController: _descontoController,
      validadeController: _validadeController,
      observacoesController: _observacoesController,
      observacoesParaClienteController: _observacoesParaClienteController,
      onChanged: () => setState(() {}),
    );
  }

  Widget _buildResumoOrcamento() {
    final subtotal = _subtotalCentavos;
    final desconto = _desconto;
    return _ResumoOrcamento(
      subtotal: subtotal == null
          ? double.nan
          : CalculoOrcamento.reais(subtotal),
      desconto: desconto,
      total:
          subtotal != null &&
              desconto != null &&
              CalculoOrcamento.erroDesconto(subtotal, desconto) == null
          ? CalculoOrcamento.total(subtotal, desconto)
          : null,
      itens: _itens.length,
    );
  }

  Future<void> _abrirItemDialog([OrcamentoItem? item]) async {
    final itemAplicado = await showDialog<OrcamentoItem>(
      context: context,
      builder: (_) => _OrcamentoItemDialog(
        state: _state,
        item: item,
        itemId: item?.id ?? _tempItemId,
        tipoInicial: item?.tipo ?? _tipoInicialParaNovoItem(_state),
      ),
    );

    if (!mounted || itemAplicado == null) return;

    setState(() {
      if (item == null) {
        _tempItemId--;
      }
      final index = _itens.indexWhere((element) => element.id == item?.id);
      if (index >= 0) {
        _itens[index] = itemAplicado;
      } else {
        _itens.add(itemAplicado);
      }
    });
  }

  String _tipoInicialParaNovoItem(AppState state) {
    if (state.podeUsarCatalogo('produto') && state.produtosAtivos.isNotEmpty) {
      return 'produto';
    }
    if (state.podeUsarCatalogo('servico') && state.servicosAtivos.isNotEmpty) {
      return 'servico';
    }
    return 'manual';
  }

  Future<void> _salvar(BuildContext context) async {
    if (_salvando ||
        _conflito != null ||
        !(_editando ? _state.podeEditarOrcamento : _state.podeCriarOrcamento)) {
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_itens.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Inclua pelo menos um item no orçamento.'),
        ),
      );
      return;
    }

    final state = _state;
    final clienteId = _clienteId;
    if (clienteId == null || !_clientesDisponiveis.containsKey(clienteId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione um cliente válido.')),
      );
      return;
    }

    final temItemInvalido = _itens.any(
      (item) =>
          !CalculoOrcamento.quantidadeValida(item.quantidade) ||
          !CalculoOrcamento.valorValido(item.valorUnitario),
    );
    if (temItemInvalido) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Revise as quantidades e os preços dos itens antes de salvar.',
          ),
        ),
      );
      return;
    }

    final itens = List<OrcamentoItem>.from(_itens);
    final desconto = parseDecimalOrNull(_descontoController.text);
    if (desconto == null) return;
    final validadeDias = int.tryParse(_validadeController.text.trim()) ?? 7;
    final observacoes = _observacoesController.text;
    final observacoesParaCliente = _observacoesParaClienteController.text
        .trim();

    final anterior = _anterior;
    final contatoConferido = _contatoExibido;
    final novoTotal = CalculoOrcamento.total(_subtotalCentavos!, desconto);
    setState(() => _salvando = true);
    try {
      if (anterior != null &&
          (anterior.requerRevisao || !anterior.mesmoTotal(novoTotal))) {
        final confirmar = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Atualizar orçamento histórico?'),
            content: Text(
              'Total registrado: ${formatMoney(anterior.valorFinal)}. Total após salvar: ${formatMoney(novoTotal)}.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Voltar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Confirmar'),
              ),
            ],
          ),
        );
        if (!context.mounted) return;
        if (confirmar != true) {
          setState(() => _salvando = false);
          return;
        }
      }
      final orcamentoId = widget.orcamentoId == null
          ? await state.salvarOrcamento(
              clienteId: clienteId,
              itens: itens,
              desconto: desconto,
              validadeDias: validadeDias,
              observacoes: observacoes,
              observacoesParaCliente: observacoesParaCliente,
              tentativa: _tentativa,
              contatoConferido: contatoConferido,
            )
          : await state.atualizarOrcamento(
              id: widget.orcamentoId!,
              clienteId: clienteId,
              itens: itens,
              desconto: desconto,
              validadeDias: validadeDias,
              observacoes: observacoes,
              observacoesParaCliente: observacoesParaCliente,
              atualizarDadosCliente: _atualizarDadosCliente,
              base: anterior,
              tentativa: _tentativa,
              contatoConferido: contatoConferido,
            );

      if (!context.mounted) return;

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => OrcamentoDetalhePage(orcamentoId: orcamentoId),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      setState(() {
        _salvando = false;
        if (e is ResultadoDesconhecido) _resultadoDesconhecido = true;
        if (e is GravacaoRejeitada &&
            (e.motivo == MotivoGravacao.conflito ||
                e.motivo == MotivoGravacao.clienteArquivado ||
                e.motivo == MotivoGravacao.contatoAlterado)) {
          _conflito = e.motivo;
        }
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro ao salvar orçamento: $e')));
    }
  }

  Future<void> _recarregarParaConferencia() async {
    final conflito = _conflito;
    if (conflito == null || _salvando) return;
    setState(() => _salvando = true);
    try {
      final id = widget.orcamentoId;
      final conferirOrcamento =
          conflito == MotivoGravacao.conflito && id != null;
      Orcamento? atual;
      if (conferirOrcamento) {
        await _state.recarregarOrcamentoParaEmissao(id);
        atual = _state.orcamentoPorId(id);
        if (!mounted) return;
        if (atual == null || !atual.vigente) {
          _mensagemConferencia(
            'Abra a revisão vigente. O rascunho digitado permanece neste formulário.',
          );
          return;
        }
      }
      final clienteId = _clienteId;
      final cliente = !conferirOrcamento && clienteId != null
          ? await _state.recarregarClienteDaProposta(clienteId)
          : null;
      if (!mounted) return;
      if (!conferirOrcamento &&
          (cliente == null ||
              (cliente.arquivado && cliente.id != _anterior?.clienteId))) {
        setState(() {
          _clienteId = null;
          _contatoExibido = null;
          _conflito = null;
        });
        _mensagemConferencia('Selecione um cliente ativo para continuar.');
        return;
      }
      final texto = atual == null
          ? [cliente!.nome, cliente.telefone, ?cliente.endereco].join('\n')
          : [
              'Revisão ${atual.revisao} • ${atual.status} • ${formatMoney(atual.valorFinal)}',
              'Desconto ${formatMoney(atual.desconto)} • Validade ${atual.validadeDias} dias',
              atual.clienteSnapshot?.nome ?? 'Contato histórico não registrado',
              ?atual.clienteSnapshot?.telefone,
              ?atual.clienteSnapshot?.endereco,
              for (final item in atual.itens)
                '${item.descricao} • ${quantidadeText(item.quantidade)} ${item.unidade} × ${formatMoney(item.valorUnitario)}'
                    '${item.detalhesParaCliente == null ? '' : '\n${item.detalhesParaCliente}'}'
                    '${item.observacoes == null ? '' : '\n${item.observacoes}'}',
              atual.observacoesParaCliente,
              atual.observacoes,
            ].where((linha) => linha.isNotEmpty).join('\n');
      final conferido = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Confira os dados do servidor'),
          content: SingleChildScrollView(child: Text(texto)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Usar dados conferidos'),
            ),
          ],
        ),
      );
      if (!mounted || conferido != true) return;
      setState(() {
        if (atual != null) _anterior = atual;
        if (cliente != null) {
          _contatoExibido = ClienteSnapshot.deCadastro(cliente);
        }
        _conflito = null;
      });
      _mensagemConferencia(
        'Revise o rascunho preservado e salve quando estiver pronto.',
      );
    } catch (erro) {
      if (mounted) _mensagemConferencia('Não foi possível recarregar. $erro');
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  void _mensagemConferencia(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }
}

class _DadosOrcamento extends StatelessWidget {
  const _DadosOrcamento({
    required this.clientes,
    required this.clienteId,
    required this.onClienteChanged,
    required this.buscarCliente,
    required this.subtotalCentavos,
    required this.descontoController,
    required this.validadeController,
    required this.observacoesController,
    required this.observacoesParaClienteController,
    required this.onChanged,
    this.atualizarContato,
    this.contato,
  });

  final Map<String, String> clientes;
  final String? clienteId;
  final ValueChanged<String?> onClienteChanged;
  final VoidCallback buscarCliente;
  final BigInt? subtotalCentavos;
  final TextEditingController descontoController;
  final TextEditingController validadeController;
  final TextEditingController observacoesController;
  final TextEditingController observacoesParaClienteController;
  final VoidCallback onChanged;
  final Widget? atualizarContato;
  final ClienteSnapshot? contato;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dados da proposta',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            if (clientes.length > 25)
              FormField<String>(
                key: ValueKey(clienteId),
                initialValue: clienteId,
                validator: (valor) =>
                    valor == null ? 'Selecione um cliente.' : null,
                builder: (campo) => OutlinedButton.icon(
                  onPressed: buscarCliente,
                  icon: const Icon(Icons.search),
                  label: Text(
                    campo.errorText ??
                        clientes[clienteId] ??
                        'Selecione um cliente',
                  ),
                ),
              )
            else
              DropdownButtonFormField<String>(
                key: ValueKey(clienteId),
                initialValue: clienteId,
                isExpanded: true,
                hint: const Text('Selecione um cliente'),
                decoration: InputDecoration(
                  labelText: 'Cliente',
                  suffixIcon: IconButton(
                    tooltip: 'Pesquisar cliente',
                    onPressed: buscarCliente,
                    icon: const Icon(Icons.search),
                  ),
                ),
                items: clientes.entries.map((cliente) {
                  return DropdownMenuItem<String>(
                    value: cliente.key,
                    child: Text(cliente.value, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                validator: (value) {
                  if (value == null) return 'Selecione um cliente.';
                  return null;
                },
                onChanged: onClienteChanged,
              ),
            ?atualizarContato,
            if (contato case final cliente?)
              Text(
                [
                  cliente.nome,
                  cliente.telefone,
                  ?cliente.endereco,
                ].where((texto) => texto.isNotEmpty).join(' • '),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: descontoController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Desconto'),
                    validator: (value) {
                      final desconto = parseDecimalOrNull(value ?? '');
                      if (subtotalCentavos == null) {
                        return 'Revise os itens inválidos.';
                      }
                      return CalculoOrcamento.erroDesconto(
                        subtotalCentavos!,
                        desconto,
                      );
                    },
                    onChanged: (_) => onChanged(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: validadeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Validade (dias)',
                    ),
                    validator: (value) {
                      final dias = int.tryParse((value ?? '').trim());
                      if (dias == null || dias <= 0) {
                        return 'Informe dias válidos.';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: observacoesController,
              minLines: 4,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Observações internas',
                helperText: 'Visíveis apenas no aplicativo.',
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: observacoesController,
              builder: (context, valor, _) {
                final interna = valor.text.trim();
                return TextButton(
                  onPressed: interna.isEmpty
                      ? null
                      : () {
                          final publica = observacoesParaClienteController.text
                              .trim();
                          if (publica == interna) return;
                          observacoesParaClienteController.text =
                              publica.isEmpty ? interna : '$publica\n$interna';
                        },
                  child: const Text('Copiar para observações do cliente'),
                );
              },
            ),
            TextFormField(
              controller: observacoesParaClienteController,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Observações para o cliente',
                helperText: 'Este campo aparece no PDF.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumoOrcamento extends StatelessWidget {
  const _ResumoOrcamento({
    required this.subtotal,
    required this.desconto,
    required this.total,
    required this.itens,
  });

  final double subtotal;
  final double? desconto;
  final double? total;
  final int itens;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Resumo',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 14),
            _ResumoLinha(label: 'Itens', value: '$itens'),
            _ResumoLinha(label: 'Subtotal', value: formatMoney(subtotal)),
            _ResumoLinha(
              label: 'Desconto',
              value: desconto == null ? '—' : formatMoney(desconto!),
            ),
            const Divider(height: 24),
            Text('Valor final', style: theme.textTheme.labelLarge),
            Text(
              total == null ? 'Revise os valores' : formatMoney(total!),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: const Color(0xFF2F6F63),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumoLinha extends StatelessWidget {
  const _ResumoLinha({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrcamentoItemDialog extends StatefulWidget {
  const _OrcamentoItemDialog({
    required this.state,
    required this.itemId,
    required this.tipoInicial,
    this.item,
  });

  final AppState state;
  final OrcamentoItem? item;
  final int itemId;
  final String tipoInicial;

  @override
  State<_OrcamentoItemDialog> createState() => _OrcamentoItemDialogState();
}

class _OrcamentoItemDialogState extends State<_OrcamentoItemDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late String _tipo;
  String? _origemId;
  int _revisaoSelecao = 0;
  bool _confirmandoTroca = false;
  late final TextEditingController _descricaoController;
  late final TextEditingController _quantidadeController;
  late final TextEditingController _unidadeController;
  late final TextEditingController _valorController;
  late final TextEditingController _detalhesController;

  AppState get _state => widget.state;

  @override
  void initState() {
    super.initState();

    final item = widget.item;
    _tipo = widget.tipoInicial;
    _origemId = item?.origemId;
    _descricaoController = TextEditingController(text: item?.descricao ?? '');
    _quantidadeController = TextEditingController(
      text: item == null ? '1' : quantidadeText(item.quantidade),
    );
    _unidadeController = TextEditingController(text: item?.unidade ?? 'metro');
    _valorController = TextEditingController(
      text: item == null ? '' : decimalText(item.valorUnitario),
    );
    _detalhesController = TextEditingController(
      text: item?.detalhesParaCliente ?? '',
    );

    if (item == null) {
      _escolherPrimeiraOrigem();
    }
  }

  @override
  void dispose() {
    _descricaoController.dispose();
    _quantidadeController.dispose();
    _unidadeController.dispose();
    _valorController.dispose();
    _detalhesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final produtos = _state.produtosAtivos
        .where((p) => _state.podeUsarCatalogo('produto'))
        .toList();
    final servicos = _state.servicosAtivos
        .where((s) => _state.podeUsarCatalogo('servico'))
        .toList();
    final original = widget.item;
    final manterOrigem =
        original != null &&
        original.tipo == _tipo &&
        original.origemId == _origemId;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      scrollable: true,
      title: Text(widget.item == null ? 'Adicionar item' : 'Editar item'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey(('tipo', _revisaoSelecao)),
                  initialValue: _tipo,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Tipo de item'),
                  items: [
                    DropdownMenuItem(
                      value: 'produto',
                      enabled:
                          _state.podeUsarCatalogo('produto') ||
                          _tipo == 'produto',
                      child: const Text('Produto do catálogo'),
                    ),
                    DropdownMenuItem(
                      value: 'servico',
                      enabled:
                          _state.podeUsarCatalogo('servico') ||
                          _tipo == 'servico',
                      child: const Text('Serviço recorrente'),
                    ),
                    const DropdownMenuItem(
                      value: 'manual',
                      child: Text('Item manual'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null || value == _tipo) return;
                    _trocarSelecao(() {
                      _tipo = value;
                      _origemId = null;
                      _descricaoController.clear();
                      _unidadeController.text = 'un';
                      _valorController.clear();
                      _escolherPrimeiraOrigem();
                    });
                  },
                ),
                if (_tipo == 'produto') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey(('produto', _revisaoSelecao)),
                    initialValue: _origemId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Produto',
                      suffixIcon: IconButton(
                        tooltip: 'Pesquisar produto',
                        icon: const Icon(Icons.search),
                        onPressed: produtos.isEmpty
                            ? null
                            : () async {
                                final valor = await escolherCadastro(
                                  context,
                                  titulo: 'Selecionar produto',
                                  opcoes: [
                                    for (final item in produtos)
                                      if (item.id != null)
                                        (
                                          id: item.id!,
                                          nome: item.nome,
                                          detalhe: [
                                            if (item.codigo != null)
                                              item.codigo!,
                                            item.categoria,
                                          ].join(' • '),
                                        ),
                                  ],
                                );
                                if (!mounted ||
                                    valor == null ||
                                    valor == _origemId ||
                                    !_state.podeUsarCatalogo('produto')) {
                                  return;
                                }
                                _trocarSelecao(() {
                                  _origemId = valor;
                                  _aplicarProduto(valor);
                                });
                              },
                      ),
                    ),
                    items: [
                      for (final produto in produtos)
                        DropdownMenuItem<String>(
                          value: produto.id,
                          child: Text(
                            '${produto.codigo ?? produto.nome} • ${produto.categoria}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (manterOrigem &&
                          _origemId != null &&
                          !produtos.any((produto) => produto.id == _origemId))
                        DropdownMenuItem(
                          value: _origemId,
                          child: const Text('Produto fora do catálogo ativo'),
                        ),
                    ],
                    validator: (value) {
                      if (value == null && !manterOrigem) {
                        return 'Selecione um produto.';
                      }
                      return null;
                    },
                    onChanged: (value) {
                      if (value == null || value == _origemId) return;
                      _trocarSelecao(() {
                        _origemId = value;
                        _aplicarProduto(value);
                      });
                    },
                  ),
                ],
                if (_tipo == 'servico') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey(('servico', _revisaoSelecao)),
                    initialValue: _origemId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Serviço',
                      suffixIcon: IconButton(
                        tooltip: 'Pesquisar serviço',
                        icon: const Icon(Icons.search),
                        onPressed: servicos.isEmpty
                            ? null
                            : () async {
                                final valor = await escolherCadastro(
                                  context,
                                  titulo: 'Selecionar serviço',
                                  opcoes: [
                                    for (final item in servicos)
                                      if (item.id != null)
                                        (
                                          id: item.id!,
                                          nome: item.nome,
                                          detalhe: item.unidade,
                                        ),
                                  ],
                                );
                                if (!mounted ||
                                    valor == null ||
                                    valor == _origemId ||
                                    !_state.podeUsarCatalogo('servico')) {
                                  return;
                                }
                                _trocarSelecao(() {
                                  _origemId = valor;
                                  _aplicarServico(valor);
                                });
                              },
                      ),
                    ),
                    items: [
                      for (final servico in servicos)
                        DropdownMenuItem<String>(
                          value: servico.id,
                          child: Text(
                            servico.nome,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (manterOrigem &&
                          _origemId != null &&
                          !servicos.any((servico) => servico.id == _origemId))
                        DropdownMenuItem(
                          value: _origemId,
                          child: const Text('Serviço fora do catálogo ativo'),
                        ),
                    ],
                    validator: (value) {
                      if (value == null && !manterOrigem) {
                        return 'Selecione um serviço.';
                      }
                      return null;
                    },
                    onChanged: (value) {
                      if (value == null || value == _origemId) return;
                      _trocarSelecao(() {
                        _origemId = value;
                        _aplicarServico(value);
                      });
                    },
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descricaoController,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Descrição do item',
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Informe a descrição.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Builder(
                  builder: (context) {
                    final campos = [
                      TextFormField(
                        controller: _quantidadeController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Quantidade',
                        ),
                        validator: (value) {
                          final quantidade = CalculoOrcamento.lerQuantidade(
                            value ?? '',
                          );
                          if (quantidade == null || quantidade <= 0) {
                            return CalculoOrcamento.mensagemQuantidade;
                          }
                          return null;
                        },
                      ),
                      TextFormField(
                        controller: _unidadeController,
                        decoration: const InputDecoration(labelText: 'Unidade'),
                        validator: (value) {
                          if ((value ?? '').trim().isEmpty) {
                            return 'Informe a unidade.';
                          }
                          return null;
                        },
                      ),
                      TextFormField(
                        controller: _valorController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Valor unitário',
                        ),
                        validator: (value) {
                          final valor = parseDecimalOrNull(value ?? '');
                          if (valor == null) {
                            return CalculoOrcamento.mensagemValor;
                          }
                          if (valor < 0) {
                            return 'Informe valor maior ou igual a zero.';
                          }
                          return null;
                        },
                      ),
                    ];
                    final largura = MediaQuery.sizeOf(context).width;
                    final larguraMinima =
                        480 +
                        18 * (MediaQuery.textScalerOf(context).scale(16) - 16);
                    return largura < larguraMinima
                        ? Column(spacing: 12, children: campos)
                        : Row(
                            spacing: 12,
                            children: [
                              for (final campo in campos)
                                Expanded(child: campo),
                            ],
                          );
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _detalhesController,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Detalhes para o cliente',
                    helperText: 'Este campo aparece no PDF.',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _aplicar,
          icon: const Icon(Icons.check),
          label: const Text('Aplicar'),
        ),
      ],
    );
  }

  void _escolherPrimeiraOrigem() {
    if (_tipo == 'produto' && _state.produtosAtivos.isNotEmpty) {
      _origemId = _state.produtosAtivos.first.id;
      _aplicarProduto(_origemId);
    } else if (_tipo == 'servico' && _state.servicosAtivos.isNotEmpty) {
      _origemId = _state.servicosAtivos.first.id;
      _aplicarServico(_origemId);
    } else {
      _origemId = null;
      if (_descricaoController.text.isEmpty) {
        _unidadeController.text = 'un';
      }
    }
  }

  void _aplicarProduto(String? id) {
    final produto = id == null ? null : _state.produtoPorId(id);
    if (produto == null) return;
    _descricaoController.text = [
      if (produto.codigo != null) produto.codigo,
      produto.nome,
    ].join(' - ');
    _unidadeController.text = produto.unidade;
    _valorController.text = decimalText(produto.valorBase);
  }

  void _aplicarServico(String? id) {
    final servico = id == null ? null : _state.servicoPorId(id);
    if (servico == null) return;
    _descricaoController.text = servico.nome;
    _unidadeController.text = servico.unidade;
    _valorController.text = decimalText(servico.valorBase);
  }

  Future<void> _trocarSelecao(VoidCallback aplicar) async {
    if (_confirmandoTroca || ModalRoute.of(context)?.isCurrent != true) return;
    var confirmado = true;
    if (_detalhesController.text.trim().isNotEmpty) {
      _confirmandoTroca = true;
      confirmado =
          await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: const Text('Descartar detalhes do item?'),
              content: const Text(
                'A troca limpa os detalhes destinados ao cliente.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('Manter item'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const Text('Trocar item'),
                ),
              ],
            ),
          ) ==
          true;
      if (!mounted) return;
      _confirmandoTroca = false;
    }
    setState(() {
      // O DropdownButtonFormField mantém internamente a escolha provisória.
      _revisaoSelecao++;
      if (!confirmado) return;
      _detalhesController.clear();
      aplicar();
    });
  }

  void _aplicar() {
    if (_confirmandoTroca || ModalRoute.of(context)?.isCurrent != true) return;
    if (!_state.podeUsarCatalogo(_tipo) &&
        (widget.item?.tipo != _tipo || widget.item?.origemId != _origemId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Catálogo indisponível. Recarregue ou escolha um item manual.',
          ),
        ),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final detalhes = _detalhesController.text.trim();
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(
      OrcamentoItem(
        id: widget.itemId,
        tipo: _tipo,
        origemId: _origemId,
        descricao: _descricaoController.text.trim(),
        quantidade: CalculoOrcamento.lerQuantidade(_quantidadeController.text)!,
        unidade: _unidadeController.text.trim(),
        valorUnitario: parseDecimalOrNull(_valorController.text)!,
        observacoes: widget.item?.observacoes,
        detalhesParaCliente: detalhes.isEmpty ? null : detalhes,
      ),
    );
  }
}

class _ItensSection extends StatelessWidget {
  const _ItensSection({
    required this.itens,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final List<OrcamentoItem> itens;
  final VoidCallback onAdd;
  final ValueChanged<OrcamentoItem> onEdit;
  final ValueChanged<OrcamentoItem> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Itens do orçamento',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar item'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (itens.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F4EF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE4DED4)),
                ),
                child: const Text('Nenhum item incluído.'),
              )
            else
              Column(
                children: itens.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDFCF9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFE4DED4)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE3EFEA),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _iconForTipo(item.tipo),
                              color: const Color(0xFF2F6F63),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.descricao,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${quantidadeText(item.quantidade)} ${item.unidade} × ${formatMoney(item.valorUnitario)}',
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  formatMoney(item.subtotal),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Wrap(
                                  spacing: 2,
                                  children: [
                                    IconButton(
                                      tooltip: 'Editar item',
                                      icon: const Icon(Icons.edit_outlined),
                                      onPressed: () => onEdit(item),
                                    ),
                                    IconButton(
                                      tooltip: 'Remover item',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => onDelete(item),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class _SemClientes extends StatelessWidget {
  const _SemClientes();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Cadastre um cliente antes de criar um orçamento.'),
        ),
      ),
    );
  }
}

IconData _iconForTipo(String tipo) {
  return switch (tipo) {
    'produto' => Icons.inventory_2_outlined,
    'servico' => Icons.handyman_outlined,
    _ => Icons.edit_note_outlined,
  };
}

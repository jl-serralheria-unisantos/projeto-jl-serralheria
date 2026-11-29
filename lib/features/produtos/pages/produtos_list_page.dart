import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../data/operacoes/criacoes_pendentes.dart';
import '../../../shared/dialogo_cadastro.dart';
import '../../../shared/busca_cadastros.dart';
import '../../../shared/estados_de_lista.dart';
import '../../../data/models/produto_model.dart';
import '../../../shared/calculo_orcamento.dart';
import '../../../shared/formatters.dart';

class ProdutosListPage extends StatefulWidget {
  const ProdutosListPage({super.key, this.categoriaInicial});

  final String? categoriaInicial;

  @override
  State<ProdutosListPage> createState() => _ProdutosListPageState();
}

class _ProdutosListPageState extends State<ProdutosListPage> {
  final TextEditingController _buscaController = TextEditingController();
  String _busca = '';
  late String _categoria = widget.categoriaInicial ?? 'Todas';
  late AppState _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppStateScope.read(context);
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) => _buildContent(context, _state),
    );
  }

  Widget _buildContent(BuildContext context, AppState state) {
    final categorias = ['Todas', ...state.categoriasProdutos];
    final carga = state.cargaDe(ColecaoDados.produtos);
    final termo = normalizarBusca(_busca);
    final produtos = state.produtos
        .where(
          (item) =>
              combinaBusca([
                item.nome,
                item.codigo ?? '',
                item.categoria,
              ], termo) &&
              (_categoria == 'Todas' || item.categoria == _categoria),
        )
        .toList(growable: false);
    final filtrando = termo.isNotEmpty || _categoria != 'Todas';
    void limparBusca() {
      _buscaController.clear();
      setState(() {
        _busca = '';
        _categoria = 'Todas';
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Produtos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: carga.podeGravar ? () => _abrirFormulario(context) : null,
        icon: const Icon(Icons.add_box_outlined),
        label: const Text('Novo produto'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AvisoColecao(state, ColecaoDados.produtos),
                  if (carga.temDados)
                    CampoBusca(
                      controller: _buscaController,
                      rotulo: 'Buscar código, nome ou categoria',
                      onChanged: (value) => setState(() => _busca = value),
                    ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: categorias.map((categoria) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            selected: _categoria == categoria,
                            label: Text(categoria),
                            onSelected: (_) =>
                                setState(() => _categoria = categoria),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: !carga.temDados
                        ? const SizedBox.shrink()
                        : produtos.isEmpty &&
                              filtrando &&
                              state.produtos.isNotEmpty
                        ? Center(
                            child: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Nenhum resultado para a busca.'),
                                  TextButton(
                                    onPressed: limparBusca,
                                    child: const Text('Limpar filtros'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : produtos.isEmpty
                        ? const _EmptyProdutos()
                        : ListView.separated(
                            padding: const EdgeInsets.only(bottom: 80),
                            itemCount: produtos.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final produto = produtos[index];
                              final habilitado =
                                  carga.podeGravar && produto.versaoEdicao >= 0;
                              return _ProdutoCard(
                                produto: produto,
                                onEdit: habilitado
                                    ? () => _abrirFormulario(context, produto)
                                    : null,
                                onDesativar: habilitado
                                    ? () => _confirmarDesativacao(
                                        context,
                                        produto,
                                      )
                                    : null,
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _abrirFormulario(
    BuildContext context, [
    Produto? produto,
  ]) async {
    final state = _state;
    final nomeController = TextEditingController(text: produto?.nome ?? '');
    final codigoController = TextEditingController(text: produto?.codigo ?? '');
    final categoriaController = TextEditingController(
      text: produto?.categoria ?? 'Avulso',
    );
    final unidadeController = TextEditingController(
      text: produto?.unidade ?? 'metro',
    );
    final valorController = TextEditingController(
      text: produto == null ? '' : decimalText(produto.valorBase),
    );
    final observacoesController = TextEditingController(
      text: produto?.observacoes ?? '',
    );
    var ativo = produto?.ativo ?? true;
    final tentativa = TentativaCriacao();
    try {
      await abrirDialogoCadastro(
        context: context,
        sessao: state,
        tipo: 'produto',
        id: produto?.id,
        titulo: produto == null ? 'Novo produto' : 'Editar produto',
        conteudo: StatefulBuilder(
          builder: (context, setDialogState) => ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: codigoController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Código',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: nomeController,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Nome'),
                          validator: (value) {
                            if ((value ?? '').trim().isEmpty) {
                              return 'Informe o nome.';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: codigoController,
                    builder: (context, valor, _) {
                      final codigo = normalizarBusca(valor.text);
                      return codigo.isNotEmpty &&
                              state.produtos.any(
                                (outro) =>
                                    (produto?.id == null ||
                                        outro.id != produto?.id) &&
                                    normalizarBusca(outro.codigo ?? '') ==
                                        codigo,
                              )
                          ? const Text(
                              'Este código já está em uso. Confira antes de salvar.',
                            )
                          : const SizedBox.shrink();
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: categoriaController,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Linha ou categoria',
                          ),
                          validator: (value) {
                            if ((value ?? '').trim().isEmpty) {
                              return 'Informe a categoria.';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: unidadeController,
                          decoration: const InputDecoration(
                            labelText: 'Unidade',
                          ),
                          validator: (value) {
                            if ((value ?? '').trim().isEmpty) {
                              return 'Informe a unidade.';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: valorController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Valor base',
                      helperText:
                          produto != null &&
                              !CalculoOrcamento.valorValido(produto.valorBase)
                          ? 'Revise o preço histórico antes de salvar.'
                          : null,
                    ),
                    validator: (value) {
                      final valor = parseDecimalOrNull(value ?? '');
                      if (valor == null || valor < 0) {
                        return CalculoOrcamento.mensagemValor;
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: observacoesController,
                    minLines: 3,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Observações internas',
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    value: ativo,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Produto ativo para orçamento'),
                    onChanged: (value) => setDialogState(() => ativo = value),
                  ),
                ],
              ),
            ),
          ),
        ),
        gravar: () async {
          if (!state.cargaDe(ColecaoDados.produtos).podeGravar) {
            throw StateError('Recarregue os dados antes de salvar.');
          }
          final valorBase = parseDecimalOrNull(valorController.text);
          if (valorBase == null) return;
          final novoProduto = Produto(
            id: produto?.id,
            versaoEdicao: produto?.versaoEdicao ?? 0,
            nome: nomeController.text.trim(),
            codigo: codigoController.text.trim().isEmpty
                ? null
                : codigoController.text.trim(),
            categoria: categoriaController.text.trim(),
            unidade: unidadeController.text.trim(),
            valorBase: valorBase,
            observacoes: observacoesController.text.trim(),
            ativo: ativo,
          );
          await state.salvarProduto(novoProduto, tentativa: tentativa);
        },
      );
    } finally {
      nomeController.dispose();
      codigoController.dispose();
      categoriaController.dispose();
      unidadeController.dispose();
      valorController.dispose();
      observacoesController.dispose();
    }
  }

  Future<void> _confirmarDesativacao(
    BuildContext context,
    Produto produto,
  ) async {
    final state = _state;
    final id = produto.id!;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Desativar produto'),
          content: Text(
            '${produto.nome} sairá das opções de novos itens. Os orçamentos existentes serão preservados.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Desativar'),
            ),
          ],
        );
      },
    );
    if (confirmado == true &&
        _state.cargaDe(ColecaoDados.produtos).podeGravar) {
      try {
        await state.desativarProduto(id, base: produto);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao desativar produto: $e')),
        );
      }
    }
  }
}

class _ProdutoCard extends StatelessWidget {
  const _ProdutoCard({
    required this.produto,
    required this.onEdit,
    required this.onDesativar,
  });

  final Produto produto;
  final VoidCallback? onEdit;
  final VoidCallback? onDesativar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3EFEA),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      produto.codigo ?? 'SEM CÓD.',
                      style: const TextStyle(
                        color: Color(0xFF235A50),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                PopupMenuButton<String>(
                  tooltip: 'Ações do produto',
                  enabled: onEdit != null,
                  onSelected: (value) {
                    if (value == 'edit') onEdit?.call();
                    if (value == 'disable') onDesativar?.call();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Editar'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'disable',
                      enabled: produto.ativo,
                      child: ListTile(
                        leading: Icon(Icons.archive_outlined),
                        title: Text('Desativar'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              produto.nome,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              produto.categoria,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  produto.ativo
                      ? Icons.check_circle_outline
                      : Icons.pause_circle_outline,
                  size: 18,
                  color: produto.ativo
                      ? const Color(0xFF2F6F63)
                      : Colors.orange,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [
                      produto.ativo ? 'Ativo' : 'Inativo',
                      produto.unidade,
                      if (produto.versaoEdicao < 0) 'A revisar',
                    ].join(' • '),
                  ),
                ),
                Flexible(
                  child: Text(
                    formatMoney(produto.valorBase),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyProdutos extends StatelessWidget {
  const _EmptyProdutos();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Nenhum produto encontrado.'),
        ),
      ),
    );
  }
}

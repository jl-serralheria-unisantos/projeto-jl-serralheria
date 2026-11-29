import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../data/operacoes/criacoes_pendentes.dart';
import '../../../shared/dialogo_cadastro.dart';
import '../../../shared/busca_cadastros.dart';
import '../../../shared/estados_de_lista.dart';
import '../../../data/models/servico_model.dart';
import '../../../shared/calculo_orcamento.dart';
import '../../../shared/formatters.dart';

class ServicosListPage extends StatefulWidget {
  const ServicosListPage({super.key});

  @override
  State<ServicosListPage> createState() => _ServicosListPageState();
}

class _ServicosListPageState extends State<ServicosListPage> {
  final TextEditingController _buscaController = TextEditingController();
  String _busca = '';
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
    final carga = state.cargaDe(ColecaoDados.servicos);
    final termo = normalizarBusca(_busca);
    final servicos = state.servicos
        .where((item) => combinaBusca([item.nome], termo))
        .toList(growable: false);
    final filtrando = termo.isNotEmpty;
    void limparBusca() {
      _buscaController.clear();
      setState(() {
        _busca = '';
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Serviços')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: carga.podeGravar ? () => _abrirFormulario(context) : null,
        icon: const Icon(Icons.add_task_outlined),
        label: const Text('Novo serviço'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AvisoColecao(state, ColecaoDados.servicos),
                  if (carga.temDados)
                    CampoBusca(
                      controller: _buscaController,
                      rotulo: 'Buscar serviço',
                      onChanged: (value) => setState(() => _busca = value),
                    ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: !carga.temDados
                        ? const SizedBox.shrink()
                        : servicos.isEmpty &&
                              filtrando &&
                              state.servicos.isNotEmpty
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
                        : servicos.isEmpty
                        ? const _EmptyServicos()
                        : ListView.separated(
                            itemCount: servicos.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final servico = servicos[index];
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    servico.ativo
                                        ? Icons.handyman_outlined
                                        : Icons.pause_circle_outline,
                                    color: servico.ativo
                                        ? const Color(0xFF8C4F24)
                                        : Colors.orange,
                                  ),
                                  title: Text(
                                    servico.nome,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    [
                                      servico.ativo ? 'Ativo' : 'Inativo',
                                      if (servico.versaoEdicao < 0)
                                        'Cadastro a revisar',
                                      servico.unidade,
                                      formatMoney(servico.valorBase),
                                      if ((servico.observacoes ?? '')
                                          .isNotEmpty)
                                        servico.observacoes!,
                                    ].join(' • '),
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    tooltip: 'Ações do serviço',
                                    enabled:
                                        carga.podeGravar &&
                                        servico.versaoEdicao >= 0,
                                    onSelected: (value) {
                                      if (value == 'edit') {
                                        _abrirFormulario(context, servico);
                                      }
                                      if (value == 'disable') {
                                        _confirmarDesativacao(context, servico);
                                      }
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
                                        enabled: servico.ativo,
                                        child: ListTile(
                                          leading: Icon(Icons.archive_outlined),
                                          title: Text('Desativar'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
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
    Servico? servico,
  ]) async {
    final state = _state;
    final nomeController = TextEditingController(text: servico?.nome ?? '');
    final unidadeController = TextEditingController(
      text: servico?.unidade ?? 'serviço',
    );
    final valorController = TextEditingController(
      text: servico == null ? '' : decimalText(servico.valorBase),
    );
    final observacoesController = TextEditingController(
      text: servico?.observacoes ?? '',
    );
    var ativo = servico?.ativo ?? true;
    final tentativa = TentativaCriacao();
    try {
      await abrirDialogoCadastro(
        context: context,
        sessao: state,
        tipo: 'serviço',
        id: servico?.id,
        titulo: servico == null ? 'Novo serviço' : 'Editar serviço',
        conteudo: StatefulBuilder(
          builder: (context, setDialogState) => ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: valorController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Valor base',
                            helperText:
                                servico != null &&
                                    !CalculoOrcamento.valorValido(
                                      servico.valorBase,
                                    )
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
                      ),
                    ],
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
                    title: const Text('Serviço ativo para orçamento'),
                    onChanged: (value) => setDialogState(() => ativo = value),
                  ),
                ],
              ),
            ),
          ),
        ),
        gravar: () async {
          if (!state.cargaDe(ColecaoDados.servicos).podeGravar) {
            throw StateError('Recarregue os dados antes de salvar.');
          }
          final valorBase = parseDecimalOrNull(valorController.text);
          if (valorBase == null) return;
          final novoServico = Servico(
            id: servico?.id,
            versaoEdicao: servico?.versaoEdicao ?? 0,
            nome: nomeController.text.trim(),
            unidade: unidadeController.text.trim(),
            valorBase: valorBase,
            observacoes: observacoesController.text.trim(),
            ativo: ativo,
          );
          await state.salvarServico(novoServico, tentativa: tentativa);
        },
      );
    } finally {
      nomeController.dispose();
      unidadeController.dispose();
      valorController.dispose();
      observacoesController.dispose();
    }
  }

  Future<void> _confirmarDesativacao(
    BuildContext context,
    Servico servico,
  ) async {
    final state = _state;
    final id = servico.id!;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Desativar serviço'),
          content: Text(
            '${servico.nome} sairá das opções de novos itens. Os orçamentos existentes serão preservados.',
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
        _state.cargaDe(ColecaoDados.servicos).podeGravar) {
      try {
        await state.desativarServico(id, base: servico);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao desativar serviço: $e')),
        );
      }
    }
  }
}

class _EmptyServicos extends StatelessWidget {
  const _EmptyServicos();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Nenhum serviço encontrado.'),
        ),
      ),
    );
  }
}

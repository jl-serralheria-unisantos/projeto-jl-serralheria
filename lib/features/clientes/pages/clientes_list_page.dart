import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../data/operacoes/criacoes_pendentes.dart';
import '../../../shared/dialogo_cadastro.dart';
import '../../../shared/busca_cadastros.dart';
import '../../../shared/estados_de_lista.dart';
import '../../../data/models/cliente_model.dart';

class ClientesListPage extends StatefulWidget {
  const ClientesListPage({super.key});

  @override
  State<ClientesListPage> createState() => _ClientesListPageState();
}

class _ClientesListPageState extends State<ClientesListPage> {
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
    final carga = state.cargaDe(ColecaoDados.clientes);
    final termo = normalizarBusca(_busca);
    final clientes = state.clientes
        .where((item) => combinaCliente(item, termo, incluirEndereco: true))
        .toList(growable: false);
    final filtrando = termo.isNotEmpty;
    void limparBusca() {
      _buscaController.clear();
      setState(() {
        _busca = '';
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Clientes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: carga.podeGravar ? () => _abrirFormulario(context) : null,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Novo cliente'),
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
                  AvisoColecao(state, ColecaoDados.clientes),
                  if (carga.temDados)
                    CampoBusca(
                      controller: _buscaController,
                      rotulo: 'Buscar nome ou telefone',
                      onChanged: (value) => setState(() => _busca = value),
                    ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: !carga.temDados
                        ? const SizedBox.shrink()
                        : clientes.isEmpty &&
                              filtrando &&
                              state.clientes.isNotEmpty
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
                        : clientes.isEmpty
                        ? _EmptyClientes(
                            onCreate: () => _abrirFormulario(context),
                          )
                        : ListView.separated(
                            itemCount: clientes.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final cliente = clientes[index];
                              final nome = cliente.nome.trim();
                              final inicial = nome.characters.isEmpty
                                  ? '?'
                                  : nome.characters.first.toUpperCase();
                              return Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFFE3EFEA),
                                    foregroundColor: const Color(0xFF2F6F63),
                                    child: Text(inicial),
                                  ),
                                  title: Text(
                                    cliente.nome,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    [
                                      cliente.arquivado ? 'Arquivado' : 'Ativo',
                                      if (cliente.versaoEdicao < 0)
                                        'Cadastro a revisar',
                                      cliente.telefone,
                                      if ((cliente.endereco ?? '').isNotEmpty)
                                        cliente.endereco!,
                                      if ((cliente.observacoes ?? '')
                                          .isNotEmpty)
                                        cliente.observacoes!,
                                    ].join(' • '),
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    tooltip: 'Ações do cliente',
                                    enabled:
                                        carga.podeGravar &&
                                        cliente.versaoEdicao >= 0,
                                    onSelected: (value) {
                                      if (value == 'edit') {
                                        _abrirFormulario(context, cliente);
                                      }
                                      if (value == 'archive') {
                                        _confirmarArquivamento(
                                          context,
                                          cliente,
                                        );
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: ListTile(
                                          leading: Icon(Icons.edit_outlined),
                                          title: Text('Editar'),
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'archive',
                                        child: ListTile(
                                          leading: Icon(
                                            cliente.arquivado
                                                ? Icons.unarchive_outlined
                                                : Icons.archive_outlined,
                                          ),
                                          title: Text(
                                            cliente.arquivado
                                                ? 'Reativar'
                                                : 'Arquivar',
                                          ),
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
    Cliente? cliente,
  ]) async {
    final state = _state;
    final nomeController = TextEditingController(text: cliente?.nome ?? '');
    final telefoneController = TextEditingController(
      text: cliente?.telefone ?? '',
    );
    final enderecoController = TextEditingController(
      text: cliente?.endereco ?? '',
    );
    final observacoesController = TextEditingController(
      text: cliente?.observacoes ?? '',
    );
    final tentativa = TentativaCriacao();
    try {
      await abrirDialogoCadastro(
        context: context,
        sessao: state,
        tipo: 'cliente',
        id: cliente?.id,
        titulo: cliente == null ? 'Novo cliente' : 'Editar cliente',
        conteudo: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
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
                TextFormField(
                  controller: telefoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Telefone'),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Informe o telefone.';
                    }
                    return null;
                  },
                ),
                ListenableBuilder(
                  listenable: Listenable.merge([
                    nomeController,
                    telefoneController,
                  ]),
                  builder: (context, _) =>
                      possuiClienteSemelhante(
                        state.clientes,
                        id: cliente?.id,
                        nome: nomeController.text,
                        telefone: telefoneController.text,
                      )
                      ? const Text(
                          'Possível cadastro semelhante. Confira o nome ou telefone antes de salvar.',
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: enderecoController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Endereço'),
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
              ],
            ),
          ),
        ),
        gravar: () async {
          if (!state.cargaDe(ColecaoDados.clientes).podeGravar) {
            throw StateError('Recarregue os dados antes de salvar.');
          }
          final novoCliente = Cliente(
            id: cliente?.id,
            versaoEdicao: cliente?.versaoEdicao ?? 0,
            nome: nomeController.text.trim(),
            telefone: telefoneController.text.trim(),
            endereco: enderecoController.text.trim(),
            observacoes: observacoesController.text.trim(),
            arquivado: cliente?.arquivado ?? false,
          );
          await state.salvarCliente(novoCliente, tentativa: tentativa);
        },
      );
    } finally {
      nomeController.dispose();
      telefoneController.dispose();
      enderecoController.dispose();
      observacoesController.dispose();
    }
  }

  Future<void> _confirmarArquivamento(
    BuildContext context,
    Cliente cliente,
  ) async {
    final state = _state;
    final arquivar = !cliente.arquivado;
    final acao = arquivar ? 'Arquivar' : 'Reativar';
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text('$acao cliente'),
          content: Text(
            arquivar
                ? '${cliente.nome} sairá das opções de novos orçamentos. Os orçamentos vinculados continuarão disponíveis.'
                : '${cliente.nome} voltará às opções de novos orçamentos.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(acao),
            ),
          ],
        );
      },
    );

    if (confirmado == true &&
        _state.cargaDe(ColecaoDados.clientes).podeGravar) {
      try {
        await state.definirArquivamentoCliente(
          cliente.id!,
          arquivar,
          base: cliente,
        );
      } catch (e) {
        if (!context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        messenger.showSnackBar(
          SnackBar(
            content: Text('Não foi possível alterar o arquivamento: $e'),
          ),
        );
      }
    }
  }
}

class _EmptyClientes extends StatelessWidget {
  const _EmptyClientes({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.groups_2_outlined, size: 44),
              const SizedBox(height: 12),
              const Text('Nenhum cliente encontrado.'),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add),
                label: const Text('Cadastrar cliente'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

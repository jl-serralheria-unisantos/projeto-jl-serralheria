import 'package:flutter/material.dart';

import 'app_state.dart';
import 'data/operacoes/criacoes_pendentes.dart';
import 'features/auth/owner_session.dart';
import 'features/clientes/pages/clientes_list_page.dart';
import 'features/orcamentos/pages/orcamento_form_page.dart';
import 'features/orcamentos/pages/orcamentos_list_page.dart';
import 'features/produtos/pages/produtos_list_page.dart';
import 'features/servicos/pages/servicos_list_page.dart';
import 'shared/formatters.dart';
import 'shared/estados_de_lista.dart';

class SerralheriaApp extends StatefulWidget {
  const SerralheriaApp({super.key, required this.onSignOut, this.criacoes});

  final Future<void> Function() onSignOut;
  final CriacoesPendentes? criacoes;

  @override
  State<SerralheriaApp> createState() => _SerralheriaAppState();
}

class _SerralheriaAppState extends State<SerralheriaApp> {
  late final AppState _state = AppState(criacoes: widget.criacoes);

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2F6F63);

    return AppStateScope(
      state: _state,
      child: MaterialApp(
        title: 'JL Serralheria',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: seed,
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: const Color(0xFFF7F4EF),
          useMaterial3: true,
          appBarTheme: const AppBarTheme(
            centerTitle: false,
            elevation: 0,
            backgroundColor: Color(0xFFF7F4EF),
            foregroundColor: Color(0xFF1D2B29),
          ),
          cardTheme: CardThemeData(
            elevation: 0,
            color: Colors.white,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Color(0xFFE4DED4)),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFD8D2C8)),
            ),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            ),
          ),
          floatingActionButtonTheme: const FloatingActionButtonThemeData(
            backgroundColor: Color(0xFFB56B1E),
            foregroundColor: Colors.white,
          ),
        ),
        home: HomePage(onSignOut: widget.onSignOut),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onSignOut});
  final Future<void> Function() onSignOut;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late AppState _state;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppStateScope.read(context);
  }

  void _abrirTela(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        final state = _state;
        final theme = Theme.of(context);
        final isCompact = MediaQuery.sizeOf(context).width < 560;
        final resumo = state.resumoEmPropostas;

        return Scaffold(
          appBar: AppBar(
            title: const Text('JL Serralheria'),
            actions: [
              SignOutButton(signOut: widget.onSignOut),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: isCompact
                    ? IconButton.filled(
                        tooltip: 'Novo orçamento',
                        onPressed: state.podeCriarOrcamento
                            ? () =>
                                  _abrirTela(context, const OrcamentoFormPage())
                            : null,
                        icon: const Icon(Icons.add),
                      )
                    : FilledButton.icon(
                        onPressed: state.podeCriarOrcamento
                            ? () =>
                                  _abrirTela(context, const OrcamentoFormPage())
                            : null,
                        icon: const Icon(Icons.add),
                        label: const Text('Novo orçamento'),
                      ),
              ),
            ],
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final horizontalPadding = isWide ? 32.0 : 16.0;
                final availableWidth =
                    constraints.maxWidth - (horizontalPadding * 2);
                final contentWidth = availableWidth > 1180
                    ? 1180.0
                    : availableWidth;
                final escala = MediaQuery.textScalerOf(context).scale(16) / 16;
                final colunas = contentWidth >= 1000 && escala < 1.5
                    ? 4
                    : contentWidth >= 550
                    ? 2
                    : 1;
                final larguraCartao =
                    (contentWidth - (colunas - 1) * 12) / colunas;
                String quantidade(ColecaoDados colecao, int total) =>
                    state.cargaDe(colecao).temDados ? '$total' : '—';
                return SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPadding,
                    vertical: 16,
                  ),
                  child: Center(
                    child: SizedBox(
                      width: contentWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _HeaderPanel(resumo: resumo),
                          for (final colecao in ColecaoDados.values)
                            AvisoColecao(state, colecao),
                          if (state.pendenciasCriacao.isNotEmpty ||
                              state.avisosPendencias.isNotEmpty ||
                              state.erroPendencias != null)
                            _PainelPendencias(state: state),
                          const SizedBox(height: 20),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children:
                                [
                                      _HomeActionCard(
                                        icon: Icons.groups_2_outlined,
                                        title: 'Clientes',
                                        value: quantidade(
                                          ColecaoDados.clientes,
                                          state.clientes.length,
                                        ),
                                        description:
                                            'Nome, telefone e observações',
                                        color: const Color(0xFF2F6F63),
                                        onTap: () => _abrirTela(
                                          context,
                                          const ClientesListPage(),
                                        ),
                                      ),
                                      _HomeActionCard(
                                        icon: Icons.inventory_2_outlined,
                                        title: 'Produtos',
                                        value: quantidade(
                                          ColecaoDados.produtos,
                                          state.produtos.length,
                                        ),
                                        description: 'Produtos cadastrados',
                                        color: const Color(0xFF6E5B32),
                                        onTap: () => _abrirTela(
                                          context,
                                          const ProdutosListPage(),
                                        ),
                                      ),
                                      _HomeActionCard(
                                        icon: Icons.handyman_outlined,
                                        title: 'Serviços',
                                        value: quantidade(
                                          ColecaoDados.servicos,
                                          state.servicos.length,
                                        ),
                                        description:
                                            'Mão de obra e recorrências',
                                        color: const Color(0xFF8C4F24),
                                        onTap: () => _abrirTela(
                                          context,
                                          const ServicosListPage(),
                                        ),
                                      ),
                                      _HomeActionCard(
                                        icon: Icons.request_quote_outlined,
                                        title: 'Orçamentos',
                                        value: quantidade(
                                          ColecaoDados.orcamentos,
                                          state.orcamentosVigentes.length,
                                        ),
                                        description:
                                            'Subtotal, desconto e total',
                                        color: const Color(0xFF3F5F88),
                                        onTap: () => _abrirTela(
                                          context,
                                          const OrcamentosListPage(),
                                        ),
                                      ),
                                    ]
                                    .map(
                                      (card) => SizedBox(
                                        width: larguraCartao,
                                        child: card,
                                      ),
                                    )
                                    .toList(),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Linhas do catálogo',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: state.categoriasProdutos.take(18).map((
                              categoria,
                            ) {
                              return ActionChip(
                                avatar: const Icon(
                                  Icons.category_outlined,
                                  size: 18,
                                ),
                                label: Text(categoria),
                                onPressed: () => _abrirTela(
                                  context,
                                  ProdutosListPage(categoriaInicial: categoria),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Últimos orçamentos',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (state.orcamentosVigentes.isEmpty &&
                              state.cargaDe(ColecaoDados.orcamentos).temDados)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Row(
                                  children: [
                                    const Icon(Icons.request_quote_outlined),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'Nenhum orçamento criado ainda.',
                                        style: theme.textTheme.bodyLarge,
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: state.podeCriarOrcamento
                                          ? () => _abrirTela(
                                              context,
                                              const OrcamentoFormPage(),
                                            )
                                          : null,
                                      icon: const Icon(Icons.add),
                                      label: const Text('Criar'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            Column(
                              children: state.orcamentosVigentes.take(3).map((
                                orcamento,
                              ) {
                                final cliente = orcamento.clienteSnapshot;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Card(
                                    child: ListTile(
                                      leading: const Icon(
                                        Icons.description_outlined,
                                      ),
                                      title: Text(
                                        _tituloOrcamento(
                                          cliente?.nome,
                                          orcamento.dataCriacao,
                                        ),
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${formatDate(orcamento.dataCriacao)} • Ref. ${_idCurto(orcamento.id, 6)}',
                                          ),
                                          Text(
                                            orcamento.historicoInconsistente ||
                                                    orcamento.valoresParaRevisar
                                                ? 'Dados a revisar'
                                                : formatMoney(
                                                    orcamento.valorFinal,
                                                  ),
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _PainelPendencias extends StatefulWidget {
  const _PainelPendencias({required this.state});
  final AppState state;

  @override
  State<_PainelPendencias> createState() => _PainelPendenciasState();
}

class _PainelPendenciasState extends State<_PainelPendencias> {
  String? _consultando;

  Future<void> _consultar(CriacaoPendente pendencia) async {
    if (_consultando != null) return;
    setState(() => _consultando = pendencia.id);
    try {
      final estado = await widget.state.consultarPendencia(pendencia);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(estado.rotulo)));
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível consultar a operação. $erro')),
      );
    } finally {
      if (mounted) setState(() => _consultando = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ListTile(title: Text('Gravações pendentes')),
          for (final aviso in widget.state.avisosPendencias)
            ListTile(
              title: Text('${aviso.tipo.rotulo} • ${_idCurto(aviso.id, 6)}'),
              subtitle: Text(aviso.estado.rotulo),
            ),
          if (widget.state.avisosPendencias.isNotEmpty)
            TextButton(
              onPressed: widget.state.dispensarAvisosPendencias,
              child: const Text('Dispensar avisos'),
            ),
          if (widget.state.erroPendencias case final erro?)
            ListTile(
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(erro),
                  TextButton(
                    onPressed: widget.state.verificarPendencias,
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          for (final pendencia in widget.state.pendenciasCriacao)
            ListTile(
              title: Text(
                '${pendencia.tipo.rotulo} • ${_idCurto(pendencia.id, 6)}',
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(pendencia.estado.rotulo),
                  TextButton(
                    onPressed: _consultando == null
                        ? () => _consultar(pendencia)
                        : null,
                    child: const Text('Consultar'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HeaderPanel extends StatelessWidget {
  const _HeaderPanel({required this.resumo});

  final ResumoPropostas resumo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1F3D38),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF17302C)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 16,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Painel',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF5E8),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  resumo.rotulo,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: const Color(0xFF5B3C1C),
                  ),
                ),
                Text(
                  resumo.valorFormatado,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: const Color(0xFF5B3C1C),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeActionCard extends StatelessWidget {
  const _HomeActionCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.description,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final String description;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, color: color),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      value,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _idCurto(String? id, int tamanho) {
  if (id == null || id.isEmpty) return '--';
  final limite = id.length < tamanho ? id.length : tamanho;
  return id.substring(0, limite).toUpperCase();
}

String _tituloOrcamento(String? clienteNome, DateTime? dataCriacao) {
  if (clienteNome != null) return 'Orçamento - $clienteNome';
  return 'Orçamento de ${formatDate(dataCriacao)}';
}

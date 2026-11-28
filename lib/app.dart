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
        home: ListenableBuilder(
          listenable: _state,
          builder: (context, _) {
            if (_state.carregando) {
              return _LoadingPage(onSignOut: widget.onSignOut);
            }
            if (_state.erroCarregamento != null) {
              return _ErrorPage(
                erro: _state.erroCarregamento!,
                onRetry: () => _state.carregarTudo(),
                onSignOut: widget.onSignOut,
              );
            }
            return HomePage(onSignOut: widget.onSignOut);
          },
        ),
      ),
    );
  }
}

class _LoadingPage extends StatelessWidget {
  const _LoadingPage({required this.onSignOut});
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: [SignOutButton(signOut: onSignOut)]),
      body: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Carregando dados...'),
          ],
        ),
      ),
    );
  }
}

class _ErrorPage extends StatelessWidget {
  const _ErrorPage({
    required this.erro,
    required this.onRetry,
    required this.onSignOut,
  });

  final String erro;
  final VoidCallback onRetry;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: [SignOutButton(signOut: onSignOut)]),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'Falha ao carregar os dados',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  erro,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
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
                        onPressed: () =>
                            _abrirTela(context, const OrcamentoFormPage()),
                        icon: const Icon(Icons.add),
                      )
                    : FilledButton.icon(
                        onPressed: () =>
                            _abrirTela(context, const OrcamentoFormPage()),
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
                final useFourColumnCards = contentWidth >= 1000;
                final double cardAspectRatio;
                if (useFourColumnCards) {
                  cardAspectRatio = 1.55;
                } else if (contentWidth < 520) {
                  cardAspectRatio = 0.95;
                } else {
                  cardAspectRatio = 1.6;
                }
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
                          if (state.pendenciasCriacao.isNotEmpty ||
                              state.avisosPendencias.isNotEmpty ||
                              state.erroPendencias != null)
                            _PainelPendencias(state: state),
                          const SizedBox(height: 20),
                          GridView.count(
                            crossAxisCount: useFourColumnCards ? 4 : 2,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            childAspectRatio: cardAspectRatio,
                            children: [
                              _HomeActionCard(
                                icon: Icons.groups_2_outlined,
                                title: 'Clientes',
                                value: '${state.clientes.length}',
                                description: 'Nome, telefone e observações',
                                color: const Color(0xFF2F6F63),
                                onTap: () => _abrirTela(
                                  context,
                                  const ClientesListPage(),
                                ),
                              ),
                              _HomeActionCard(
                                icon: Icons.inventory_2_outlined,
                                title: 'Produtos',
                                value: '${state.produtos.length}',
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
                                value: '${state.servicos.length}',
                                description: 'Mão de obra e recorrências',
                                color: const Color(0xFF8C4F24),
                                onTap: () => _abrirTela(
                                  context,
                                  const ServicosListPage(),
                                ),
                              ),
                              _HomeActionCard(
                                icon: Icons.request_quote_outlined,
                                title: 'Orçamentos',
                                value: '${state.orcamentosVigentes.length}',
                                description: 'Subtotal, desconto e total',
                                color: const Color(0xFF3F5F88),
                                onTap: () => _abrirTela(
                                  context,
                                  const OrcamentosListPage(),
                                ),
                              ),
                            ],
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
                          if (state.orcamentosVigentes.isEmpty)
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
                                      onPressed: () => _abrirTela(
                                        context,
                                        const OrcamentoFormPage(),
                                      ),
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
                                      subtitle: Text(
                                        '${cliente?.nome ?? 'Dados originais do cliente não registrados'} • '
                                        '${formatDate(orcamento.dataCriacao)} • '
                                        'Ref. ${_idCurto(orcamento.id, 6)}',
                                      ),
                                      trailing: Text(
                                        formatMoney(orcamento.valorFinal),
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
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
              title: Text('${aviso.tipo.rotulo} • ${aviso.id.substring(0, 6)}'),
              subtitle: Text(aviso.estado.rotulo),
            ),
          if (widget.state.avisosPendencias.isNotEmpty)
            TextButton(
              onPressed: widget.state.dispensarAvisosPendencias,
              child: const Text('Dispensar avisos'),
            ),
          if (widget.state.erroPendencias case final erro?)
            ListTile(
              subtitle: Text(erro),
              trailing: TextButton(
                onPressed: widget.state.verificarPendencias,
                child: const Text('Tentar novamente'),
              ),
            ),
          for (final pendencia in widget.state.pendenciasCriacao)
            ListTile(
              title: Text(
                '${pendencia.tipo.rotulo} • ${pendencia.id.substring(0, 6)}',
              ),
              subtitle: Text(pendencia.estado.rotulo),
              trailing: TextButton(
                onPressed: _consultando == null
                    ? () => _consultar(pendencia)
                    : null,
                child: const Text('Consultar'),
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
                  'Gestão de orçamentos da serralheria',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Clientes, produtos, serviços e orçamentos em um só lugar.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: const Color(0xFFDCE8E3),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  Text(
                    value,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                ],
              ),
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_jl_serralheria/app.dart';
import 'package:projeto_jl_serralheria/app_state.dart';
import 'package:projeto_jl_serralheria/data/models/cliente_model.dart';
import 'package:projeto_jl_serralheria/data/models/orcamento_model.dart';
import 'package:projeto_jl_serralheria/data/models/produto_model.dart';
import 'package:projeto_jl_serralheria/data/models/servico_model.dart';
import 'package:projeto_jl_serralheria/data/operacoes/criacoes_pendentes.dart';
import 'package:projeto_jl_serralheria/data/repositories/cliente_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/gravacoes_firestore.dart';
import 'package:projeto_jl_serralheria/data/repositories/orcamento_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/produto_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/servico_repository.dart';
import 'package:projeto_jl_serralheria/features/auth/owner_session.dart';
import 'package:projeto_jl_serralheria/features/clientes/pages/clientes_list_page.dart';
import 'package:projeto_jl_serralheria/features/orcamentos/pages/orcamento_detalhe_page.dart';
import 'package:projeto_jl_serralheria/features/orcamentos/pages/orcamento_form_page.dart';
import 'package:projeto_jl_serralheria/features/orcamentos/pages/orcamentos_list_page.dart';
import 'package:projeto_jl_serralheria/features/pdf/services/pdf_service.dart';
import 'package:projeto_jl_serralheria/features/produtos/pages/produtos_list_page.dart';
import 'package:projeto_jl_serralheria/features/servicos/pages/servicos_list_page.dart';
import 'package:projeto_jl_serralheria/shared/busca_cadastros.dart';

final _cliente = Cliente(
  id: 'c',
  nome: 'Álvaro da Conceição',
  telefone: '(11) 90000-1234',
);
final _proposta = Orcamento(
  id: 'o',
  clienteId: 'c',
  clienteSnapshot: ClienteSnapshot.deCadastro(_cliente),
  dataCriacao: DateTime(2026),
  desconto: 0,
  valorTotal: 165000.25,
  itens: [
    ItemOrcamentoEmbutido(
      tipo: 'manual',
      descricao: 'Portão de aço com pintura fosca',
      quantidade: 1,
      unidade: 'un',
      valorUnitario: 165000.25,
    ),
  ],
);

class _Clientes extends Fake implements ClienteRepository {
  bool indisponivel = false;
  int consultas = 0;
  @override
  Future<List<Cliente>> listarTodos() async {
    consultas++;
    if (indisponivel) throw StateError('Indisponível');
    return [
      _cliente,
      Cliente(
        id: 'a',
        nome: 'Cliente arquivado',
        telefone: '123',
        arquivado: true,
      ),
    ];
  }
}

class _Produtos extends Fake implements ProdutoRepository {
  int consultas = 0;
  @override
  Future<List<Produto>> listarTodos() async {
    consultas++;
    return [
      Produto(
        id: 'p',
        nome: 'Chapa galvanizada',
        categoria: 'Ação e acessórios',
        codigo: 'ABC-123',
        unidade: 'm',
        valorBase: 123000.45,
      ),
    ];
  }
}

class _Servicos extends Fake implements ServicoRepository {
  @override
  Future<List<Servico>> listarTodos() async => [
    Servico(
      id: 's',
      nome: 'Instalação',
      unidade: 'hora',
      valorBase: 120,
      ativo: false,
    ),
  ];
}

class _Orcamentos extends Fake implements OrcamentoRepository {
  bool indisponivel = false;
  List<Orcamento> dados = [_proposta];
  @override
  Future<List<Orcamento>> listarTodos() async {
    if (indisponivel) throw StateError('Indisponível');
    return dados;
  }

  @override
  Future<CriacaoConfirmada> inserir(
    Orcamento orcamento, {
    String? operacaoId,
  }) async {
    final id = operacaoId!;
    dados = [...dados, orcamento.copyWith(id: id, versaoEdicao: 1)];
    return CriacaoConfirmada(id);
  }
}

AppState _estado({
  _Clientes? clientes,
  _Produtos? produtos,
  _Orcamentos? orcamentos,
}) => AppState(
  clientesRepo: clientes ?? _Clientes(),
  produtosRepo: produtos ?? _Produtos(),
  servicosRepo: _Servicos(),
  orcamentosRepo: orcamentos ?? _Orcamentos(),
);

Widget _tela(AppState estado, Widget tela) => AppStateScope(
  state: estado,
  child: MaterialApp(home: tela),
);

void main() {
  test(
    'resumo reaproveita análise das cadeias em 1.500 propostas fictícias',
    () async {
      final registros = List.generate(
        1500,
        (i) => _proposta.copyWith(id: 'proposta-$i'),
      );
      final estado = _estado(orcamentos: _Orcamentos()..dados = registros);
      addTearDown(estado.dispose);
      await estado.carregarTudo();
      final inicial = Stopwatch()..start();
      final resumo = estado.resumoEmPropostas;
      inicial.stop();
      final repeticoes = Stopwatch()..start();
      for (var i = 0; i < 100; i++) {
        expect(identical(estado.resumoEmPropostas, resumo), isTrue);
      }
      repeticoes.stop();
      expect(resumo.conhecidos, registros.length);
      expect(
        resumo.centavos,
        _proposta.totalRegistradoCentavos! * BigInt.from(registros.length),
      );
      debugPrint(
        '1.500 propostas | resumo inicial ${inicial.elapsedMicroseconds} μs | 100 leituras ${repeticoes.elapsedMicroseconds} μs',
      );
    },
  );

  for (final (tela, acao, confirmar) in [
    (const ClientesListPage(), 'Novo cliente', 'Salvar'),
    (const ProdutosListPage(), 'Novo produto', 'Salvar'),
    (const ServicosListPage(), 'Novo serviço', 'Salvar'),
    (const OrcamentoFormPage(), 'Adicionar item', 'Aplicar'),
  ]) {
    testWidgets('$acao com fonte ampliada e teclado aberto', (tester) async {
      final estado = _estado();
      await estado.carregarTudo();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() {
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.view.resetViewInsets();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(_tela(estado, tela));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(acao));
      await tester.tap(find.text(acao));
      await tester.pumpAndSettle();
      final campos = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      await tester.ensureVisible(campos.first);
      await tester.tap(campos.first);
      tester.view.viewInsets = const FakeViewPadding(bottom: 310);
      await tester.pumpAndSettle();
      final editavel = find.descendant(
        of: campos.last,
        matching: find.byType(EditableText),
      );
      await Scrollable.ensureVisible(tester.element(editavel), alignment: 1);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        editavel.hitTestable(),
        findsOneWidget,
        reason:
            'campo: ${tester.getRect(editavel)}, diálogo: ${tester.getRect(find.byType(AlertDialog))}, botão: ${tester.getRect(find.text(confirmar))}',
      );
      expect(find.text(confirmar).hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      estado.dispose();
    });
  }

  test('busca normaliza acentos, caixa, espaços e telefone formatado', () {
    expect(normalizarBusca('  AÇÃO   PÉ '), 'acao pe');
    expect(
      combinaCliente(_cliente, normalizarBusca('alvaro conceicao')),
      isTrue,
    );
    expect(combinaCliente(_cliente, normalizarBusca('11900001234')), isTrue);
    expect(combinaCliente(_cliente, normalizarBusca('nome 1234')), isFalse);
    expect(
      possuiClienteSemelhante(
        [_cliente],
        nome: 'Outra pessoa',
        telefone: '11 90000.1234',
      ),
      isTrue,
    );
    expect(
      possuiClienteSemelhante(
        [_cliente],
        id: 'c',
        nome: _cliente.nome,
        telefone: _cliente.telefone,
      ),
      isFalse,
    );
  });

  test(
    'falha isolada permite consulta das demais coleções e recarga única',
    () async {
      final clientes = _Clientes()..indisponivel = true;
      final produtos = _Produtos();
      final orcamentos = _Orcamentos()..indisponivel = true;
      final estado = _estado(
        clientes: clientes,
        produtos: produtos,
        orcamentos: orcamentos,
      );
      addTearDown(estado.dispose);
      await estado.carregarTudo();
      expect(estado.cargaDe(ColecaoDados.produtos).temDados, isTrue);
      expect(estado.cargaDe(ColecaoDados.clientes).erro, isNotNull);
      expect(estado.podeCriarOrcamento, isFalse);
      expect(estado.resumoEmPropostas.rotulo, 'Total indisponível');
      final pedidosProdutos = produtos.consultas;
      final pedidosClientes = clientes.consultas;
      clientes.indisponivel = false;
      await Future.wait([
        estado.tentarColecao(ColecaoDados.clientes),
        estado.tentarColecao(ColecaoDados.clientes),
      ]);
      expect(clientes.consultas, pedidosClientes + 1);
      expect(produtos.consultas, pedidosProdutos);
      expect(estado.podeCriarOrcamento, isTrue);
      orcamentos.indisponivel = false;
      await estado.tentarColecao(ColecaoDados.orcamentos);
      final resumo = estado.resumoEmPropostas;
      expect(identical(resumo, estado.resumoEmPropostas), isTrue);
      orcamentos.indisponivel = true;
      await estado.tentarColecao(ColecaoDados.orcamentos);
      expect(estado.resumoEmPropostas.centavos, resumo.centavos);
      expect(estado.resumoEmPropostas.desatualizado, isTrue);
    },
  );

  test(
    'histórico inválido permanece consultável, fica fora do total e bloqueia PDF',
    () async {
      final dados = _proposta.toFirestore();
      final antigo = Orcamento.fromMap('antigo', {
        ...dados,
        'status': 'importado',
        'versao_edicao': 'inconsistente',
        'itens': [
          17,
          {..._proposta.itens.single.toMap(), 'tipo': 'importado'},
        ],
      });
      final estado = _estado(
        orcamentos: _Orcamentos()
          ..dados = [
            _proposta,
            antigo,
            Orcamento.fromMap('total-divergente', {
              ...dados,
              'valor_total': 100,
            }),
          ],
      );
      addTearDown(estado.dispose);
      await estado.carregarTudo();
      expect(antigo.status, 'importado');
      expect(antigo.itens.single.tipo, 'importado');
      expect(antigo.problemasHistoricos, hasLength(4));
      expect(antigo.podeExcluir, isFalse);
      expect(
        () => const PdfService().validarOrcamento(antigo),
        throwsA(isA<PdfOrcamentoException>()),
      );
      expect(estado.orcamentoPorId('antigo'), antigo);
      expect(
        estado.resumoEmPropostas.centavos,
        _proposta.totalRegistradoCentavos,
      );
      expect(estado.resumoEmPropostas.invalidos, contains(antigo));
      expect(
        estado.resumoEmPropostas.invalidos.map((o) => o.id),
        contains('total-divergente'),
      );
    },
  );

  for (final (nome, tela) in [
    ('painel', HomePage(onSignOut: () async {})),
    ('lista de orçamentos', const OrcamentosListPage()),
  ]) {
    testWidgets('total exige leitura completa em $nome', (tester) async {
      final orcamentos = _Orcamentos()..indisponivel = true;
      final estado = _estado(orcamentos: orcamentos);
      addTearDown(estado.dispose);
      await estado.carregarTudo();
      await tester.pumpWidget(_tela(estado, tela));
      await tester.pumpAndSettle();

      expect(estado.podeCriarOrcamento, isTrue);
      expect(find.text('Total indisponível'), findsOneWidget);
      final antesDeCriar = estado.resumoEmPropostas;
      final id = await estado.salvarOrcamento(
        clienteId: _cliente.id!,
        itens: const [
          OrcamentoItem(
            id: 1,
            tipo: 'manual',
            descricao: 'Instalação fictícia',
            quantidade: 2,
            unidade: 'un',
            valorUnitario: 25,
          ),
        ],
        desconto: 0,
        validadeDias: 7,
        observacoes: '',
      );
      await tester.pumpAndSettle();

      expect(estado.orcamentos.single.id, id);
      expect(estado.cargaDe(ColecaoDados.orcamentos).temDados, isFalse);
      final aposCriar = estado.resumoEmPropostas;
      expect(aposCriar, isNot(same(antesDeCriar)));
      expect(aposCriar.disponivel, isFalse);
      expect(aposCriar.valorFormatado, '—');
      expect(find.text('Total indisponível'), findsOneWidget);
      expect(find.text('Em propostas'), findsNothing);

      orcamentos.indisponivel = false;
      await estado.tentarColecao(ColecaoDados.orcamentos);
      await tester.pumpAndSettle();

      final completo = estado.resumoEmPropostas;
      expect(completo.disponivel, isTrue);
      expect(completo.centavos, BigInt.from(16505025));
      expect(completo.conhecidos, 2);
      expect(estado.resumoEmPropostas, same(completo));
      expect(find.text('Em propostas'), findsOneWidget);
      expect(find.text(completo.valorFormatado), findsWidgets);

      orcamentos.indisponivel = true;
      await estado.tentarColecao(ColecaoDados.orcamentos);
      await tester.pumpAndSettle();

      final desatualizado = estado.resumoEmPropostas;
      expect(desatualizado, isNot(same(completo)));
      expect(desatualizado.disponivel, isTrue);
      expect(desatualizado.desatualizado, isTrue);
      expect(desatualizado.centavos, completo.centavos);
      expect(find.text('Último total conhecido'), findsOneWidget);
      expect(find.text(completo.valorFormatado), findsWidgets);
      expect(find.text('Total indisponível'), findsNothing);
    });
  }

  testWidgets('coleção indisponível não exibe contagens vazias', (
    tester,
  ) async {
    final estado = _estado(orcamentos: _Orcamentos()..indisponivel = true);
    await estado.carregarTudo();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(_tela(estado, const OrcamentosListPage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Orçamentos indisponíveis'), findsOneWidget);
    expect(find.text('Total indisponível'), findsOneWidget);
    expect(find.text('Em aberto (0)'), findsNothing);
    expect(
      find.byTooltip('Recarregar orçamentos').hitTestable(),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    estado.dispose();
  });

  testWidgets(
    'formulário começa sem cliente e conserva a seleção em falha de recarga',
    (tester) async {
      final clientes = _Clientes();
      final estado = _estado(clientes: clientes);
      await estado.carregarTudo();
      await tester.pumpWidget(_tela(estado, const OrcamentoFormPage()));
      await tester.pumpAndSettle();
      expect(find.text('Selecione um cliente'), findsOneWidget);
      await tester.tap(find.byTooltip('Pesquisar cliente'));
      await tester.pumpAndSettle();
      expect(find.text('Cliente arquivado'), findsNothing);
      await tester.enterText(find.byType(TextField), '11900001234');
      await tester.pumpAndSettle();
      await tester.tap(find.text(_cliente.nome));
      await tester.pumpAndSettle();
      expect(find.textContaining(_cliente.telefone), findsOneWidget);
      clientes.indisponivel = true;
      await estado.tentarColecao(ColecaoDados.clientes);
      await tester.pumpAndSettle();
      expect(find.textContaining(_cliente.telefone), findsOneWidget);
      expect(find.textContaining('desatualizados'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      estado.dispose();
    },
  );

  testWidgets(
    'busca vazia oferece limpar e cadastro semelhante só exibe aviso',
    (tester) async {
      final estado = _estado();
      await estado.carregarTudo();
      await tester.pumpWidget(_tela(estado, const ClientesListPage()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'inexistente');
      await tester.pumpAndSettle();
      expect(find.text('Nenhum resultado para a busca.'), findsOneWidget);
      await tester.tap(find.text('Limpar filtros'));
      await tester.pumpAndSettle();
      expect(find.text(_cliente.nome), findsOneWidget);
      await tester.tap(find.text('Novo cliente'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Alvaro da Conceicao',
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Possível cadastro semelhante'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      estado.dispose();
    },
  );

  for (final largura in [320.0, 360.0, 390.0, 430.0, 1280.0]) {
    for (final escala in [1.0, 1.5, 2.0]) {
      testWidgets(
        'telas principais em ${largura.toInt()} px com escala $escala',
        (tester) async {
          final estado = _estado();
          await estado.carregarTudo();
          estado.avisosPendencias.add((
            tipo: TipoCriacao.orcamentos,
            id: 'ficticio',
            estado: EstadoCriacao.excluida,
          ));
          estado.pendenciasCriacao = const [
            (
              tipo: TipoCriacao.revisoes,
              id: 'revisao-ficticia',
              identidade: null,
              estado: EstadoCriacao.desconhecida,
            ),
          ];
          estado.erroPendencias = 'Falha de conexão ao consultar gravações.';
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(largura, 800);
          tester.platformDispatcher.textScaleFactorTestValue = escala;
          addTearDown(() {
            tester.platformDispatcher.clearTextScaleFactorTestValue();
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });
          final telas = [
            OwnerSession(
              ownerUid: 'demo',
              session: Stream.value(null),
              reloadOwner: () async {},
              signIn: (_, _) async {},
              signOut: () async {},
              authorizedApp: (_) => const SizedBox(),
            ),
            HomePage(onSignOut: () async {}),
            const ClientesListPage(),
            const ProdutosListPage(),
            const ServicosListPage(),
            const OrcamentosListPage(),
            const OrcamentoFormPage(),
            const OrcamentoFormPage(orcamentoId: 'o'),
            const OrcamentoDetalhePage(orcamentoId: 'o'),
          ];
          for (final tela in telas) {
            final erros = <FlutterErrorDetails>[];
            final handler = FlutterError.onError;
            FlutterError.onError = erros.add;
            try {
              await tester.pumpWidget(
                KeyedSubtree(key: ObjectKey(tela), child: _tela(estado, tela)),
              );
              await tester.pumpAndSettle();
            } finally {
              FlutterError.onError = handler;
            }
            expect(
              erros,
              isEmpty,
              reason:
                  '${tela.runtimeType}: ${erros.map((erro) => erro.toString()).join('\n')}',
            );
          }
          await tester.pumpWidget(const SizedBox());
          estado.dispose();
        },
      );
    }
  }
}

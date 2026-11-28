import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_jl_serralheria/app.dart';
import 'package:projeto_jl_serralheria/app_state.dart';
import 'package:projeto_jl_serralheria/data/models/cliente_model.dart';
import 'package:projeto_jl_serralheria/data/models/orcamento_model.dart';
import 'package:projeto_jl_serralheria/data/models/produto_model.dart';
import 'package:projeto_jl_serralheria/data/models/servico_model.dart';
import 'package:projeto_jl_serralheria/data/repositories/cliente_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/gravacoes_firestore.dart';
import 'package:projeto_jl_serralheria/data/repositories/orcamento_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/produto_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/servico_repository.dart';
import 'package:projeto_jl_serralheria/features/orcamentos/pages/orcamento_detalhe_page.dart';
import 'package:projeto_jl_serralheria/features/orcamentos/pages/orcamento_form_page.dart';
import 'package:projeto_jl_serralheria/features/pdf/services/pdf_service.dart';

Cliente _cliente({bool alterado = false}) => Cliente(
  id: 'cliente-teste',
  nome: alterado ? 'Nome atualizado' : 'Nome original',
  telefone: alterado ? '0002' : '0001',
  endereco: alterado ? 'Rua Nova, 2' : 'Rua Antiga, 1',
  observacoes: 'Nota privada do cadastro',
);

Produto _produto(double valor) => Produto(
  id: 'produto-teste',
  nome: 'Perfil de teste',
  categoria: 'Teste',
  unidade: 'm',
  valorBase: valor,
);

const _item = OrcamentoItem(
  id: -1,
  tipo: 'produto',
  origemId: 'produto-teste',
  descricao: 'Perfil de teste',
  quantidade: 1,
  unidade: 'm',
  valorUnitario: 100,
  observacoes: 'Nota privada do item',
  detalhesParaCliente: 'Acabamento aceito',
);

class _Clientes extends Fake implements ClienteRepository {
  final registros = {
    'cliente-teste': _cliente().toFirestore(),
    'outro': Cliente(nome: 'Outro cliente', telefone: '0003').toFirestore(),
  };

  @override
  Future<List<Cliente>> listarTodos() async => [
    for (final doc in registros.entries) Cliente.fromMap(doc.key, doc.value),
  ];

  @override
  Future<void> atualizar(Cliente cliente) async =>
      registros[cliente.id]!.addAll(cliente.toFirestore()..remove('arquivado'));

  @override
  Future<void> definirArquivamento(
    String id,
    bool arquivado, {
    int versao = 0,
  }) async => registros[id]!['arquivado'] = arquivado;
}

class _Produtos extends Fake implements ProdutoRepository {
  Produto registro = _produto(100);

  @override
  Future<List<Produto>> listarTodos() async => [registro];

  @override
  Future<void> atualizar(Produto produto) async => registro = produto;

  @override
  Future<void> desativar(String id, {int versao = 0}) async {
    registro = Produto.fromMap(id, {...registro.toFirestore(), 'ativo': false});
  }
}

class _Servicos extends Fake implements ServicoRepository {
  @override
  Future<List<Servico>> listarTodos() async => [];
}

class _Pdf extends PdfService {
  _Pdf(this.aoAbrir);

  final void Function(Orcamento) aoAbrir;

  @override
  Future<void> compartilharOrcamento({required Orcamento orcamento}) async =>
      aoAbrir(orcamento);

  @override
  Future<void> visualizarOrcamento({required Orcamento orcamento}) async =>
      aoAbrir(orcamento);
}

class _Orcamentos extends Fake implements OrcamentoRepository {
  final registros = <String, Map<String, dynamic>>{};
  int marcacoes = 0;
  int tentativasEmissao = 0;
  int recargas = 0;
  FirebaseException? erroEmissao;
  FirebaseException? erroRecarga;
  Completer<void>? emissaoPendente;

  @override
  Future<List<Orcamento>> listarTodos() async => [
    for (final doc in registros.entries) Orcamento.fromMap(doc.key, doc.value),
  ];

  @override
  Future<CriacaoConfirmada> inserir(
    Orcamento orcamento, {
    String? operacaoId,
  }) async {
    final id = operacaoId ?? 'orcamento-${registros.length + 1}';
    if (registros.containsKey(id)) {
      return CriacaoConfirmada(id, jaConcluida: true);
    }
    registros[id] = {...orcamento.toFirestore(), 'versao_edicao': 1};
    return CriacaoConfirmada(id);
  }

  @override
  Future<void> atualizar(Orcamento orcamento) async {
    final registro = registros[orcamento.id!]!;
    final atual = Orcamento.fromMap(orcamento.id!, registro);
    if (atual.versaoEdicao != orcamento.versaoEdicao) {
      throw const GravacaoRejeitada(MotivoGravacao.conflito);
    }
    if (atual.conteudoProtegido && atual.mesmaEdicao(orcamento)) return;
    registro.addAll({
      ...orcamento.toFirestore(preservarTotalOriginal: true),
      'versao_edicao': atual.versaoEdicao + 1,
    });
    if (orcamento.observacoesParaCliente.isEmpty) {
      registro.remove('observacoes_para_cliente');
    }
  }

  @override
  Future<ResultadoEmissao> registrarEmissao(
    Orcamento conferido,
    DateTime instante,
  ) async {
    tentativasEmissao++;
    await emissaoPendente?.future;
    if (erroEmissao case final erro?) throw erro;
    final id = conferido.id!;
    final atual = Orcamento.fromMap(id, registros[id]!);
    if (!conferido.mesmoConteudoComercial(atual)) {
      return const EmissaoDivergente();
    }
    if (atual.emitidoEm != null || !atual.vigente) {
      return EmissaoAutorizada(atual);
    }
    marcacoes++;
    final emitido = atual.copyWith(
      emitidoEm: instante,
      versaoEdicao: atual.versaoEdicao + 1,
    );
    registros[id]!.addAll({
      ...emitido.toFirestore(preservarTotalOriginal: true),
      'versao_edicao': emitido.versaoEdicao,
    });
    return EmissaoAutorizada(emitido);
  }

  @override
  Future<Orcamento?> buscarPorId(String id, {bool noServidor = false}) async {
    expect(noServidor, isTrue);
    recargas++;
    if (erroRecarga case final erro?) throw erro;
    final registro = registros[id];
    return registro == null ? null : Orcamento.fromMap(id, registro);
  }

  @override
  Future<CriacaoConfirmada> inserirRevisao(
    Orcamento anterior,
    Orcamento revisao, {
    String? operacaoId,
  }) async {
    final resultado = await inserir(revisao, operacaoId: operacaoId);
    if (!resultado.jaConcluida) {
      registros[anterior.id]!.addAll({
        'substituido_por_id': resultado.id,
        'versao_edicao': anterior.versaoEdicao + 1,
      });
    }
    return resultado;
  }
}

class _Banco {
  final clientes = _Clientes();
  final orcamentos = _Orcamentos();
  late final estado = AppState(
    clientesRepo: clientes,
    produtosRepo: _Produtos(),
    servicosRepo: _Servicos(),
    orcamentosRepo: orcamentos,
  );

  Future<String> criar() => estado.salvarOrcamento(
    clienteId: 'cliente-teste',
    itens: [_item],
    desconto: 0,
    validadeDias: 7,
    observacoes: 'Nota privada do orçamento',
  );

  Future<String> editar(
    String id, {
    double desconto = 0,
    bool atualizarContato = false,
  }) => estado.atualizarOrcamento(
    id: id,
    clienteId: 'cliente-teste',
    itens: [_item],
    desconto: desconto,
    validadeDias: 7,
    observacoes: 'Nota privada atualizada',
    atualizarDadosCliente: atualizarContato,
  );
}

Future<String> _pdf(Orcamento orcamento) async => latin1
    .decode(await const PdfService().gerarOrcamento(orcamento: orcamento))
    .replaceFirst(RegExp(r'/ID\s*\[\s*<[\da-fA-F]+>\s*<[\da-fA-F]+>\s*\]'), '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'divergência tem resultado próprio e a recarga lê a versão do servidor',
    () async {
      final banco = _Banco();
      final estado = banco.estado;
      await estado.carregarTudo();
      final id = await banco.criar();
      final conferido = estado.orcamentoPorId(id)!;
      final registro = banco.orcamentos.registros[id]!;
      registro['observacoes_para_cliente'] = 'Texto alterado';
      final antes = Map.of(registro);
      expect(
        await estado.registrarEmissaoOrcamento(conferido),
        isA<EmissaoDivergente>(),
      );
      expect(registro, antes);
      expect(estado.orcamentoPorId(id), same(conferido));
      await estado.recarregarOrcamentoParaEmissao(id);
      expect(
        estado.orcamentoPorId(id)!.observacoesParaCliente,
        'Texto alterado',
      );
      expect(banco.orcamentos.recargas, 1);
      expect(banco.orcamentos.marcacoes, 0);
    },
  );

  for (final (codigo, mensagem) in [
    ('unavailable', 'Conexão indisponível'),
    ('permission-denied', 'Acesso aos dados negado'),
  ]) {
    testWidgets('falha $codigo na transação bloqueia o PDF sem recarregar', (
      tester,
    ) async {
      final banco = _Banco();
      await banco.estado.carregarTudo();
      final id = await banco.criar();
      final recebidos = <Orcamento>[];
      banco.orcamentos.erroEmissao = FirebaseException(
        plugin: 'cloud_firestore',
        code: codigo,
      );
      await _abrirDetalhe(tester, banco, id, recebidos);
      await tester.tap(find.text('Compartilhar PDF'));
      await tester.pumpAndSettle();
      expect(recebidos, isEmpty);
      expect(banco.orcamentos.marcacoes, 0);
      expect(banco.orcamentos.recargas, 0);
      expect(find.textContaining(mensagem), findsOneWidget);
      expect(find.text('Recarregar orçamento'), findsNothing);
    });
  }

  testWidgets('falha na recarga exige nova consulta antes de liberar o PDF', (
    tester,
  ) async {
    final banco = _Banco();
    await banco.estado.carregarTudo();
    final id = await banco.criar();
    final recebidos = <Orcamento>[];
    final registro = banco.orcamentos.registros[id]!;
    registro['observacoes_para_cliente'] = 'Observação atual no servidor';
    banco.orcamentos.erroRecarga = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    await _abrirDetalhe(tester, banco, id, recebidos);
    await tester.tap(find.text('Compartilhar PDF'));
    await tester.pumpAndSettle();
    expect(recebidos, isEmpty);
    expect(registro['emitido_em'], isNull);
    expect(find.text('Observação atual no servidor'), findsNothing);
    expect(
      find.textContaining('Não foi possível recarregar os dados'),
      findsOneWidget,
    );
    final compartilhar = find.widgetWithText(
      OutlinedButton,
      'Compartilhar PDF',
    );
    final visualizar = find.widgetWithText(FilledButton, 'Visualizar PDF');
    expect(tester.widget<OutlinedButton>(compartilhar).onPressed, isNull);
    expect(tester.widget<FilledButton>(visualizar).onPressed, isNull);

    banco.orcamentos.erroRecarga = null;
    final recarregar = find.text('Recarregar orçamento');
    await tester.ensureVisible(recarregar);
    await tester.tap(recarregar);
    await tester.pumpAndSettle();
    expect(find.text('Observação atual no servidor'), findsOneWidget);
    expect(find.text('Recarregar orçamento'), findsNothing);
    expect(recebidos, isEmpty);
    expect(banco.orcamentos.recargas, 2);
    expect(banco.orcamentos.tentativasEmissao, 1);

    await tester.ensureVisible(compartilhar);
    await tester.tap(compartilhar);
    await tester.pumpAndSettle();
    expect(
      recebidos.single.observacoesParaCliente,
      'Observação atual no servidor',
    );
    expect(banco.orcamentos.marcacoes, 1);
  });

  testWidgets('visualizar e compartilhar não iniciam emissões simultâneas', (
    tester,
  ) async {
    final banco = _Banco();
    await banco.estado.carregarTudo();
    final id = await banco.criar();
    final recebidos = <Orcamento>[];
    final pendente = Completer<void>();
    banco.orcamentos.emissaoPendente = pendente;
    await _abrirDetalhe(tester, banco, id, recebidos);
    await tester.tap(find.text('Compartilhar PDF'));
    await tester.pump();
    final visualizar = find.widgetWithText(FilledButton, 'Visualizar PDF');
    expect(tester.widget<FilledButton>(visualizar).onPressed, isNull);
    expect(banco.orcamentos.tentativasEmissao, 1);
    pendente.complete();
    await tester.pumpAndSettle();
    expect(recebidos, hasLength(1));
  });

  for (final campo in [
    'descricao',
    'valor_unitario',
    'quantidade',
    'cliente_id',
    'cliente_snapshot',
    'observacoes_para_cliente',
  ]) {
    testWidgets('divergência em $campo bloqueia até nova confirmação', (
      tester,
    ) async {
      final banco = _Banco();
      final estado = banco.estado;
      await estado.carregarTudo();
      final id = await banco.criar();
      final conferido = estado.orcamentoPorId(id)!;
      final registro = banco.orcamentos.registros[id]!;
      final primeiro =
          (registro['itens'] as List).single as Map<String, dynamic>;
      switch (campo) {
        case 'descricao':
          primeiro[campo] = 'Descrição de outra sessão';
        case 'valor_unitario':
        case 'quantidade':
          primeiro[campo] = campo == 'quantidade' ? 2 : 200;
          registro['valor_total'] = 200;
        case 'cliente_id':
          registro[campo] = 'outro';
        case 'cliente_snapshot':
          registro[campo] = ClienteSnapshot.deCadastro(
            _cliente(alterado: true),
          ).toMap();
        case 'observacoes_para_cliente':
          registro[campo] = 'Observação pública conferida depois';
      }
      final recebido = <Orcamento>[];
      await tester.pumpWidget(
        AppStateScope(
          state: estado,
          child: MaterialApp(
            home: OrcamentoDetalhePage(
              orcamentoId: id,
              pdfService: _Pdf(recebido.add),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final botao = find.text('Compartilhar PDF');
      Future<void> compartilhar() async {
        await tester.ensureVisible(botao);
        await tester.tap(botao);
        await tester.pumpAndSettle();
      }

      await compartilhar();
      expect(recebido, isEmpty);
      expect(registro.containsKey('emitido_em'), isFalse);
      expect(find.textContaining('O orçamento mudou'), findsOneWidget);
      final atualizado = estado.orcamentoPorId(id)!;
      expect(conferido.mesmoConteudoComercial(atualizado), isFalse);
      expect(
        atualizado.mesmoConteudoComercial(Orcamento.fromMap(id, registro)),
        isTrue,
      );

      await compartilhar();
      expect(recebido.single.mesmoConteudoComercial(atualizado), isTrue);
      expect(banco.orcamentos.marcacoes, 1);
      await compartilhar();
      expect(recebido.length, 2);
      expect(recebido.last.emitidoEm, recebido.first.emitidoEm);
      expect(banco.orcamentos.marcacoes, 1);
      expect(banco.orcamentos.registros, hasLength(1));
    });
  }

  test(
    'comparação comercial abrange datas, validade, descontos, total e detalhes',
    () async {
      final banco = _Banco();
      await banco.estado.carregarTudo();
      final id = await banco.criar();
      final original = banco.estado.orcamentoPorId(id)!;
      final variacoes = [
        original.copyWith(dataCriacao: DateTime(2025)),
        original.copyWith(validadeDias: 20),
        original.copyWith(desconto: 5),
        original.copyWith(valorTotal: 400),
        original.copyWith(
          itens: [
            ItemOrcamentoEmbutido.fromMap({
              ...original.itens.single.toMap(),
              'detalhes_para_cliente': 'Outro detalhe',
            }),
          ],
        ),
      ];
      expect(
        variacoes.map(original.mesmoConteudoComercial),
        everyElement(isFalse),
      );
      expect(
        original.mesmoConteudoComercial(
          original.copyWith(
            status: 'aprovado',
            observacoes: 'Apenas interna',
            emitidoEm: DateTime(2025),
          ),
        ),
        isTrue,
      );
    },
  );

  testWidgets('o painel deixa o total parcial no caso da auditoria', (
    tester,
  ) async {
    final banco = _Banco();
    _gravarCadeias(banco);
    final estado = banco.estado;
    await estado.carregarTudo();
    expect(estado.resumoEmPropostas.centavos, BigInt.from(13000));
    expect(
      estado.orcamentosVigentes.map((o) => o.id),
      unorderedEquals(['a3', 'b2', 'legado']),
    );
    banco.orcamentos.registros['a2']!.remove('substituido_por_id');
    await estado.carregarTudo();

    expect(estado.resumoEmPropostas.centavos, BigInt.from(5000));
    expect(estado.resumoEmPropostas.invalidos, hasLength(1));
    expect(
      estado.orcamentosNaLista.map((o) => o.id),
      containsAll(['a1', 'a2', 'a3']),
    );
    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      AppStateScope(
        state: estado,
        child: MaterialApp(home: HomePage(onSignOut: () async {})),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Total parcial • a revisar: 1'), findsOneWidget);
    expect(find.text(r'R$ 50,00'), findsWidgets);
    expect(find.text(r'R$ 220,00'), findsNothing);
  });

  for (final problema in [
    'ausente',
    'duplicada',
    'ciclo',
    'salto',
    'inválida',
  ]) {
    test(
      'cadeia com revisão $problema fica fora do total confirmado',
      () async {
        final banco = _Banco();
        _gravarCadeias(banco);
        final registros = banco.orcamentos.registros;
        switch (problema) {
          case 'ausente':
            registros.remove('a2');
          case 'duplicada':
            registros['a2-duplicada'] = Map.of(registros['a2']!);
          case 'ciclo':
            registros['a1']!['revisao_anterior_id'] = 'a3';
            registros['a3']!['substituido_por_id'] = 'a1';
          case 'salto':
            registros['a3']!['revisao'] = 5;
          case 'inválida':
            registros['a1']!['revisao'] = '1';
        }
        await banco.estado.carregarTudo();
        final resumo = banco.estado.resumoEmPropostas;
        expect(resumo.centavos, BigInt.from(5000));
        expect(resumo.conhecidos, 1);
        expect(resumo.invalidos, hasLength(1));
      },
    );
  }

  test(
    'snapshot público e PDF emitido resistem a alterações no cadastro',
    () async {
      final banco = _Banco();
      final estado = banco.estado;
      await estado.carregarTudo();
      final id = await banco.criar();
      final gravado = banco.orcamentos.registros[id]!;
      expect(gravado['cliente_snapshot'], {
        'nome': 'Nome original',
        'telefone': '0001',
        'endereco': 'Rua Antiga, 1',
      });
      final emitido = await _emitir(estado, id);
      final antes = await _pdf(emitido);
      expect(emitido.status, 'em_aberto');
      expect(emitido.emitidoEm, isNotNull);

      await estado.salvarCliente(_cliente(alterado: true));
      await estado.salvarProduto(_produto(300));
      await estado.carregarTudo();
      final persistido = estado.orcamentoPorId(id)!;
      expect(estado.produtoPorId('produto-teste')!.valorBase, 300);
      expect(persistido.itens.single.valorUnitario, 100);
      expect(persistido.valorFinal, 100);
      expect(await _pdf(persistido), antes);
      expect(
        await _pdf(
          persistido.copyWith(
            observacoes: 'Outra nota interna',
            itens: [
              ItemOrcamentoEmbutido(
                tipo: 'produto',
                descricao: _item.descricao,
                quantidade: 1,
                unidade: 'm',
                valorUnitario: 100,
                detalhesParaCliente: _item.detalhesParaCliente,
              ),
            ],
          ),
        ),
        antes,
      );
    },
  );

  test('rascunho mantém ID e emissão em aberto exige nova revisão', () async {
    final banco = _Banco();
    final estado = banco.estado;
    await estado.carregarTudo();
    final id = await banco.criar();
    expect(await banco.editar(id, desconto: 10), id);
    final emitido = await _emitir(estado, id);
    final antes = await _pdf(emitido);
    final dadosOriginais = Map.of(banco.orcamentos.registros[id]!);

    await estado.salvarCliente(_cliente(alterado: true));
    final novaId = await banco.editar(id, desconto: 20, atualizarContato: true);
    await estado.carregarTudo();
    final antiga = estado.orcamentoPorId(id)!;
    final nova = estado.orcamentoPorId(novaId)!;
    expect(novaId, isNot(id));
    expect(nova.revisao, 2);
    expect(nova.revisaoAnteriorId, id);
    expect(nova.status, 'em_aberto');
    expect(nova.emitidoEm, isNull);
    expect(nova.clienteSnapshot!.nome, 'Nome atualizado');
    expect(nova.clienteSnapshot!.telefone, '0002');
    expect(nova.clienteSnapshot!.endereco, 'Rua Nova, 2');
    expect(nova.dataCriacao!.isBefore(antiga.dataCriacao!), isFalse);
    expect(antiga.substituidoPorId, novaId);
    expect(antiga.valorFinal, 90);
    expect(antiga.podeExcluir, isFalse);
    expect(nova.podeExcluir, isFalse);
    expect(estado.orcamentosVigentes.single.id, novaId);
    expect(estado.resumoEmPropostas.centavos, BigInt.from(8000));
    expect(estado.resumoEmPropostas.conhecidos, 1);
    expect(await _pdf(antiga), antes);
    expect(await _pdf(nova), isNot(antes));
    expect(banco.orcamentos.registros[id], {
      ...dadosOriginais,
      'substituido_por_id': novaId,
      'versao_edicao': antiga.versaoEdicao,
    });
  });

  testWidgets('AppState atualizado não troca a base de um formulário aberto', (
    tester,
  ) async {
    final banco = _Banco();
    final estado = banco.estado;
    await estado.carregarTudo();
    final id = await banco.criar();
    await tester.binding.setSurfaceSize(const Size(1200, 1150));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      AppStateScope(
        state: estado,
        child: MaterialApp(home: OrcamentoFormPage(orcamentoId: id)),
      ),
    );
    await tester.pumpAndSettle();
    final notas = find.widgetWithText(
      TextFormField,
      'Nota privada do orçamento',
    );
    expect(notas, findsOneWidget);
    await tester.enterText(notas, 'Texto preservado no formulário');
    await banco.editar(id);
    await tester.pumpAndSettle();
    final salvar = find.text('Salvar alterações');
    await tester.ensureVisible(salvar);
    await tester.tap(salvar);
    await tester.pumpAndSettle();
    expect(find.text('Recarregar para conferência'), findsOneWidget);
    expect(find.text('Texto preservado no formulário'), findsOneWidget);
    expect(estado.orcamentoPorId(id)!.observacoes, 'Nota privada atualizada');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Recarregar para conferência'));
    await tester.tap(find.text('Recarregar para conferência'));
    await tester.pumpAndSettle();
    expect(find.text('Confira os dados do servidor'), findsOneWidget);
    await tester.tap(find.text('Usar dados conferidos'));
    await tester.pumpAndSettle();
    expect(find.text('Texto preservado no formulário'), findsOneWidget);
    expect(estado.orcamentoPorId(id)!.observacoes, 'Nota privada atualizada');
  });

  test(
    'salvar versão protegida sem alteração mantém a revisão e versão',
    () async {
      final banco = _Banco();
      final estado = banco.estado;
      await estado.carregarTudo();
      final id = await banco.criar();
      await estado.registrarEmissaoOrcamento(estado.orcamentoPorId(id)!);
      final anterior = estado.orcamentoPorId(id)!;
      final salvo = await estado.atualizarOrcamento(
        id: id,
        clienteId: anterior.clienteId,
        itens: [_item],
        desconto: anterior.desconto,
        validadeDias: anterior.validadeDias,
        observacoes: anterior.observacoes,
        base: anterior,
      );
      expect(salvo, id);
      expect(banco.orcamentos.registros, hasLength(1));
      expect(
        banco.orcamentos.registros[id]!['versao_edicao'],
        anterior.versaoEdicao,
      );
    },
  );

  testWidgets('histórico de cliente arquivado abre a revisão anterior', (
    tester,
  ) async {
    final banco = _Banco();
    final estado = banco.estado;
    await estado.carregarTudo();
    final id = await banco.criar();
    await estado.registrarEmissaoOrcamento(estado.orcamentoPorId(id)!);
    final novaId = await banco.editar(id, desconto: 20);
    await estado.definirArquivamentoCliente('cliente-teste', true);
    await estado.carregarTudo();
    expect(estado.clientePorId('cliente-teste')!.arquivado, isTrue);
    expect(estado.orcamentoPorId(id)!.clienteSnapshot!.nome, 'Nome original');

    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      AppStateScope(
        state: estado,
        child: MaterialApp(home: OrcamentoDetalhePage(orcamentoId: novaId)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver revisão anterior'));
    await tester.pumpAndSettle();
    expect(find.text('Revisão 1 · Substituída'), findsOneWidget);
    expect(find.text('Cadastro do cliente arquivado'), findsOneWidget);
    expect(find.text('Nome original'), findsOneWidget);
    expect(find.byTooltip('Excluir orçamento'), findsNothing);
  });

  testWidgets('arquivado não pode ser selecionado para proposta nova', (
    tester,
  ) async {
    final banco = _Banco();
    final estado = banco.estado;
    await estado.carregarTudo();
    await estado.definirArquivamentoCliente('cliente-teste', true);
    await expectLater(banco.criar(), throwsStateError);
    await tester.pumpWidget(
      AppStateScope(
        state: estado,
        child: const MaterialApp(home: OrcamentoFormPage()),
      ),
    );
    await tester.pumpAndSettle();
    final clientes = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Cliente',
    );
    final selecionaveis = tester
        .widget<DropdownButton<String>>(
          find.descendant(
            of: clientes,
            matching: find.byType(DropdownButton<String>),
          ),
        )
        .items!;
    expect(selecionaveis.map((item) => item.value), ['outro']);
    expect(banco.orcamentos.registros, isEmpty);
  });

  for (final acao in ['Visualizar PDF', 'Compartilhar PDF']) {
    testWidgets('$acao em aberto grava a emissão antes de abrir o sistema', (
      tester,
    ) async {
      final banco = _Banco();
      final estado = banco.estado;
      await estado.carregarTudo();
      final id = await banco.criar();
      bool? gravadoAntesDaAcao;
      final pdf = _Pdf((versao) {
        gravadoAntesDaAcao =
            versao.id == id &&
            versao.emitidoEm != null &&
            banco.orcamentos.registros[id]!['emitido_em'] != null;
      });
      await tester.pumpWidget(
        AppStateScope(
          state: estado,
          child: MaterialApp(
            home: OrcamentoDetalhePage(orcamentoId: id, pdfService: pdf),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final botao = find.text(acao);
      await tester.ensureVisible(botao);
      await tester.tap(botao);
      await tester.pumpAndSettle();
      expect(gravadoAntesDaAcao, isTrue);
      expect(estado.orcamentoPorId(id)!.status, 'em_aberto');
      expect(find.byTooltip('Criar revisão'), findsOneWidget);
    });
  }

  test(
    'legado em aberto permanece protegido e sem contato atribuído',
    () async {
      final banco = _Banco();
      final antigo = <String, dynamic>{
        'cliente_id': 'cliente-teste',
        'data_criacao': DateTime(2024),
        'valor_total': '100,00',
        'itens': [
          {'tipo': 'produto', 'quantidade': 1, 'valor_unitario': 100},
        ],
      };
      banco.orcamentos.registros['legado'] = antigo;
      final estado = banco.estado;
      await estado.carregarTudo();
      final legado = estado.orcamentoPorId('legado')!;
      expect(legado.clienteSnapshot, isNull);
      expect(legado.emitidoEm, isNull);
      expect(legado.revisao, 1);
      expect(legado.conteudoProtegido, isTrue);
      expect(Cliente.fromMap('legado', {}).arquivado, isFalse);
      final antes = await _pdf(legado);
      await estado.salvarCliente(_cliente(alterado: true));
      final nova = estado.orcamentoPorId(await banco.editar('legado'))!;
      expect(nova.clienteSnapshot!.nome, 'Nome atualizado');
      expect(await _pdf(estado.orcamentoPorId('legado')!), antes);
      expect(antigo['valor_total'], '100,00');
      expect(antigo, isNot(contains('cliente_snapshot')));
    },
  );
}

Future<Orcamento> _emitir(AppState estado, String id) async {
  final resultado = await estado.registrarEmissaoOrcamento(
    estado.orcamentoPorId(id)!,
  );
  return (resultado as EmissaoAutorizada).orcamento;
}

Future<void> _abrirDetalhe(
  WidgetTester tester,
  _Banco banco,
  String id,
  List<Orcamento> recebidos,
) async {
  await tester.binding.setSurfaceSize(const Size(1200, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    AppStateScope(
      state: banco.estado,
      child: MaterialApp(
        home: OrcamentoDetalhePage(
          orcamentoId: id,
          pdfService: _Pdf(recebidos.add),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _gravarCadeias(_Banco banco) {
  Map<String, dynamic> versao(
    int total,
    int numero, {
    String? anterior,
    String? proxima,
    String status = 'em_aberto',
  }) => {
    'data_criacao': DateTime(2025),
    'valor_total': total,
    'status': status,
    if (numero > 1) 'revisao': numero,
    'revisao_anterior_id': ?anterior,
    'substituido_por_id': ?proxima,
  };

  banco.orcamentos.registros.addAll({
    'a1': versao(100, 1, proxima: 'a2'),
    'a2': versao(90, 2, anterior: 'a1', proxima: 'a3'),
    'a3': versao(80, 3, anterior: 'a2'),
    'b1': versao(90, 1, proxima: 'b2'),
    'b2': versao(70, 2, anterior: 'b1', status: 'recusado'),
    'legado': {'valor_total': '50,00'},
  });
}

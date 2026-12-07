import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:projeto_jl_serralheria/data/models/cliente_model.dart';
import 'package:projeto_jl_serralheria/data/models/orcamento_model.dart';
import 'package:projeto_jl_serralheria/data/models/produto_model.dart';
import 'package:projeto_jl_serralheria/data/models/servico_model.dart';
import 'package:projeto_jl_serralheria/data/operacoes/armazenamento_criacoes.dart';
import 'package:projeto_jl_serralheria/data/operacoes/criacoes_pendentes.dart';
import 'package:projeto_jl_serralheria/data/repositories/cliente_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/gravacoes_firestore.dart';
import 'package:projeto_jl_serralheria/data/repositories/orcamento_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/produto_repository.dart';
import 'package:projeto_jl_serralheria/data/repositories/servico_repository.dart';
import 'package:web/web.dart' as web;

const options = FirebaseOptions(
  apiKey: 'demo',
  appId: '1:123456:web:demo',
  messagingSenderId: '123456',
  projectId: 'demo-jl-serralheria',
  authDomain: 'demo-jl-serralheria.firebaseapp.com',
);
const local = '127.0.0.1';
const email = 'revisao-web@example.test';
const senha = 'senha-ficticia-web';
const servidor = GetOptions(source: Source.server);
final resultados = <String>[];

void conferir(bool verdade, String teste) {
  if (!verdade) throw StateError(teste);
  resultados.add(teste);
}

Future<bool> rejeitada(
  Future<dynamic> operacao,
  MotivoGravacao esperado,
) async {
  try {
    await operacao;
    return false;
  } on GravacaoRejeitada catch (e) {
    return e.motivo == esperado;
  }
}

Future<FirebaseFirestore> conectar(FirebaseApp app) async {
  final auth = FirebaseAuth.instanceFor(app: app);
  await auth.useAuthEmulator(local, 9099);
  await auth.setPersistence(Persistence.NONE);
  final firestore = FirebaseFirestore.instanceFor(app: app)
    ..useFirestoreEmulator(local, 8080);
  await auth.signInWithEmailAndPassword(email: email, password: senha);
  return firestore;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  try {
    if (Uri.base.queryParameters['aba'] == 'consulta') {
      await consultarOutraAba();
    } else {
      await validar();
    }
    web.document.documentElement!.setAttribute(
      'data-resultado',
      resultados.join('\n'),
    );
  } catch (erro, pilha) {
    if (Uri.base.queryParameters['aba'] == 'consulta') {
      web.window.localStorage.setItem(_faseAbas, 'erro: $erro');
    }
    web.document.documentElement!.setAttribute(
      'data-erro',
      '$erro\n$pilha\n${resultados.join('\n')}',
    );
  }
}

Future<void> validar() async {
  final firestore = await conectar(
    await Firebase.initializeApp(options: options),
  );
  final clientes = ClienteRepository();
  final produtos = ProdutoRepository();
  final servicos = ServicoRepository();
  final orcamentos = OrcamentoRepository();
  final cliente = Cliente(nome: 'Cliente fictício Web', telefone: '1234');
  final produto = Produto(
    nome: 'Produto fictício',
    categoria: 'Teste',
    unidade: 'un',
    valorBase: 10,
  );
  final servico = Servico(
    nome: 'Serviço fictício',
    observacoes: 'Teste',
    unidade: 'un',
    valorBase: 10,
  );
  final contato = ClienteSnapshot.deCadastro(cliente);
  Orcamento proposta({
    String clienteId = 'clienteWeb',
    ClienteSnapshot? snapshot,
    int revisao = 1,
    String? anterior,
  }) => Orcamento(
    clienteId: clienteId,
    clienteSnapshot: snapshot ?? contato,
    dataCriacao: DateTime(2026, 3, 4),
    desconto: 0,
    valorTotal: 10,
    revisao: revisao,
    revisaoAnteriorId: anterior,
    itens: [
      ItemOrcamentoEmbutido(
        tipo: 'manual',
        descricao: 'Item de teste',
        quantidade: 1,
        unidade: 'un',
        valorUnitario: 10,
      ),
    ],
  );

  final ids = await Future.wait([
    clientes.inserir(cliente, operacaoId: 'clienteWeb'),
    clientes.inserir(cliente, operacaoId: 'clienteWeb'),
  ]);
  conferir(
    ids.where((e) => e.jaConcluida).length == 1,
    'Mesmo ID com duas tentativas concorrentes',
  );
  conferir(
    await rejeitada(
      clientes.inserir(
        Cliente(nome: 'Indevido', telefone: '999'),
        operacaoId: 'clienteWeb',
      ),
      MotivoGravacao.identificadorOcupado,
    ),
    'Mesmo ID e conteúdo incompatível produzem conflito explícito',
  );
  final disputas = await Future.wait([
    clientes
        .inserir(cliente, operacaoId: 'clienteDisputa')
        .then<Object>((r) => r)
        .catchError((Object e) => e),
    clientes
        .inserir(
          Cliente(nome: 'Outro fictício', telefone: '5678'),
          operacaoId: 'clienteDisputa',
        )
        .then<Object>((r) => r)
        .catchError((Object e) => e),
  ]);
  conferir(
    disputas.whereType<CriacaoConfirmada>().length == 1 &&
        disputas.whereType<GravacaoRejeitada>().single.motivo ==
            MotivoGravacao.identificadorOcupado,
    'Corrida com mesmo ID e conteúdo diferente confirma apenas uma criação',
  );
  conferir(
    (await clientes.buscarPorId('clienteAntigo', noServidor: true))?.nome ==
            'Cadastro legado' &&
        await rejeitada(
          clientes.inserir(cliente, operacaoId: 'clienteAntigo'),
          MotivoGravacao.identificadorOcupado,
        ),
    'Documento legado continua legível e não confirma identidade desconhecida',
  );
  final cadastro = (await clientes.buscarPorId(
    'clienteWeb',
    noServidor: true,
  ))!;
  conferir(
    cadastro.nome == cliente.nome,
    'Reenvio de cadastro sem sobrescrita',
  );
  await orcamentos.inserir(proposta(), operacaoId: 'rascunho');
  final rascunho = (await orcamentos.buscarPorId(
    'rascunho',
    noServidor: true,
  ))!;
  final outraSessao = await conectar(
    await Firebase.initializeApp(name: 'outra-sessao', options: options),
  );
  final ref = outraSessao.collection('orcamentos').doc('rascunho');
  await outraSessao.runTransaction((tx) async {
    final doc = await tx.get(ref);
    tx.update(ref, {
      'observacoes': 'Outra sessão editou',
      'versao_edicao': (doc.data()!['versao_edicao'] as int) + 1,
    });
  });
  conferir(
    await rejeitada(
      orcamentos.atualizar(rascunho.copyWith(observacoes: 'Editor antigo')),
      MotivoGravacao.conflito,
    ),
    'Conflito tipado FlutterFire Web entre duas sessões',
  );
  final atual = (await orcamentos.buscarPorId('rascunho', noServidor: true))!;
  conferir(
    atual.observacoes == 'Outra sessão editou',
    'Nenhuma sobrescrita da edição concorrente',
  );
  final emitido = await orcamentos.atualizarStatus(
    orcamentoId: atual.id!,
    status: 'enviado',
    versao: atual.versaoEdicao,
  );
  conferir(
    await rejeitada(orcamentos.atualizar(atual), MotivoGravacao.conflito),
    'Status concorrente invalida a edição',
  );
  await orcamentos.atualizar(emitido);
  conferir(
    (await orcamentos.buscarPorId(
          'rascunho',
          noServidor: true,
        ))!.versaoEdicao ==
        emitido.versaoEdicao,
    'Edição inalterada não produz outra gravação',
  );
  await outraSessao.collection('clientes').doc('clienteWeb').update({
    'arquivado': true,
    'versao_edicao': cadastro.versaoEdicao + 1,
  });
  conferir(
    await rejeitada(
      orcamentos.inserir(proposta(), operacaoId: 'bloqueado'),
      MotivoGravacao.clienteArquivado,
    ),
    'Cliente arquivado em sessão remota bloqueia nova proposta',
  );
  final revisao = proposta(
    revisao: 2,
    anterior: emitido.id,
  ).copyWith(observacoes: 'Revisão');
  final corridas = await Future.wait([
    orcamentos
        .inserirRevisao(emitido, revisao, operacaoId: 'revisao2')
        .then<Object>((r) => r)
        .catchError((Object e) => e),
    orcamentos
        .inserirRevisao(emitido, revisao, operacaoId: 'revisao3')
        .then<Object>((r) => r)
        .catchError((Object e) => e),
  ]);
  final salvas = corridas.whereType<CriacaoConfirmada>().toList();
  final conflitos = corridas.whereType<GravacaoRejeitada>().toList();
  if (salvas.length != 1 || conflitos.length != 1) {
    throw StateError('Resultados das duas revisões: $corridas');
  }
  final revisaoSalva = salvas.single;
  conferir(
    conflitos.single.motivo == MotivoGravacao.conflito,
    'Revisões concorrentes geram uma única sucessora inclusive com cliente arquivado',
  );
  conferir(
    (await orcamentos.inserirRevisao(
      emitido,
      revisao,
      operacaoId: revisaoSalva.id,
    )).jaConcluida,
    'Reenvio recupera revisão depois de atualizar predecessor',
  );
  conferir(
    await rejeitada(
      orcamentos.inserirRevisao(
        emitido,
        revisao.copyWith(observacoes: 'Revisão incompatível'),
        operacaoId: revisaoSalva.id,
      ),
      MotivoGravacao.identificadorOcupado,
    ),
    'Revisão com conteúdo original diferente retorna conflito',
  );

  await clientes.inserir(cliente, operacaoId: 'clienteAtivo');
  await orcamentos.inserir(
    proposta(clienteId: 'clienteAtivo'),
    operacaoId: 'exclusao',
  );
  final excluido = (await orcamentos.buscarPorId(
    'exclusao',
    noServidor: true,
  ))!;
  await orcamentos.excluir(excluido.id!, versao: excluido.versaoEdicao);
  conferir(
    (await orcamentos.inserir(
          proposta(clienteId: 'clienteAtivo'),
          operacaoId: 'exclusao',
        )).excluida &&
        (await orcamentos.buscarPorId('exclusao', noServidor: true)) == null,
    'Reenvio não recria rascunho excluído',
  );

  await orcamentos.inserir(
    proposta(clienteId: 'clienteAtivo'),
    operacaoId: 'emissao',
  );
  final aEmitir = (await orcamentos.buscarPorId('emissao', noServidor: true))!;
  final resultado = await orcamentos.registrarEmissao(aEmitir, DateTime.now());
  conferir(
    resultado is EmissaoAutorizada &&
        await rejeitada(orcamentos.atualizar(aEmitir), MotivoGravacao.conflito),
    'Emissão concorrente invalida a edição',
  );

  await produtos.inserir(produto, operacaoId: 'produtoAtivo');
  await servicos.inserir(servico, operacaoId: 'servicoAtivo');
  final produtoBase = (await produtos.listarTodos()).single;
  final servicoBase = (await servicos.listarTodos()).single;
  await produtos.desativar(produtoBase.id!, versao: produtoBase.versaoEdicao);
  await servicos.desativar(servicoBase.id!, versao: servicoBase.versaoEdicao);
  conferir(
    await rejeitada(produtos.atualizar(produtoBase), MotivoGravacao.conflito) &&
        await rejeitada(
          servicos.atualizar(servicoBase),
          MotivoGravacao.conflito,
        ) &&
        !(await produtos.listarTodos()).single.ativo &&
        !(await servicos.listarTodos()).single.ativo,
    'Edição atrasada de produto/serviço mantém desativação',
  );

  final clienteAtivo = (await clientes.buscarPorId(
    'clienteAtivo',
    noServidor: true,
  ))!;
  await clientes.atualizar(
    Cliente(
      id: clienteAtivo.id,
      versaoEdicao: clienteAtivo.versaoEdicao,
      nome: 'Contato novo',
      telefone: '9999',
    ),
  );
  conferir(
    await rejeitada(
      orcamentos.inserir(
        proposta(clienteId: 'clienteAtivo'),
        operacaoId: 'contatoErrado',
      ),
      MotivoGravacao.contatoAlterado,
    ),
    'Contato alterado exige nova conferência',
  );

  final uid = FirebaseAuth.instance.currentUser!.uid;
  CriacoesPendentes abrir() => CriacoesPendentes(
    projeto: options.projectId,
    uid: uid,
    armazenamento: armazenamentoCriacoes(),
    verificar: (p) => consultarCriacaoNoFirestore(firestore, p),
    sessaoAtiva: () => FirebaseAuth.instance.currentUser?.uid == uid,
    limite: const Duration(seconds: 2),
  );
  final tentativa = TentativaCriacao();
  var gravado = false;
  try {
    await abrir().enviar(
      TipoCriacao.clientes,
      tentativa,
      cliente.toFirestore(),
      (id) async {
        await clientes.inserir(cliente, operacaoId: id);
        gravado = true;
        return Completer<CriacaoConfirmada>().future;
      },
    );
    throw StateError('Confirmação simulada deveria faltar');
  } on ResultadoDesconhecido {
    conferir(gravado, 'Resposta perdida simulada após commit real');
  }
  final reabertura = abrir();
  final pendencia = (await reabertura.listar()).single;
  await outraSessao.collection('clientes').doc(tentativa.id).update({
    'nome': 'Editado após o commit',
    'versao_edicao': 2,
  });
  conferir(
    pendencia.id == tentativa.id &&
        await reabertura.consultar(pendencia) == EstadoCriacao.confirmada &&
        (await reabertura.listar()).isEmpty &&
        (await clientes.inserir(
          cliente,
          operacaoId: tentativa.id,
        )).jaConcluida &&
        (await clientes.buscarPorId(tentativa.id, noServidor: true))?.nome ==
            'Editado após o commit',
    'Resposta perdida e reenvio após edição recuperam a criação original sem sobrescrever',
  );

  await clientes.inserir(cliente, operacaoId: 'clienteRecibo');
  final paraExcluir = proposta(clienteId: 'clienteRecibo');
  final tentativaExclusao = TentativaCriacao();
  try {
    await abrir().enviar(
      TipoCriacao.orcamentos,
      tentativaExclusao,
      paraExcluir.toFirestore(),
      (id) async {
        await orcamentos.inserir(paraExcluir, operacaoId: id);
        return Completer<CriacaoConfirmada>().future;
      },
    );
    throw StateError('Confirmação simulada deveria faltar');
  } on ResultadoDesconhecido {
    final salvo = (await orcamentos.buscarPorId(
      tentativaExclusao.id,
      noServidor: true,
    ))!;
    await orcamentos.excluir(salvo.id!, versao: salvo.versaoEdicao);
  }
  final retomada = abrir();
  final recibo = (await retomada.listar()).single;
  conferir(
    await retomada.consultar(recibo) == EstadoCriacao.excluida &&
        (await retomada.listar()).isEmpty &&
        (await orcamentos.inserir(
          paraExcluir,
          operacaoId: recibo.id,
        )).excluida &&
        (await orcamentos.buscarPorId(recibo.id, noServidor: true)) == null &&
        (await orcamentos.listarTodos()).every((o) => o.id != recibo.id),
    'Recuperação distingue exclusão após resposta perdida e reenvio não recria o orçamento',
  );

  final rede = await clienteOffline(firestore, clientes, cliente, abrir());
  conferir(
    rede,
    'Bloqueio da rede no Chrome impede confirmação e reconexão permite a mesma operação',
  );
  final clienteRef = firestore.collection('clientes').doc('clienteAtivo');
  try {
    await transacionar<void>(firestore, (tx) async {
      final atual = (await tx.get(clienteRef)).data()!;
      tx.update(clienteRef, {
        'versao_edicao': (atual['versao_edicao'] as int) + 1,
        'operacao_criacao': 'proibido',
      });
      return const Gravado(null);
    });
    throw StateError('As regras deveriam negar a escrita');
  } on FirebaseException catch (erro) {
    conferir(
      erro.code == 'permission-denied',
      'Negativa de escrita preservada após leitura autorizada',
    );
  }
  await validarDuasAbas(clientes, cliente);
  await FirebaseAuth.instance.signOut();
  try {
    await clientes.inserir(cliente, operacaoId: 'semPermissao');
    throw StateError('Emulador deveria negar permissão');
  } on FirebaseException catch (erro) {
    conferir(
      erro.code == 'permission-denied',
      'Permissão negada real pelo emulador',
    );
  }
}

const _faseAbas = 'jl.auditoria.fase-abas';
const _idAbas = 'jl.auditoria.id-abas';

String _chavePreparada(String uid, String id) =>
    'jl.criacoes.${Uri.encodeComponent(options.projectId)}.${Uri.encodeComponent(uid)}/clientes/$id';

Future<void> _esperarFase(String fase) async {
  final limite = DateTime.now().add(const Duration(seconds: 18));
  while (web.window.localStorage.getItem(_faseAbas) != fase) {
    final atual = web.window.localStorage.getItem(_faseAbas);
    if (atual?.startsWith('erro:') == true || DateTime.now().isAfter(limite)) {
      throw StateError('Esperando $fase, outra aba informou $atual');
    }
    await Future<void>.delayed(const Duration(milliseconds: 75));
  }
}

Future<void> validarDuasAbas(
  ClienteRepository clientes,
  Cliente cliente,
) async {
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final armazenamento = armazenamentoCriacoes();
  final tentativa = TentativaCriacao();
  final local = web.window.localStorage;
  final antiga = _chavePreparada(uid, tentativa.id);
  await armazenamento.gravar(antiga, EstadoCriacao.preparada.name);
  local.setItem(_idAbas, tentativa.id);
  web.document.documentElement!.setAttribute('data-duas-abas', 'iniciar');
  await _esperarFase('consulta-leu-ausente');
  final motor = CriacoesPendentes(
    projeto: options.projectId,
    uid: uid,
    armazenamento: armazenamento,
    sessaoAtiva: () => true,
    verificar: (p) =>
        consultarCriacaoNoFirestore(FirebaseFirestore.instance, p),
  );
  await motor.enviar(TipoCriacao.clientes, tentativa, cliente.toFirestore(), (
    id,
  ) async {
    final salvo = await clientes.inserir(cliente, operacaoId: id);
    local.setItem(_faseAbas, 'gravou');
    // Mantém o envio ativo na primeira aba até a recuperação da segunda.
    await _esperarFase('recuperada');
    return salvo;
  });
  conferir(
    (await motor.listar()).single.estado == EstadoCriacao.preparada,
    'Duas abas reais preservam o envio apesar da consulta antiga e limpam após confirmação',
  );
}

Future<void> consultarOutraAba() async {
  final firestore = await conectar(
    await Firebase.initializeApp(options: options),
  );
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final local = web.window.localStorage;
  final id = local.getItem(_idAbas)!;
  final motor = CriacoesPendentes(
    projeto: options.projectId,
    uid: uid,
    armazenamento: armazenamentoCriacoes(),
    sessaoAtiva: () => true,
    verificar: (p) async {
      final estado = await consultarCriacaoNoFirestore(firestore, p);
      if (p.identidade == null) {
        if (estado != EstadoCriacao.desconhecida) {
          throw StateError('Esperava ausência temporária');
        }
        local.setItem(_faseAbas, 'consulta-leu-ausente');
        await _esperarFase('gravou');
      }
      return estado;
    },
  );
  final antiga = (await motor.listar()).singleWhere((p) => p.id == id);
  if (await motor.consultar(antiga) != EstadoCriacao.preparada) {
    throw StateError('A consulta antiga deve preservar o estado preparado');
  }
  final envios = (await motor.listar()).where((p) => p.id == id).toList();
  final enviado = envios.singleWhere((p) => p.identidade != null);
  if (envios.length != 2 ||
      await motor.consultar(enviado) != EstadoCriacao.confirmada) {
    throw StateError('O marcador do envio deve sobreviver e ser confirmado');
  }
  final restantes = (await motor.listar()).where((p) => p.id == id).toList();
  if (restantes.length != 1 || restantes.single.identidade != null) {
    throw StateError(
      'Apenas o marcador com desfecho confirmado deve ser limpo',
    );
  }
  local.setItem(_faseAbas, 'recuperada');
}

Future<bool> clienteOffline(
  FirebaseFirestore firestore,
  ClienteRepository clientes,
  Cliente cliente,
  CriacoesPendentes motor,
) async {
  const tipo = TipoCriacao.clientes;
  final tentativa = TentativaCriacao();
  final html = web.document.documentElement!;
  html.setAttribute('data-operacao-rede', tentativa.id);
  await controlarRede('desligada');
  try {
    await motor.enviar(
      tipo,
      tentativa,
      cliente.toFirestore(),
      (id) => clientes.inserir(cliente, operacaoId: id),
    );
    return false;
  } on ResultadoDesconhecido {
    if ((await motor.listar()).single.id != tentativa.id) return false;
  } finally {
    await controlarRede('ligada');
  }
  await motor.enviar(
    tipo,
    tentativa,
    cliente.toFirestore(),
    (id) => clientes.inserir(cliente, operacaoId: id),
  );
  final doc = await firestore
      .collection('clientes')
      .doc(tentativa.id)
      .get(servidor);
  return doc.exists &&
      doc.data()?['operacao_criacao'] == tentativa.id &&
      (await motor.listar()).isEmpty;
}

Future<void> controlarRede(String estado) async {
  final html = web.document.documentElement!;
  html.setAttribute('data-rede', estado);
  final limite = DateTime.now().add(const Duration(seconds: 10));
  while (html.getAttribute('data-rede-aplicada') != estado) {
    if (DateTime.now().isAfter(limite)) {
      throw TimeoutException('Controle de rede no Chrome');
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

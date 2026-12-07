import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_jl_serralheria/data/operacoes/armazenamento_criacoes.dart';
import 'package:projeto_jl_serralheria/data/operacoes/criacoes_pendentes.dart';
import 'package:projeto_jl_serralheria/data/repositories/gravacoes_firestore.dart';

class _Memoria implements ArmazenamentoCriacoes {
  final registros = <String, String>{};
  Future<void> Function()? antesDeGravar;
  Future<void> Function()? depoisDeGravar;

  @override
  Future<Map<String, String>> ler(String prefixo) async => {
    for (final entrada in registros.entries)
      if (entrada.key.startsWith(prefixo)) entrada.key: entrada.value,
  };

  @override
  Future<void> gravar(String chave, String estado) async {
    await antesDeGravar?.call();
    registros[chave] = estado;
    await depoisDeGravar?.call();
  }

  @override
  Future<void> remover(String chave) async => registros.remove(chave);
}

void main() {
  late _Memoria memoria;
  late Map<String, String> servidor;
  late bool sessaoAtiva;
  late bool conectado;
  const dados = {'nome': 'Dado fictício que não deve ir ao armazenamento'};

  CriacoesPendentes abrir({String projeto = 'demo', String uid = 'titular'}) =>
      CriacoesPendentes(
        projeto: projeto,
        uid: uid,
        armazenamento: memoria,
        sessaoAtiva: () => sessaoAtiva,
        limite: const Duration(milliseconds: 50),
        verificar: (registro) async {
          if (!conectado) {
            throw FirebaseException(plugin: 'firestore', code: 'unavailable');
          }
          return servidor[registro.id] == registro.tipo.name
              ? EstadoCriacao.confirmada
              : EstadoCriacao.desconhecida;
        },
      );

  setUp(() {
    memoria = _Memoria();
    servidor = {};
    sessaoAtiva = true;
    conectado = true;
  });

  for (final tipo in TipoCriacao.values) {
    test('recupera ${tipo.name} após reinício com resposta perdida', () async {
      final tentativa = TentativaCriacao();
      final semResposta = Completer<CriacaoConfirmada>();
      await expectLater(
        abrir().enviar(tipo, tentativa, dados, (id) {
          expect(memoria.registros.values.single, EstadoCriacao.enviada.name);
          servidor[id] = tipo.name;
          return semResposta.future;
        }),
        throwsA(isA<ResultadoDesconhecido>()),
      );
      final aposReinicio = abrir();
      final registro = (await aposReinicio.listar()).single;
      expect(registro.id, tentativa.id);
      expect(registro.estado, EstadoCriacao.desconhecida);
      expect(memoria.registros.toString(), isNot(contains(dados['nome']!)));
      expect(await aposReinicio.consultar(registro), EstadoCriacao.confirmada);
      expect(await aposReinicio.listar(), isEmpty);
      expect(servidor, hasLength(1));
    });
  }

  test(
    'cliques concorrentes conservam um envio; nova criação usa outro ID',
    () async {
      final motor = abrir();
      final tentativa = TentativaCriacao();
      const tipo = TipoCriacao.clientes;
      final entrou = Completer<void>();
      final liberar = Completer<void>();
      Future<CriacaoConfirmada> salvar(String id) async {
        if (!entrou.isCompleted) entrou.complete();
        await liberar.future;
        final existente = servidor.containsKey(id);
        servidor.putIfAbsent(id, () => tipo.name);
        return CriacaoConfirmada(id, jaConcluida: existente);
      }

      final primeiro = motor.enviar(tipo, tentativa, dados, salvar);
      await entrou.future;
      await expectLater(
        motor.enviar(tipo, tentativa, dados, salvar),
        throwsA(isA<ResultadoDesconhecido>()),
      );
      liberar.complete();
      expect((await primeiro).id, tentativa.id);
      expect(
        (await motor.enviar(tipo, tentativa, dados, salvar)).jaConcluida,
        isTrue,
      );
      expect(
        (await motor.enviar(tipo, TentativaCriacao(), dados, salvar)).id,
        isNot(tentativa.id),
      );
      expect(servidor, hasLength(2));
    },
  );

  test(
    'perda de rede preserva o mesmo ID para reenvio após reconectar',
    () async {
      final motor = abrir();
      final tentativa = TentativaCriacao();
      const tipo = TipoCriacao.revisoes;
      await expectLater(
        motor.enviar(tipo, tentativa, dados, (_) async {
          throw FirebaseException(plugin: 'firestore', code: 'unavailable');
        }),
        throwsA(isA<ResultadoDesconhecido>()),
      );
      final registro = (await motor.listar()).single;
      conectado = false;
      await expectLater(
        motor.consultar(registro),
        throwsA(isA<FirebaseException>()),
      );
      conectado = true;
      expect(await motor.consultar(registro), EstadoCriacao.desconhecida);
      await expectLater(
        motor.enviar(tipo, tentativa, {
          'nome': 'alterado',
        }, (_) async => throw StateError('Não deve gravar')),
        throwsA(isA<StateError>()),
      );
      final confirmado = await motor.enviar(tipo, tentativa, dados, (id) async {
        servidor[id] = tipo.name;
        return CriacaoConfirmada(id);
      });
      expect(confirmado.id, registro.id);
      expect(await motor.listar(), isEmpty);
    },
  );

  test(
    'permissão negada na primeira tentativa é rejeição definitiva',
    () async {
      final motor = abrir();
      await expectLater(
        motor.enviar(TipoCriacao.produtos, TentativaCriacao(), dados, (
          _,
        ) async {
          throw FirebaseException(
            plugin: 'firestore',
            code: 'permission-denied',
          );
        }),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'código',
            'permission-denied',
          ),
        ),
      );
      expect(await motor.listar(), isEmpty);
    },
  );

  test(
    'logout durante gravação mantém recuperação restrita ao projeto e UID',
    () async {
      final motor = abrir();
      final tentativa = TentativaCriacao();
      const tipo = TipoCriacao.servicos;
      await motor.enviar(tipo, tentativa, dados, (id) async {
        servidor[id] = tipo.name;
        sessaoAtiva = false;
        return CriacaoConfirmada(id);
      });
      await expectLater(motor.listar(), throwsStateError);
      sessaoAtiva = true;
      expect(await abrir(uid: 'outro').listar(), isEmpty);
      expect(await abrir(projeto: 'outro').listar(), isEmpty);
      final retomada = abrir();
      final pendencia = (await retomada.listar()).single;
      expect(await retomada.consultar(pendencia), EstadoCriacao.confirmada);
    },
  );

  test(
    'consulta atrasada de preparada jamais apaga marcador de envio',
    () async {
      const tipo = TipoCriacao.clientes;
      final tentativa = TentativaCriacao();
      final chaveLegada = 'jl.criacoes.demo.titular/clientes/${tentativa.id}';
      memoria.registros[chaveLegada] = EstadoCriacao.preparada.name;
      final leuServidor = Completer<void>();
      final devolverResultado = Completer<void>();
      final consultor = CriacoesPendentes(
        projeto: 'demo',
        uid: 'titular',
        armazenamento: memoria,
        sessaoAtiva: () => true,
        verificar: (p) async {
          leuServidor.complete();
          await devolverResultado.future;
          return EstadoCriacao.desconhecida;
        },
      );
      final consulta = consultor.consultar((await consultor.listar()).single);
      await leuServidor.future;
      final iniciou = Completer<void>();
      final concluir = Completer<CriacaoConfirmada>();
      final envio = abrir().enviar(tipo, tentativa, dados, (id) {
        servidor[id] = tipo.name;
        iniciou.complete();
        return concluir.future;
      });
      await iniciou.future;
      devolverResultado.complete();
      expect(await consulta, EstadoCriacao.preparada);
      expect(memoria.registros[chaveLegada], EstadoCriacao.preparada.name);
      final reaberto = abrir();
      final atual = (await reaberto.listar()).singleWhere(
        (p) => p.identidade != null,
      );
      expect(atual.id, tentativa.id);
      expect(await reaberto.consultar(atual), EstadoCriacao.confirmada);
      expect(memoria.registros.keys, [chaveLegada]);
      concluir.complete(CriacaoConfirmada(tentativa.id));
      await envio;
    },
  );

  test(
    'rejeição de um envio não apaga o marcador da outra instância',
    () async {
      const tipo = TipoCriacao.produtos;
      final tentativa = TentativaCriacao();
      final iniciou = Completer<void>();
      final concluir = Completer<CriacaoConfirmada>();
      final envio = abrir().enviar(tipo, tentativa, dados, (_) {
        iniciou.complete();
        return concluir.future;
      });
      await iniciou.future;
      final marcador = memoria.registros.keys.single;
      await expectLater(
        abrir().enviar(tipo, tentativa, dados, (_) async {
          expect(memoria.registros, hasLength(2));
          throw FirebaseException(
            plugin: 'firestore',
            code: 'permission-denied',
          );
        }),
        throwsA(isA<FirebaseException>()),
      );
      expect(memoria.registros.keys, [marcador]);
      concluir.complete(CriacaoConfirmada(tentativa.id));
      await envio;
      expect(await abrir().listar(), isEmpty);
    },
  );

  test('pendências independentes conservam marcadores próprios', () async {
    const tipo = TipoCriacao.produtos;
    final um = TentativaCriacao();
    final outro = TentativaCriacao();
    final iniciou = Completer<void>();
    final concluir = Completer<CriacaoConfirmada>();
    final envio = abrir().enviar(tipo, um, dados, (_) {
      iniciou.complete();
      return concluir.future;
    });
    await iniciou.future;
    await abrir().enviar(
      tipo,
      outro,
      dados,
      (id) async => CriacaoConfirmada(id),
    );
    expect((await abrir().listar()).single.id, um.id);
    concluir.complete(CriacaoConfirmada(um.id));
    await envio;
    expect(await abrir().listar(), isEmpty);
  });

  test('falha local antes de persistir não inicia a transação', () async {
    memoria.antesDeGravar = () async => throw StateError('Sem armazenamento');
    var chamou = false;
    await expectLater(
      abrir().enviar(TipoCriacao.clientes, TentativaCriacao(), dados, (
        id,
      ) async {
        chamou = true;
        return CriacaoConfirmada(id);
      }),
      throwsStateError,
    );
    expect(chamou, isFalse);
    expect(await abrir().listar(), isEmpty);
  });

  test(
    'reabertura entre persistência e rede conserva marcador sem desfecho',
    () async {
      final persistiu = Completer<void>();
      final responder = Completer<void>();
      memoria.depoisDeGravar = () {
        persistiu.complete();
        return responder.future;
      };
      final tentativa = TentativaCriacao();
      var chamou = false;
      final antiga = abrir();
      final envio = antiga.enviar(TipoCriacao.clientes, tentativa, dados, (
        id,
      ) async {
        chamou = true;
        return CriacaoConfirmada(id);
      });
      final falhou = expectLater(envio, throwsA(isA<ResultadoDesconhecido>()));
      await persistiu.future;
      sessaoAtiva = false;
      final novaSessao = CriacoesPendentes(
        projeto: 'demo',
        uid: 'titular',
        armazenamento: memoria,
        sessaoAtiva: () => true,
        verificar: (_) async => EstadoCriacao.desconhecida,
      );
      final pendencia = (await novaSessao.listar()).single;
      expect(pendencia.id, tentativa.id);
      expect(await novaSessao.consultar(pendencia), EstadoCriacao.desconhecida);
      responder.complete();
      await falhou;
      expect(chamou, isFalse);
      expect((await novaSessao.listar()).single.id, tentativa.id);
    },
  );

  test(
    'identidade estabiliza mapas e números e considera tipo e predecessor',
    () {
      const id = 'id';
      final instante = Timestamp(123, 456);
      final original = {
        'revisao_anterior_id': 'antigo',
        'data': instante,
        'itens': [
          {'b': 1.0, 'a': false},
        ],
      };
      final equivalente = {
        'itens': [
          {'a': false, 'b': 1},
        ],
        'data': instante,
        'revisao_anterior_id': 'antigo',
      };
      final hash = identidadeCriacao(original, id, 'revisoes');
      expect(identidadeCriacao(equivalente, id, 'revisoes'), hash);
      expect(identidadeCriacao(equivalente, id, 'orcamentos'), isNot(hash));
      expect(
        identidadeCriacao(
          {...equivalente, 'revisao_anterior_id': 'outro'},
          id,
          'revisoes',
        ),
        isNot(hash),
      );
      expect(
        identidadeCriacao(
          {...equivalente, 'data': Timestamp(123, 457)},
          id,
          'revisoes',
        ),
        isNot(hash),
      );
      expect(
        confereIdentidadeCriacao({'operacao_criacao': id}, id, hash),
        isFalse,
      );
    },
  );
}

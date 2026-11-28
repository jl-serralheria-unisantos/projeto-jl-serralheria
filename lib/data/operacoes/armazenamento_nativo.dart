import 'package:flutter/services.dart';

import 'armazenamento_criacoes.dart';

ArmazenamentoCriacoes criarArmazenamento() => _ArmazenamentoNativo();

class _ArmazenamentoNativo implements ArmazenamentoCriacoes {
  static const _canal = MethodChannel('jl.serralheria/operacoes');

  @override
  Future<Map<String, String>> ler(String prefixo) async =>
      (await _canal.invokeMapMethod<String, String>('ler', prefixo)) ?? {};

  @override
  Future<void> gravar(String chave, String estado) =>
      _canal.invokeMethod<void>('gravar', {'chave': chave, 'estado': estado});

  @override
  Future<void> remover(String chave) =>
      _canal.invokeMethod<void>('remover', chave);
}

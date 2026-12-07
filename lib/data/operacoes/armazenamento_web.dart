import 'package:web/web.dart' as web;

import 'armazenamento_criacoes.dart';

ArmazenamentoCriacoes criarArmazenamento() => _ArmazenamentoWeb();

class _ArmazenamentoWeb implements ArmazenamentoCriacoes {
  @override
  Future<Map<String, String>> ler(String prefixo) async {
    final storage = web.window.localStorage;
    final estados = <String, String>{};
    for (var indice = 0; indice < storage.length; indice++) {
      final chave = storage.key(indice);
      if (chave == null || !chave.startsWith(prefixo)) continue;
      final estado = storage.getItem(chave);
      if (estado != null) estados[chave] = estado;
    }
    return estados;
  }

  @override
  Future<void> gravar(String chave, String estado) async =>
      web.window.localStorage.setItem(chave, estado);

  @override
  Future<void> remover(String chave) async =>
      web.window.localStorage.removeItem(chave);
}

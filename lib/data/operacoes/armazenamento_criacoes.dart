import 'armazenamento_nativo.dart'
    if (dart.library.js_interop) 'armazenamento_web.dart'
    as plataforma;

abstract interface class ArmazenamentoCriacoes {
  Future<Map<String, String>> ler(String prefixo);
  Future<void> gravar(String chave, String estado);
  Future<void> remover(String chave);
}

ArmazenamentoCriacoes armazenamentoCriacoes() =>
    plataforma.criarArmazenamento();

/// Documentos anteriores ao controle otimista começam na versão zero.
int lerVersaoEdicao(Map<String, dynamic> dados) {
  if (!dados.containsKey('versao_edicao')) return 0;
  final valor = dados['versao_edicao'];
  return valor is int && valor >= 0 ? valor : -1;
}

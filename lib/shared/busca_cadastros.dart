import '../data/models/cliente_model.dart';

String normalizarBusca(String texto) {
  const grupos = {
    'a': 'áàãâäå',
    'c': 'ç',
    'e': 'éèêë',
    'i': 'íìîï',
    'o': 'óòõôö',
    'u': 'úùûü',
    'y': 'ýÿ',
    'n': 'ñ',
  };
  var normalizado = texto.toLowerCase().replaceAll(
    RegExp(r'[\u0300-\u036f]'),
    '',
  );
  for (final grupo in grupos.entries) {
    normalizado = normalizado.replaceAll(RegExp('[${grupo.value}]'), grupo.key);
  }
  return normalizado.trim().replaceAll(RegExp(r'\s+'), ' ');
}

String digitosTelefone(String telefone) =>
    telefone.replaceAll(RegExp(r'\D'), '');

bool combinaBusca(List<String> campos, String termo) {
  if (termo.isEmpty) return true;
  final indice = normalizarBusca(campos.join(' '));
  return termo.split(' ').every(indice.contains);
}

bool combinaCliente(
  Cliente cliente,
  String termo, {
  bool incluirEndereco = false,
}) {
  if (termo.isEmpty) return true;
  final telefone = digitosTelefone(termo);
  return combinaBusca([
        cliente.nome,
        cliente.telefone,
        if (incluirEndereco) cliente.endereco ?? '',
      ], termo) ||
      (telefone.isNotEmpty &&
          RegExp(r'^[\d\s+().-]+$').hasMatch(termo) &&
          digitosTelefone(cliente.telefone).contains(telefone));
}

bool possuiClienteSemelhante(
  Iterable<Cliente> clientes, {
  String? id,
  required String nome,
  required String telefone,
}) {
  final nomeNormalizado = normalizarBusca(nome);
  final numero = digitosTelefone(telefone);
  return clientes.any(
    (cliente) =>
        (id == null || cliente.id != id) &&
        ((nomeNormalizado.isNotEmpty &&
                normalizarBusca(cliente.nome) == nomeNormalizado) ||
            (numero.length >= 8 &&
                digitosTelefone(cliente.telefone) == numero)),
  );
}

import 'versao_edicao.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'campo_monetario.dart';

class Produto {
  final String? id;
  final int versaoEdicao;
  final String nome;
  final String? codigo;
  final String categoria;
  final String unidade;
  final CampoMonetario _preco;
  double get valorBase => _preco.valor;
  final String? observacoes;
  final bool ativo;

  Produto({
    this.id,
    this.versaoEdicao = 0,
    required this.nome,
    this.codigo,
    required this.categoria,
    required this.unidade,
    required double valorBase,
    this.observacoes,
    this.ativo = true,
  }) : _preco = CampoMonetario.novo(valorBase);

  Map<String, dynamic> toFirestore() {
    return {
      'nome': nome,
      'codigo': codigo,
      'categoria': categoria,
      'unidade': unidade,
      ..._preco.campo('valor_base'),
      'observacoes': observacoes,
      'ativo': ativo,
    };
  }

  factory Produto.fromFirestore(DocumentSnapshot doc) =>
      Produto.fromMap(doc.id, _documentData(doc));

  Produto.fromMap(String documentId, Map<String, dynamic> map)
    : id = documentId,
      versaoEdicao = lerVersaoEdicao(map),
      nome = _stringValue(map['nome'], fallback: 'Produto sem nome'),
      codigo = _optionalString(map['codigo']),
      categoria = _stringValue(map['categoria'], fallback: 'Avulso'),
      unidade = _stringValue(map['unidade'], fallback: 'un'),
      _preco = CampoMonetario.ler(map, 'valor_base'),
      observacoes = _optionalString(map['observacoes']),
      ativo = _boolValue(map['ativo'], fallback: true);
}

Map<String, dynamic> _documentData(DocumentSnapshot doc) {
  final data = doc.data();
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  return const {};
}

String _stringValue(Object? value, {String fallback = ''}) {
  if (value == null) return fallback;
  if (value is String) return value;
  return value.toString();
}

String? _optionalString(Object? value) {
  final text = _stringValue(value).trim();
  return text.isEmpty ? null : text;
}

bool _boolValue(Object? value, {required bool fallback}) {
  if (value is bool) return value;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'sim') {
      return true;
    }
    if (normalized == 'false' ||
        normalized == '0' ||
        normalized == 'nao' ||
        normalized == 'não') {
      return false;
    }
  }
  return fallback;
}

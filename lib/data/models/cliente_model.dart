import 'versao_edicao.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

class Cliente {
  final String? id;
  final int versaoEdicao;
  final String nome;
  final String telefone;
  final String? endereco;
  final String? observacoes;
  final bool arquivado;

  Cliente({
    this.id,
    this.versaoEdicao = 0,
    required this.nome,
    required this.telefone,
    this.endereco,
    this.observacoes,
    this.arquivado = false,
  });

  Map<String, dynamic> toFirestore() {
    return {
      'nome': nome,
      'telefone': telefone,
      'endereco': endereco,
      'observacoes': observacoes,
      'arquivado': arquivado,
    };
  }

  factory Cliente.fromFirestore(DocumentSnapshot doc) =>
      Cliente.fromMap(doc.id, _documentData(doc));

  factory Cliente.fromMap(String id, Map<String, dynamic> map) {
    return Cliente(
      id: id,
      versaoEdicao: lerVersaoEdicao(map),
      nome: _stringValue(map['nome'], fallback: 'Cliente sem nome'),
      telefone: _stringValue(map['telefone']),
      endereco: _optionalString(map['endereco']),
      observacoes: _optionalString(map['observacoes']),
      arquivado: map['arquivado'] == true,
    );
  }
}

class ClienteSnapshot {
  const ClienteSnapshot({
    required this.nome,
    required this.telefone,
    this.endereco,
  });

  ClienteSnapshot.deCadastro(Cliente cliente)
    : nome = cliente.nome,
      telefone = cliente.telefone,
      endereco = cliente.endereco;

  final String nome;
  final String telefone;
  final String? endereco;

  bool mesmoContato(ClienteSnapshot? outro) =>
      outro != null &&
      nome == outro.nome &&
      telefone == outro.telefone &&
      (endereco ?? '') == (outro.endereco ?? '');

  Map<String, dynamic> toMap() => {
    'nome': nome,
    'telefone': telefone,
    'endereco': endereco,
  };

  static ClienteSnapshot? ler(Object? valor) {
    if (valor is! Map ||
        valor['nome'] is! String ||
        valor['telefone'] is! String) {
      return null;
    }
    return ClienteSnapshot(
      nome: valor['nome'] as String,
      telefone: valor['telefone'] as String,
      endereco: switch (valor['endereco']) {
        final String endereco => endereco,
        _ => null,
      },
    );
  }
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

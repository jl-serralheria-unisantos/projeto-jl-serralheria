import 'package:flutter/material.dart';

import 'busca_cadastros.dart';
import 'estados_de_lista.dart';

typedef OpcaoCadastro = ({String id, String nome, String detalhe});

Future<String?> escolherCadastro(
  BuildContext context, {
  required String titulo,
  required List<OpcaoCadastro> opcoes,
  bool buscarTelefone = false,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _SeletorCadastro(titulo, opcoes, buscarTelefone),
  ),
);

class _SeletorCadastro extends StatefulWidget {
  const _SeletorCadastro(this.titulo, this.opcoes, this.buscarTelefone);
  final String titulo;
  final List<OpcaoCadastro> opcoes;
  final bool buscarTelefone;

  @override
  State<_SeletorCadastro> createState() => _SeletorCadastroState();
}

class _SeletorCadastroState extends State<_SeletorCadastro> {
  final _busca = TextEditingController();

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final termo = normalizarBusca(_busca.text);
    final numero = digitosTelefone(termo);
    final porTelefone =
        widget.buscarTelefone &&
        numero.isNotEmpty &&
        RegExp(r'^[\d\s+().-]+$').hasMatch(termo);
    final encontrados = widget.opcoes
        .where(
          (item) =>
              combinaBusca([item.nome, item.detalhe], termo) ||
              (porTelefone && digitosTelefone(item.detalhe).contains(numero)),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.titulo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: CampoBusca(
                    controller: _busca,
                    rotulo: widget.buscarTelefone
                        ? 'Buscar nome ou telefone'
                        : 'Buscar no catálogo',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                Expanded(
                  child: encontrados.isEmpty
                      ? const Center(
                          child: Text('Nenhum resultado para a busca.'),
                        )
                      : ListView.builder(
                          itemCount: encontrados.length,
                          itemBuilder: (context, index) {
                            final opcao = encontrados[index];
                            return ListTile(
                              title: Text(opcao.nome),
                              subtitle: opcao.detalhe.isEmpty
                                  ? null
                                  : Text(opcao.detalhe),
                              onTap: () => Navigator.of(context).pop(opcao.id),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

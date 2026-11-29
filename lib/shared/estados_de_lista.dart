import 'package:flutter/material.dart';

import '../app_state.dart';

class AvisoColecao extends StatelessWidget {
  const AvisoColecao(this.state, this.colecao, {super.key});
  final AppState state;
  final ColecaoDados colecao;

  @override
  Widget build(BuildContext context) {
    final carga = state.cargaDe(colecao);
    if (carga.erro == null) {
      return carga.carregando && !carga.temDados
          ? const LinearProgressIndicator(semanticsLabel: 'Carregando dados')
          : const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    carga.desatualizada
                        ? '${colecao.rotulo} podem estar desatualizados'
                        : '${colecao.rotulo} indisponíveis',
                  ),
                ),
                IconButton(
                  tooltip: 'Recarregar ${colecao.rotulo.toLowerCase()}',
                  onPressed: carga.carregando
                      ? null
                      : () => state.tentarColecao(colecao),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            Text(carga.erro!),
          ],
        ),
      ),
    );
  }
}

class CampoBusca extends StatelessWidget {
  const CampoBusca({
    super.key,
    required this.controller,
    required this.rotulo,
    required this.onChanged,
  });
  final TextEditingController controller;
  final String rotulo;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search),
      labelText: rotulo,
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Limpar busca',
              icon: const Icon(Icons.clear),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
    ),
  );
}

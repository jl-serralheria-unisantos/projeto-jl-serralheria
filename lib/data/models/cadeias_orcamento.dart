import 'orcamento_model.dart';

class CadeiasOrcamento {
  CadeiasOrcamento.analisar(List<Orcamento> orcamentos) {
    final porId = <String, List<Orcamento>>{};
    final conexoes = <String, Set<String>>{};
    final validos = <Orcamento>{};
    final representantesInvalidos = <Orcamento>{};
    final invalidos = <Orcamento>{};
    for (final orcamento in orcamentos) {
      final id = orcamento.id;
      if (id == null) {
        final isolado =
            orcamento.revisaoAnteriorId == null &&
            orcamento.substituidoPorId == null &&
            orcamento.revisao == 1 &&
            orcamento.metadadosRevisaoValidos;
        (isolado ? validos : representantesInvalidos).add(orcamento);
        continue;
      }
      (porId[id] ??= []).add(orcamento);
      final vizinhos = conexoes[id] ??= {};
      for (final outro in [
        orcamento.revisaoAnteriorId,
        orcamento.substituidoPorId,
      ]) {
        if (outro == null) continue;
        vizinhos.add(outro);
        (conexoes[outro] ??= {}).add(id);
      }
    }

    final vistos = <String>{};
    for (final inicio in porId.keys) {
      if (!vistos.add(inicio)) continue;
      final pendentes = [inicio];
      final cadeia = <Orcamento>[];
      while (pendentes.isNotEmpty) {
        final id = pendentes.removeLast();
        cadeia.addAll(porId[id] ?? const []);
        pendentes.addAll(conexoes[id]!.where(vistos.add));
      }
      final pontas = cadeia.where((versao) => versao.vigente);
      if (pontas.length == 1 && cadeia.every((o) => _valida(o, porId))) {
        validos.add(pontas.single);
      } else {
        representantesInvalidos.add(cadeia.first);
        invalidos.addAll(cadeia);
      }
    }
    invalidos.addAll(representantesInvalidos);
    versoesInconsistentes = invalidos;
    vigentes = orcamentos.where(validos.contains).toList(growable: false);
    inconsistentes = orcamentos
        .where(representantesInvalidos.contains)
        .toList(growable: false);
    naLista = orcamentos
        .where((o) => validos.contains(o) || invalidos.contains(o))
        .toList(growable: false);
  }

  late final Set<Orcamento> versoesInconsistentes;
  late final List<Orcamento> vigentes;
  late final List<Orcamento> inconsistentes;
  late final List<Orcamento> naLista;

  static bool _valida(Orcamento versao, Map<String, List<Orcamento>> porId) {
    final id = versao.id;
    if (!versao.metadadosRevisaoValidos ||
        versao.revisao < 1 ||
        porId[id]?.length != 1) {
      return false;
    }
    final anteriorId = versao.revisaoAnteriorId;
    if (anteriorId == null) {
      if (versao.revisao != 1) return false;
    } else {
      final anterior = porId[anteriorId];
      if (anterior?.length != 1 ||
          anterior!.single.substituidoPorId != id ||
          anterior.single.revisao != versao.revisao - 1) {
        return false;
      }
    }

    final proximaId = versao.substituidoPorId;
    if (proximaId == null) return true;
    final proxima = porId[proximaId];
    return proxima?.length == 1 &&
        proxima!.single.revisaoAnteriorId == id &&
        proxima.single.revisao == versao.revisao + 1;
  }
}

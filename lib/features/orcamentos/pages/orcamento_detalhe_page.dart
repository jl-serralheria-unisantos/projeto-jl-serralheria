import 'package:flutter/material.dart';

import '../../../app_state.dart';
import '../../../data/models/cliente_model.dart';
import '../../../data/models/orcamento_model.dart';
import '../../../data/repositories/orcamento_repository.dart';
import '../../../shared/firebase_failure.dart';
import '../../../shared/formatters.dart';
import '../../../shared/estados_de_lista.dart';
import '../../pdf/services/pdf_service.dart';
import 'orcamento_form_page.dart';

class OrcamentoDetalhePage extends StatefulWidget {
  const OrcamentoDetalhePage({
    super.key,
    required this.orcamentoId,
    this.pdfService = const PdfService(),
  });

  final String orcamentoId;
  final PdfService pdfService;

  @override
  State<OrcamentoDetalhePage> createState() => _OrcamentoDetalhePageState();
}

class _OrcamentoDetalhePageState extends State<OrcamentoDetalhePage> {
  late AppState _state;
  bool _emitindoPdf = false;
  bool _recarregamentoPdfPendente = false;
  bool _alterandoStatus = false;
  bool _excluindo = false;
  int _tentativasStatus = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppStateScope.read(context);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        final orcamento = _state.orcamentoPorId(widget.orcamentoId);
        final carga = _state.cargaDe(ColecaoDados.orcamentos);

        if (orcamento == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Orçamento')),
            body: carga.temDados && carga.erro == null
                ? const Center(child: Text('Orçamento não encontrado.'))
                : AvisoColecao(_state, ColecaoDados.orcamentos),
          );
        }

        final cliente = orcamento.clienteSnapshot;
        final clienteArquivado =
            _state.clientePorId(orcamento.clienteId)?.arquivado ?? false;
        final cadeiaInconsistente = _state.cadeiaInconsistente(orcamento);
        final ocupado = _emitindoPdf || _alterandoStatus || _excluindo;
        final indisponivel =
            !carga.podeGravar || orcamento.historicoInconsistente;
        final acoesPdfBloqueadas =
            ocupado || _recarregamentoPdfPendente || indisponivel;
        final theme = Theme.of(context);

        return Scaffold(
          appBar: AppBar(
            title: Text(
              _tituloOrcamento(cliente, orcamento),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: orcamento.conteudoProtegido
                    ? 'Criar revisão'
                    : 'Editar orçamento',
                icon: const Icon(Icons.edit_outlined),
                onPressed:
                    indisponivel ||
                        !_state.podeEditarOrcamento ||
                        orcamento.id == null ||
                        !orcamento.vigente ||
                        ocupado ||
                        cadeiaInconsistente
                    ? null
                    : () => _editarOrcamento(context, orcamento.id!),
              ),
              if (orcamento.podeExcluir && !cadeiaInconsistente)
                IconButton(
                  tooltip: 'Excluir orçamento',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: ocupado || indisponivel
                      ? null
                      : () => _confirmarExclusao(context, orcamento),
                ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AvisoColecao(_state, ColecaoDados.orcamentos),
                      if (orcamento.historicoInconsistente ||
                          orcamento.valoresParaRevisar)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Registro histórico a revisar',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                if (!orcamento.metadadosRevisaoValidos)
                                  const Text('Metadados de revisão inválidos'),
                                if (orcamento.valoresParaRevisar)
                                  const Text('Confira os valores registrados.'),
                                for (final problema
                                    in orcamento.problemasHistoricos)
                                  Text(problema),
                                if (!orcamento.statusConhecido &&
                                    orcamento.status.isNotEmpty)
                                  Text(
                                    'Status registrado — ${orcamento.status}',
                                  ),
                              ],
                            ),
                          ),
                        ),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final isWide = constraints.maxWidth >= 760;
                              final clienteBox = _ClienteResumo(
                                cliente: cliente,
                                arquivado: clienteArquivado,
                              );
                              final statusBox = _StatusResumo(
                                orcamento: orcamento,
                                cadeiaInconsistente: cadeiaInconsistente,
                                tentativasStatus: _tentativasStatus,
                                onStatus:
                                    ocupado ||
                                        indisponivel ||
                                        !orcamento.vigente ||
                                        cadeiaInconsistente
                                    ? null
                                    : (status) =>
                                          _atualizarStatus(orcamento, status),
                                onVisualizarPdf: acoesPdfBloqueadas
                                    ? null
                                    : () => _executarAcaoPdf(
                                        orcamento,
                                        (versao) => widget.pdfService
                                            .visualizarOrcamento(
                                              orcamento: versao,
                                            ),
                                      ),
                                onCompartilharPdf: acoesPdfBloqueadas
                                    ? null
                                    : () => _executarAcaoPdf(
                                        orcamento,
                                        (versao) => widget.pdfService
                                            .compartilharOrcamento(
                                              orcamento: versao,
                                            ),
                                      ),
                              );
                              if (isWide) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: clienteBox),
                                    const SizedBox(width: 18),
                                    SizedBox(width: 300, child: statusBox),
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  clienteBox,
                                  const SizedBox(height: 16),
                                  statusBox,
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      if (_recarregamentoPdfPendente)
                        TextButton(
                          onPressed: ocupado ? null : _tentarRecarregarPdf,
                          child: const Text('Recarregar orçamento'),
                        ),
                      if (orcamento.revisaoAnteriorId != null ||
                          !orcamento.vigente)
                        Wrap(
                          spacing: 12,
                          children: [
                            if (orcamento.revisaoAnteriorId case final id?)
                              TextButton(
                                onPressed: () => _abrirRevisao(context, id),
                                child: const Text('Ver revisão anterior'),
                              ),
                            if (orcamento.substituidoPorId case final id?)
                              TextButton(
                                onPressed: () => _abrirRevisao(context, id),
                                child: const Text('Ver próxima revisão'),
                              ),
                          ],
                        ),
                      const SizedBox(height: 16),
                      Text(
                        'Itens',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...orcamento.itens.map((item) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    _iconForTipo(item.tipo),
                                    color: const Color(0xFF2F6F63),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.descricao,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${quantidadeText(item.quantidade)} ${item.unidade} × ${formatMoney(item.valorUnitario)}',
                                        ),
                                        if ((item.observacoes ?? '')
                                            .isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'Observação interna: ${item.observacoes!}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                        if (item.detalhesParaCliente
                                            case final detalhes?) ...[
                                          const SizedBox(height: 4),
                                          Text('Detalhes no PDF: $detalhes'),
                                        ],
                                        const SizedBox(height: 4),
                                        Text(
                                          formatMoney(item.subtotal),
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w900,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 8),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            children: [
                              _TotalLinha(
                                label: 'Subtotal',
                                value: orcamento.historicoInconsistente
                                    ? '—'
                                    : formatMoney(orcamento.subtotal),
                              ),
                              _TotalLinha(
                                label: 'Desconto',
                                value: formatMoney(orcamento.desconto),
                              ),
                              const Divider(height: 24),
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    Text(
                                      'Valor final',
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    Text(
                                      orcamento.historicoInconsistente ||
                                              orcamento.valoresParaRevisar
                                          ? 'Histórico: ${formatMoney(orcamento.valorFinal)}'
                                          : formatMoney(orcamento.valorFinal),
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            color: const Color(0xFF2F6F63),
                                            fontWeight: FontWeight.w900,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (orcamento.observacoes.isNotEmpty ||
                          orcamento.observacoesParaCliente.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (orcamento.observacoes.isNotEmpty) ...[
                                  Text(
                                    'Observações internas',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(orcamento.observacoes),
                                ],
                                if (orcamento
                                    .observacoesParaCliente
                                    .isNotEmpty) ...[
                                  if (orcamento.observacoes.isNotEmpty)
                                    const SizedBox(height: 16),
                                  Text(
                                    'Observações para o cliente',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(orcamento.observacoesParaCliente),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _editarOrcamento(BuildContext context, String orcamentoId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrcamentoFormPage(orcamentoId: orcamentoId),
      ),
    );
  }

  void _abrirRevisao(BuildContext context, String id) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => OrcamentoDetalhePage(orcamentoId: id)),
    );
  }

  Future<void> _atualizarStatus(Orcamento orcamento, String? status) async {
    final id = orcamento.id;
    if (id == null ||
        status == null ||
        _alterandoStatus ||
        _emitindoPdf ||
        _excluindo) {
      return;
    }
    setState(() {
      _tentativasStatus++;
      _alterandoStatus = true;
    });
    try {
      await _state.atualizarStatusOrcamento(
        id,
        status,
        versao: orcamento.versaoEdicao,
      );
    } catch (erro) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao atualizar status: $erro')),
        );
      }
    } finally {
      if (mounted) setState(() => _alterandoStatus = false);
    }
  }

  Future<void> _executarAcaoPdf(
    Orcamento orcamento,
    Future<void> Function(Orcamento) acao,
  ) async {
    if (_emitindoPdf || _recarregamentoPdfPendente || orcamento.id == null) {
      return;
    }
    setState(() => _emitindoPdf = true);
    try {
      widget.pdfService.validarOrcamento(orcamento);
      final resultado = await _state.registrarEmissaoOrcamento(orcamento);
      if (!mounted) return;
      switch (resultado) {
        case EmissaoAutorizada(:final orcamento):
          await acao(orcamento);
        case EmissaoDivergente():
          setState(() => _recarregamentoPdfPendente = true);
          await _recarregarParaPdf();
      }
    } catch (e) {
      if (!mounted) return;
      final mensagem = switch (e) {
        PdfOrcamentoException(:final message) => message,
        OrcamentoConflito(:final mensagem) => mensagem,
        FirebaseFailure(:final message) =>
          'Falha ao registrar a emissão. $message',
        _ =>
          'Não foi possível gerar o PDF. Confira os textos do orçamento e o formato de página.',
      };
      _avisarPdf(mensagem);
    } finally {
      if (mounted) setState(() => _emitindoPdf = false);
    }
  }

  Future<void> _tentarRecarregarPdf() async {
    if (_emitindoPdf || !_recarregamentoPdfPendente) return;
    setState(() => _emitindoPdf = true);
    try {
      await _recarregarParaPdf();
    } finally {
      if (mounted) setState(() => _emitindoPdf = false);
    }
  }

  Future<void> _recarregarParaPdf() async {
    try {
      await _state.recarregarOrcamentoParaEmissao(widget.orcamentoId);
      if (!mounted) return;
      setState(() => _recarregamentoPdfPendente = false);
      if (_state.orcamentoPorId(widget.orcamentoId) != null) {
        _avisarPdf(
          'O orçamento mudou. Confira os dados atualizados e solicite o PDF novamente.',
        );
      }
    } on FirebaseFailure catch (erro) {
      if (!mounted) return;
      _avisarPdf(
        'O orçamento mudou. Não foi possível recarregar os dados. ${erro.message}',
      );
    }
  }

  void _avisarPdf(String mensagem) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensagem)));
  }

  Future<void> _confirmarExclusao(BuildContext context, Orcamento base) async {
    final id = base.id;
    if (id == null) return;
    final state = _state;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Excluir orçamento'),
          content: const Text('Remover esta proposta?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Excluir'),
            ),
          ],
        );
      },
    );

    if (confirmado == true &&
        mounted &&
        !_excluindo &&
        !_alterandoStatus &&
        !_emitindoPdf) {
      setState(() => _excluindo = true);
      try {
        await state.excluirOrcamento(id, base: base);
        if (!context.mounted) return;
        Navigator.of(context).pop();
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao excluir orçamento: $e')),
        );
      } finally {
        if (mounted) setState(() => _excluindo = false);
      }
    }
  }
}

class _ClienteResumo extends StatelessWidget {
  const _ClienteResumo({required this.cliente, required this.arquivado});

  final ClienteSnapshot? cliente;
  final bool arquivado;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Cliente',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          cliente?.nome ?? 'Dados originais do cliente não registrados.',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (arquivado) const Text('Cadastro do cliente arquivado'),
        const SizedBox(height: 8),
        if (cliente != null)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _InfoChip(icon: Icons.phone_outlined, label: cliente!.telefone),
              if ((cliente!.endereco ?? '').isNotEmpty)
                _InfoChip(
                  icon: Icons.place_outlined,
                  label: cliente!.endereco!,
                ),
            ],
          ),
      ],
    );
  }
}

class _StatusResumo extends StatelessWidget {
  const _StatusResumo({
    required this.orcamento,
    required this.cadeiaInconsistente,
    required this.tentativasStatus,
    required this.onStatus,
    required this.onVisualizarPdf,
    required this.onCompartilharPdf,
  });

  final Orcamento orcamento;
  final bool cadeiaInconsistente;
  final int tentativasStatus;
  final ValueChanged<String?>? onStatus;
  final VoidCallback? onVisualizarPdf;
  final VoidCallback? onCompartilharPdf;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey((orcamento.status, tentativasStatus)),
          initialValue: orcamento.statusConhecido ? orcamento.status : null,
          isExpanded: true,
          hint: const Text('Status a revisar'),
          decoration: const InputDecoration(labelText: 'Status'),
          items: const [
            DropdownMenuItem(value: 'em_aberto', child: Text('Em aberto')),
            DropdownMenuItem(value: 'enviado', child: Text('Enviado')),
            DropdownMenuItem(value: 'aprovado', child: Text('Aprovado')),
            DropdownMenuItem(value: 'recusado', child: Text('Recusado')),
          ],
          onChanged: onStatus,
        ),
        const SizedBox(height: 12),
        _InfoChip(
          icon: Icons.today_outlined,
          label: formatDate(orcamento.dataCriacao),
        ),
        const SizedBox(height: 8),
        _InfoChip(
          icon: Icons.tag_outlined,
          label: 'Ref. ${_idCurto(orcamento.id, 6)}',
        ),
        const SizedBox(height: 8),
        _InfoChip(
          icon: Icons.history_outlined,
          label:
              'Revisão ${orcamento.revisao} · ${cadeiaInconsistente
                  ? 'Vínculos a revisar'
                  : orcamento.vigente
                  ? 'Vigente'
                  : 'Substituída'}',
        ),
        const SizedBox(height: 8),
        _InfoChip(
          icon: Icons.event_available_outlined,
          label: 'Validade: ${orcamento.validadeDias} dias',
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onVisualizarPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Visualizar PDF'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onCompartilharPdf,
            icon: const Icon(Icons.share_outlined),
            label: const Text('Compartilhar PDF'),
          ),
        ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F4EF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE4DED4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Flexible(child: Text(label)),
        ],
      ),
    );
  }
}

class _TotalLinha extends StatelessWidget {
  const _TotalLinha({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

IconData _iconForTipo(String tipo) {
  return switch (tipo) {
    'produto' => Icons.inventory_2_outlined,
    'servico' => Icons.handyman_outlined,
    _ => Icons.edit_note_outlined,
  };
}

String _idCurto(String? id, int tamanho) {
  if (id == null || id.isEmpty) return '---';
  final limite = id.length < tamanho ? id.length : tamanho;
  return id.substring(0, limite).toUpperCase();
}

String _tituloOrcamento(ClienteSnapshot? cliente, Orcamento orcamento) {
  if (cliente != null) return 'Orçamento - ${cliente.nome}';
  return 'Orçamento de ${formatDate(orcamento.dataCriacao)}';
}

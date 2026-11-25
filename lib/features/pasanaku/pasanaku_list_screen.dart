import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/pasanaku.dart';
import '../../core/share/collection_message.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'pasanaku_providers.dart';

/// Primera ronda con la cuota sin pagar (la más antigua), o `null`.
PasanakuRound? nextQuotaRound(List<PasanakuRound> rounds) {
  for (final r in rounds) {
    if (!r.paid) return r;
  }
  return null;
}

/// Mi ronda de cobro si todavía no cobré, o `null`.
PasanakuRound? myPendingCollection(PasanakuGroup g, List<PasanakuRound> rounds) {
  for (final r in rounds) {
    if (r.roundNumber == g.myTurn && !r.collected) return r;
  }
  return null;
}

String shortDay(DateTime utc) =>
    DateFormat('EEE d MMM', 'es_BO').format(utc.toLocal());

/// Cuaderno de pasanaku. Opcional: no aparece nada hasta crear uno.
class PasanakuListScreen extends ConsumerWidget {
  const PasanakuListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(pasanakuGroupsProvider);
    final archived = ref.watch(pasanakuArchivedProvider).value ?? const [];
    final tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(title: const Text('Pasanaku')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('pasanaku-nuevo'),
        onPressed: () => context.push('/cuenta/pasanaku/nuevo'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo pasanaku'),
      ),
      body: groups.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(
          child: Text('No se pudo abrir el cuaderno. Cierra y vuelve a abrir.'),
        ),
        data: (list) => ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context, extra: 88)),
          children: [
            const _Disclaimer(),
            const SizedBox(height: 16),
            if (list.isEmpty && archived.isEmpty)
              Container(
                key: const ValueKey('pasanaku-vacio'),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: tokens.chipFill,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tokens.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aún no anotas ningún pasanaku',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: tokens.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Anota cuántas personas son, la cuota y tu turno. Bitácora '
                      'calcula cuándo te toca pagar y cuándo cobrar, y te avisa.',
                      style: TextStyle(color: tokens.mutedText),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(44, 48)),
                      onPressed: () => context.push('/cuenta/pasanaku/nuevo'),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Anotar mi pasanaku'),
                    ),
                  ],
                ),
              ),
            for (final g in list) _GroupCard(group: g),
            if (archived.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Archivados',
                style: TextStyle(fontWeight: FontWeight.w800, color: tokens.text),
              ),
              const SizedBox(height: 8),
              for (final g in archived) _GroupCard(group: g),
            ],
          ],
        ),
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 20, color: tokens.mutedText),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            pasanakuDisclaimer,
            key: const ValueKey('pasanaku-aviso'),
            style: TextStyle(color: tokens.mutedText),
          ),
        ),
      ],
    );
  }
}

/// El mismo aviso, para reusarlo en el detalle.
class PasanakuDisclaimer extends StatelessWidget {
  const PasanakuDisclaimer({super.key});

  @override
  Widget build(BuildContext context) => const _Disclaimer();
}

class _GroupCard extends ConsumerWidget {
  const _GroupCard({required this.group});

  final PasanakuGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final rounds = ref.watch(pasanakuRoundsProvider(group.id)).value ?? const [];
    final quota = nextQuotaRound(rounds);
    final collect = myPendingCollection(group, rounds);
    final today = DateTime.now();
    final overdue = quota != null &&
        DateTime(today.year, today.month, today.day)
            .isAfter(quota.date.toLocal());
    final freq = PasanakuFrequency.fromCode(group.frequency);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        key: ValueKey('pasanaku-${group.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/cuenta/pasanaku/${group.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                group.name,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 4),
              Text(
                '${group.participants} personas · ${freq.adjective} · cuota '
                '${plainMoney(group.quotaCents, group.currency)}',
                style: TextStyle(color: tokens.mutedText),
              ),
              const SizedBox(height: 10),
              if (rounds.isNotEmpty && quota == null)
                Text('Pagaste todas tus cuotas', style: TextStyle(color: tokens.income))
              else if (quota != null)
                Text(
                  overdue
                      ? 'Cuota atrasada: ronda ${quota.roundNumber} · ${shortDay(quota.date)}'
                      : 'Próxima cuota: ronda ${quota.roundNumber} · ${shortDay(quota.date)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: overdue ? tokens.warning : tokens.text,
                  ),
                ),
              if (collect != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Te toca cobrar: ronda ${collect.roundNumber} · '
                  '${shortDay(collect.date)} · '
                  '${plainMoney(pasanakuPot(group.quotaCents, group.participants), group.currency)}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: tokens.income),
                ),
              ] else if (rounds.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('Ya cobraste tu turno', style: TextStyle(color: tokens.mutedText)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

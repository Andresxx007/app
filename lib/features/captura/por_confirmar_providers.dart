import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/capture/capture_providers.dart';
import '../../core/db/database.dart';
import '../finanzas/data/bank_yield_service.dart';
import '../finanzas/providers.dart';

/// Interés mensual de una cuenta de banco, esperando confirmación.
class InterestProposal {
  const InterestProposal({required this.account, required this.proposal});
  final Account account;
  final YieldProposal proposal;
}

/// Propuestas de interés de las cuentas con interés activado. Nada se registra
/// hasta que el usuario lo acepta en «Por confirmar».
final interestProposalsProvider =
    FutureProvider<List<InterestProposal>>((ref) async {
  final balances = await ref.watch(accountsProvider.future);
  final service = await ref.watch(bankYieldServiceProvider.future);
  final now = DateTime.now();
  final out = <InterestProposal>[];
  for (final b in balances) {
    final a = b.account;
    if (a.type != 'bank' || !a.yieldEnabled) continue;
    final p = await service.pendingFor(a, now);
    if (p != null) out.add(InterestProposal(account: a, proposal: p));
  }
  return out;
});

/// Todo lo que espera confirmación: pagos capturados e intereses.
final porConfirmarCountProvider = Provider<int>((ref) {
  final pays = ref.watch(pendingProposalsProvider).asData?.value.length ?? 0;
  final interest = ref.watch(interestProposalsProvider).asData?.value.length ?? 0;
  return pays + interest;
});

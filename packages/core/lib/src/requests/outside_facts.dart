import 'package:jellyfin_api/jellyfin_api.dart';

import 'outside_item.dart';
import 'requests.dart';
import 'seerr_client.dart';
import 'standing.dart';

/// What there is to say about a film or series outside to someone, and how much more of its kind they may ask for.
typedef OutsideFacts = ({OutsideTitle title, SeerrPerson me, Allowance allowance});

extension FactsOutside on Requests {
  /// See [getTitle] for what is [shown].
  Future<OutsideFacts> getFacts(BaseItemDto item, {OutsideTitle? shown}) async {
    final asked = getAllowance(item.outside!.kind);
    final OutsideTitle title;
    final Allowance allowance;
    try {
      title = await getTitle(item, shown: shown);
    } finally {
      // Also finish the other half of a failed refresh before trying again.
      allowance = await asked;
    }
    return _complete(title, allowance);
  }

  /// The same for a film or series of ours. Null when there can be nothing more to ask for.
  Future<OutsideFacts?> getOwnFacts(BaseItemDto ours) async {
    // For most films there is nothing to ask for, so those wait for their title first.
    final asked = ours.type == BaseItemKind.series ? getAllowance(OutsideKind.series) : null;
    final title = await getOutside(ours);
    return title == null ? null : _complete(title, await (asked ?? getAllowance(OutsideKind.film)));
  }

  OutsideFacts _complete(OutsideTitle title, Allowance allowance) => switch (person) {
    final me? => (title: title, me: me, allowance: allowance),
    // Signed out meanwhile.
    null => throw const SeerrRefused(Refusal.signedOut),
  };
}

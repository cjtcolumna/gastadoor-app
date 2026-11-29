import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';

/// Whether the amounts on Home's green card are showing. They start hidden.
/// Nothing is saved on the device, so every fresh start of the app is hidden
/// again.
final netWorthShownProvider = NotifierProvider<NetWorthShownNotifier, bool>(
  NetWorthShownNotifier.new,
);

class NetWorthShownNotifier extends Notifier<bool> {
  @override
  bool build() {
    // Runs again, which hides the amounts, when someone signs out or a
    // different person signs in. Only the user's id is watched.
    ref.watch(currentUserProvider.select((user) => user.value?.id));
    return false;
  }

  void toggle() => state = !state;
}

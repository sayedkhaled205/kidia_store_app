import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/presentation/providers/auth_providers.dart';
import 'push_notification_service.dart';

/// Auth restoration is shared with the app; push never blocks Home rendering.
class PushIdentityHost extends ConsumerWidget {
  const PushIdentityHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      ref.listen(authControllerProvider, (_, next) {
        if (!next.isLoading && !next.hasError) {
          _syncIdentity(context, ref);
        }
      });
      _syncIdentity(context, ref);
    }
    return child;
  }

  void _syncIdentity(BuildContext context, WidgetRef ref) {
    void sync() {
      if (!context.mounted) return;
      // Read the current owner, not a session captured before a queued frame.
      final auth = ref.read(authControllerProvider);
      if (!auth.isLoading && !auth.hasError) {
        ref
            .read(pushNotificationServiceProvider)
            .setIdentity(auth.value?.token);
      }
    }

    // Invalidating a visible notice can rebuild an ancestor of this host.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => sync());
    } else {
      sync();
    }
  }
}

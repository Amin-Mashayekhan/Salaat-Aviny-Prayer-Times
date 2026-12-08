import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:owghat_lib/src/core/platform/app_notifier.dart';
import 'package:owghat_lib/src/core/platform/platform_providers.dart';
import 'package:owghat_lib/src/features/azan/application/azan_playback.dart';
import 'package:owghat_lib/src/features/notifications/application/notice_texts.dart';
import 'package:owghat_lib/src/features/window/application/window_controller.dart';

/// Carries out the buttons of notifications: Stop silences the azan (or the
/// alert), and clicking a toast opens the window. Reading the provider
/// starts it.
final notificationActionRouterProvider = Provider<void>((ref) {
  final subscription = ref.read(appNotifierProvider).actions.listen((action) {
    switch (action.kind) {
      case NotificationActionKind.stop:
        // The toast of an alert can still be on screen when an azan has
        // taken over the sound; its Stop must not silence the azan.
        final playing = ref.read(azanPlaybackProvider).prayer;
        final staleAlertStop =
            action.tag == NoticeTexts.timeAlertTag &&
            (playing?.hasAzan ?? false);
        if (!staleAlertStop) {
          unawaited(ref.read(azanPlaybackProvider.notifier).stop());
        }
      case NotificationActionKind.open:
        unawaited(ref.read(windowControllerProvider).show());
    }
  });
  ref.onDispose(() => unawaited(subscription.cancel()));
});

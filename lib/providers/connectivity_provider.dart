import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the device currently has a network connection.
///
/// `connectivity_plus` was already a dependency but nothing used it, so the app
/// had no idea whether it was online. That is why losing signal produced
/// "Can't reach Konvo" with a Retry button over a perfectly good local copy of
/// every conversation — the app could not tell a real failure from being on a
/// train.
///
/// This reports the *interface*, not reachability: connected to Wi-Fi that has
/// no route to the internet still reads as online. That is the right trade
/// here. It is used to explain a state the user is already in, never to decide
/// whether to attempt a request — Firestore's own offline queue handles that,
/// and it is far better at it than a reachability check would be.
final connectivityProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();

  bool isOnline(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  yield isOnline(await connectivity.checkConnectivity());

  yield* connectivity.onConnectivityChanged.map(isOnline);
});

/// Convenience: false only when we positively know the device is offline.
///
/// While the check is still in flight this reports online, so the UI does not
/// flash an offline banner on every launch.
final isOfflineProvider = Provider<bool>((ref) {
  return ref.watch(connectivityProvider).maybeWhen(
        data: (online) => !online,
        orElse: () => false,
      );
});

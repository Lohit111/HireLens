import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/services/network_client.dart';

final networkClientProvider = Provider<NetworkClient>((ref) {
  final client = NetworkClient();
  ref.onDispose(client.dispose);
  return client;
});

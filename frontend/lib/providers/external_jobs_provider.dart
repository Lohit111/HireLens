import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'network_client_provider.dart';

final externalJobsProvider =
    FutureProvider.autoDispose<List<String>>((ref) async {
  final response =
      await ref.watch(networkClientProvider).get('/background/external-jobs');
  return List<String>.unmodifiable(response as List);
}, retry: (_, __) => null);

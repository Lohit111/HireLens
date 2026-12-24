import 'package:hirelens/services/network_client.dart';

/// The list endpoints return a short page when the last item is reached.
Future<List<T>> fetchPages<T>(
  NetworkClient client,
  String path,
  T Function(Map<String, dynamic>) fromJson,
) async {
  const limit = 100;
  final separator = path.contains('?') ? '&' : '?';
  final items = <T>[];
  while (true) {
    final page =
        await client.get('$path${separator}limit=$limit&offset=${items.length}')
            as List;
    items.addAll(page.cast<Map<String, dynamic>>().map(fromJson));
    if (page.length < limit) return items;
  }
}

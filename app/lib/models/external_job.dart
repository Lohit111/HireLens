class ExternalJob {
  ExternalJob.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      link = json['link'] as String,
      postedOn = DateTime.tryParse(json['posted_on'] ?? ''),
      description = (json['description'] as String? ?? '').trim() {
    _readFields(json['other_blob'] ?? {});
  }

  final String id;
  final String link;
  final String description;
  final DateTime? postedOn;
  final Map<String, String> fields = {};

  void _readFields(Map data) {
    for (final entry in data.entries) {
      final key =
          entry.key.toString().replaceAll('_', ' ').toLowerCase().trim();
      final value = entry.value;
      if (key.isEmpty || value == null || value == 'unknown') continue;
      if (key == 'enrichment' && value is Map) {
        _readFields(value);
        continue;
      }
      if (const {
        'url',
        'link',
        'description',
        'date posted',
        'posted on',
        'id',
        'external id',
        'company slug',
        'first seen',
        'last seen',
        'missed runs',
        'notified',
        'closed at',
        'enriched at',
        'model',
        'version',
      }.contains(key)) {
        continue;
      }
      final text = _display(value);
      if (text.isNotEmpty) fields[key] = text;
    }
  }

  static String _display(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'Yes' : 'No';
    if (value is List) {
      return value.map(_display).where((s) => s.isNotEmpty).join(', ');
    }
    if (value is Map) {
      return value.entries
          .map((e) => '${e.key}: ${_display(e.value)}')
          .join('\n');
    }
    return value.toString().trim();
  }

  String get title =>
      fields['title'] ??
      fields['job title'] ??
      fields['role'] ??
      fields['position'] ??
      host;
  String get host => Uri.tryParse(link)?.host ?? 'External job';
  String get subtitle => [
    fields['company'] ?? fields['company name'] ?? fields['employer'],
    fields['location'] ?? fields['locations'] ?? fields['job location'],
  ].whereType<String>().join(' · ');

  Iterable<MapEntry<String, String>> get details => fields.entries.where(
    (e) =>
        !const {
          'title',
          'job title',
          'role',
          'position',
          'company',
          'company name',
          'employer',
          'location',
          'locations',
          'job location',
        }.contains(e.key),
  );
}

class JobApplication {
  const JobApplication({
    required this.id,
    required this.status,
    required this.token,
  });

  final String token;

  final String id;
  final String status;
}

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/free_number.dart';
import 'api_exception.dart';

/// One answer of the service: a country's numbers, and the messages of one.
typedef FreeListing = ({
  List<int> countries,

  /// International numbers without the plus sign, by local number.
  Map<String, String> numbers,

  /// The country and number that [messages] belong to.
  int country,
  String number,
  List<FreeSms> messages,
});

/// Reads the public numbers of OnlineSIM. Its getFreeList method is open to
/// everyone and needs no key.
class FreeNumberClient {
  final http.Client _httpClient;

  FreeNumberClient(this._httpClient);

  /// The numbers of [country] with the messages of [number], or of the
  /// country's first number. Something unknown is replaced by the service, so
  /// the answer says what it is about.
  Future<FreeListing> getListing({int? country, String? number}) async {
    final uri = Uri.https(AppConfig.freeNumberHost, '/api/getFreeList', {
      'lang': 'en',
      'count': '50',
      if (country != null) 'country': '$country',
      if (number != null) 'number': number,
    });
    final http.Response response;
    try {
      response =
          await _httpClient.get(uri).timeout(AppConfig.timeoutDuration);
    } catch (_) {
      throw const ApiException(
        'Could not reach the service. Check your connection.',
      );
    }
    if (response.statusCode != 200) {
      throw ApiException(
        response.statusCode == 429
            ? 'Too many requests. Wait a moment and try again.'
            : 'Free numbers are unavailable right now.',
        response.statusCode,
      );
    }
    try {
      final data = json.decode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      ) as Map;
      final messages = data['messages'] as Map;
      final numbers = data['numbers'];
      return (
        countries: [
          for (final item in data['countries'] as List)
            if (int.tryParse('${item['country']}') case final code?) code,
        ],
        // An empty result arrives as a list instead of a map.
        numbers: {
          if (numbers is Map)
            for (final MapEntry(:key, :value) in numbers.entries)
              if (value is Map && value['is_archive'] != true)
                '$key': '${value['full_number']}',
        },
        country: int.tryParse('${messages['country']}') ?? 0,
        number: '${messages['number']}',
        messages: [
          for (final item in messages['data'] as List)
            FreeSms.fromJson(item as Map),
        ],
      );
    } catch (_) {
      throw const ApiException('The service sent an invalid response.');
    }
  }
}

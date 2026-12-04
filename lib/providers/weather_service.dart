import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:arclauncher/providers/settings_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// How often the current conditions are refreshed while the weather widget is
/// enabled.
const Duration weatherRefreshInterval = Duration(minutes: 30);

/// A place returned by the city search.
class WeatherCity {
  final String name;
  final String? region;
  final String? country;
  final double latitude;
  final double longitude;

  const WeatherCity({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.region,
    this.country,
  });

  factory WeatherCity.fromJson(Map<String, dynamic> json) => WeatherCity(
        name: json['name'] as String,
        region: json['admin1'] as String?,
        country: json['country'] as String?,
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
      );

  /// "Córdoba, Córdoba, Argentina": enough to tell homonymous cities apart.
  String get label {
    final parts = <String>[name];
    if (region != null && region!.isNotEmpty && region != name) parts.add(region!);
    if (country != null && country!.isNotEmpty) parts.add(country!);
    return parts.join(', ');
  }
}

/// Current conditions. The temperature is always stored in Celsius and
/// converted when displayed, so switching units needs no new request.
class WeatherReading {
  final double temperatureCelsius;

  /// WMO weather interpretation code, see https://open-meteo.com/en/docs.
  final int weatherCode;
  final bool isDay;
  final DateTime fetchedAt;

  const WeatherReading({
    required this.temperatureCelsius,
    required this.weatherCode,
    required this.isDay,
    required this.fetchedAt,
  });

  double temperatureIn(String unit) =>
      unit == WEATHER_UNIT_FAHRENHEIT ? temperatureCelsius * 9 / 5 + 32 : temperatureCelsius;
}

/// Current weather for the city chosen in the settings, from Open-Meteo
/// (open-meteo.com): free and keyless, like the Openverse slideshow source.
class WeatherService extends ChangeNotifier {
  static const String _forecastHost = 'api.open-meteo.com';
  static const String _geocodingHost = 'geocoding-api.open-meteo.com';

  final SettingsService _settings;
  final http.Client _client;
  final Duration _refreshInterval;

  Timer? _timer;
  WeatherReading? _reading;
  String? _readingKey;
  String? _activeKey;
  int _requestId = 0;
  bool _disposed = false;

  WeatherService(
    this._settings, {
    http.Client? client,
    Duration refreshInterval = weatherRefreshInterval,
  })  : _client = client ?? http.Client(),
        _refreshInterval = refreshInterval {
    _settings.addListener(_onSettingsChanged);
    _onSettingsChanged();
  }

  /// Latest reading for the configured city, null until the first one arrives
  /// or when the widget is disabled / has no city.
  WeatherReading? get reading => _reading;

  String? get _currentKey {
    final lat = _settings.weatherLatitude;
    final lon = _settings.weatherLongitude;
    if (!_settings.showWeatherInStatusBar || lat == null || lon == null) return null;
    return '$lat,$lon';
  }

  void _onSettingsChanged() {
    final key = _currentKey;
    if (key == _activeKey) return;
    _activeKey = key;
    _timer?.cancel();
    _timer = null;
    _requestId++; // drop any response for the previous city

    if (key == null) {
      if (_reading != null) {
        _reading = null;
        _readingKey = null;
        notifyListeners();
      }
      return;
    }

    if (_readingKey != key && _reading != null) {
      // Never show the old city's temperature under the new city's name.
      _reading = null;
      _readingKey = null;
      notifyListeners();
    }
    _timer = Timer.periodic(_refreshInterval, (_) => refresh());
    refresh();
  }

  /// Refreshes only when the last reading is older than the refresh interval.
  /// Used when the launcher comes back to the foreground.
  Future<void> refreshIfStale() async {
    final reading = _reading;
    if (_activeKey == null) return;
    if (reading != null && DateTime.now().difference(reading.fetchedAt) < _refreshInterval) return;
    await refresh();
  }

  Future<void> refresh() async {
    final key = _activeKey;
    final lat = _settings.weatherLatitude;
    final lon = _settings.weatherLongitude;
    if (key == null || lat == null || lon == null) return;

    final requestId = ++_requestId;
    try {
      final uri = Uri.https(_forecastHost, '/v1/forecast', {
        'latitude': lat.toString(),
        'longitude': lon.toString(),
        'current': 'temperature_2m,weather_code,is_day',
        'temperature_unit': 'celsius',
        'timezone': 'auto',
      });
      final response = await _client.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return;

      final current = (jsonDecode(response.body) as Map<String, dynamic>)['current'] as Map<String, dynamic>;
      final reading = WeatherReading(
        temperatureCelsius: (current['temperature_2m'] as num).toDouble(),
        weatherCode: (current['weather_code'] as num).toInt(),
        isDay: (current['is_day'] as num?)?.toInt() != 0,
        fetchedAt: DateTime.now(),
      );

      // Settings changed (or a newer request started) while waiting.
      if (_disposed || requestId != _requestId || key != _activeKey) return;
      _reading = reading;
      _readingKey = key;
      notifyListeners();
    } catch (e) {
      // Offline or the provider is down: keep showing the last reading.
      debugPrint("Weather refresh failed: $e");
    }
  }

  /// Looks up cities by name. Throws on network or parsing errors so the
  /// caller can tell "no results" from "couldn't search".
  Future<List<WeatherCity>> searchCities(String query, {String? languageCode}) async {
    final name = query.trim();
    if (name.isEmpty) return const [];

    final uri = Uri.https(_geocodingHost, '/v1/search', {
      'name': name,
      'count': '8',
      'language': languageCode ?? _deviceLanguage(),
      'format': 'json',
    });
    final response = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw HttpException('Geocoding request failed (${response.statusCode})', uri: uri);
    }

    // No match: the API omits "results" instead of returning an empty list.
    final results = (jsonDecode(response.body) as Map<String, dynamic>)['results'] as List<dynamic>? ?? const [];
    return results.map((item) => WeatherCity.fromJson(item as Map<String, dynamic>)).toList();
  }

  static String _deviceLanguage() {
    final code = Platform.localeName.split(RegExp(r'[_-]')).first;
    return code.isEmpty ? 'en' : code;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _settings.removeListener(_onSettingsChanged);
    _client.close();
    super.dispose();
  }
}

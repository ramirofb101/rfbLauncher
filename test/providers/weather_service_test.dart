import 'dart:convert';

import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/weather_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  late SettingsService settings;
  late List<Uri> requests;
  WeatherService? service;

  http.Client clientReturning(Map<String, dynamic> Function(Uri uri) body) {
    return MockClient((request) async {
      requests.add(request.url);
      return http.Response(jsonEncode(body(request.url)), 200);
    });
  }

  Map<String, dynamic> forecast(Uri uri) => {
        'current': {'temperature_2m': 21.4, 'weather_code': 3, 'is_day': 1},
      };

  setUp(() async {
    SharedPreferencesStorePlatform.instance = InMemorySharedPreferencesStore.empty();
    settings = SettingsService(await SharedPreferences.getInstance());
    requests = [];
    service = null;
  });

  tearDown(() => service?.dispose());

  test('settings default to Celsius with the weather widget off', () {
    expect(settings.showWeatherInStatusBar, isFalse);
    expect(settings.weatherUnit, WEATHER_UNIT_CELSIUS);
    expect(settings.weatherCityName, isNull);
  });

  test('settings store the city and the unit', () async {
    await settings.setWeatherLocation('Buenos Aires', -34.61, -58.38);
    await settings.setWeatherUnit(WEATHER_UNIT_FAHRENHEIT);

    expect(settings.weatherCityName, 'Buenos Aires');
    expect(settings.weatherLatitude, -34.61);
    expect(settings.weatherLongitude, -58.38);
    expect(settings.weatherUnit, WEATHER_UNIT_FAHRENHEIT);
  });

  test('does not call the network while the widget is disabled', () async {
    await settings.setWeatherLocation('Buenos Aires', -34.61, -58.38);
    service = WeatherService(settings, client: clientReturning(forecast));
    await pumpEventQueue();

    expect(requests, isEmpty);
    expect(service!.reading, isNull);
  });

  test('does not call the network without a city', () async {
    await settings.setShowWeatherInStatusBar(true);
    service = WeatherService(settings, client: clientReturning(forecast));
    await pumpEventQueue();

    expect(requests, isEmpty);
  });

  test('fetches the current conditions once a city is set and the widget enabled', () async {
    service = WeatherService(settings, client: clientReturning(forecast));
    await settings.setWeatherLocation('Buenos Aires', -34.61, -58.38);
    await settings.setShowWeatherInStatusBar(true);
    await pumpEventQueue();

    expect(requests, hasLength(1));
    expect(requests.single.host, 'api.open-meteo.com');
    expect(requests.single.queryParameters['latitude'], '-34.61');
    expect(requests.single.queryParameters['longitude'], '-58.38');

    final reading = service!.reading!;
    expect(reading.temperatureCelsius, 21.4);
    expect(reading.weatherCode, 3);
    expect(reading.isDay, isTrue);
  });

  test('converts to Fahrenheit without a new request', () async {
    service = WeatherService(settings, client: clientReturning(forecast));
    await settings.setWeatherLocation('Buenos Aires', -34.61, -58.38);
    await settings.setShowWeatherInStatusBar(true);
    await pumpEventQueue();

    await settings.setWeatherUnit(WEATHER_UNIT_FAHRENHEIT);
    await pumpEventQueue();

    expect(requests, hasLength(1));
    expect(service!.reading!.temperatureIn(WEATHER_UNIT_CELSIUS), closeTo(21.4, 0.001));
    expect(service!.reading!.temperatureIn(WEATHER_UNIT_FAHRENHEIT), closeTo(70.52, 0.001));
  });

  test('changing the city drops the old reading and fetches the new one', () async {
    service = WeatherService(settings, client: clientReturning(forecast));
    await settings.setWeatherLocation('Buenos Aires', -34.61, -58.38);
    await settings.setShowWeatherInStatusBar(true);
    await pumpEventQueue();
    expect(service!.reading, isNotNull);

    await settings.setWeatherLocation('Madrid', 40.42, -3.70);
    await pumpEventQueue();

    expect(requests, hasLength(2));
    expect(requests.last.queryParameters['latitude'], '40.42');
  });

  test('disabling the widget clears the reading', () async {
    service = WeatherService(settings, client: clientReturning(forecast));
    await settings.setWeatherLocation('Buenos Aires', -34.61, -58.38);
    await settings.setShowWeatherInStatusBar(true);
    await pumpEventQueue();
    expect(service!.reading, isNotNull);

    await settings.setShowWeatherInStatusBar(false);
    await pumpEventQueue();

    expect(service!.reading, isNull);
  });

  test('keeps the last reading when a refresh fails', () async {
    var fail = false;
    final client = MockClient((request) async {
      if (fail) return http.Response('error', 500);
      return http.Response(jsonEncode(forecast(request.url)), 200);
    });
    service = WeatherService(settings, client: client);
    await settings.setWeatherLocation('Buenos Aires', -34.61, -58.38);
    await settings.setShowWeatherInStatusBar(true);
    await pumpEventQueue();

    fail = true;
    await service!.refresh();

    expect(service!.reading!.temperatureCelsius, 21.4);
  });

  test('searchCities parses the geocoding response', () async {
    service = WeatherService(
      settings,
      client: clientReturning((uri) => {
            'results': [
              {
                'name': 'Córdoba',
                'admin1': 'Córdoba',
                'country': 'Argentina',
                'latitude': -31.4135,
                'longitude': -64.18105,
              },
              {
                'name': 'Córdoba',
                'admin1': 'Andalucía',
                'country': 'España',
                'latitude': 37.89155,
                'longitude': -4.77275,
              },
            ],
          }),
    );

    final cities = await service!.searchCities('Córdoba', languageCode: 'es');

    expect(requests.single.host, 'geocoding-api.open-meteo.com');
    expect(requests.single.queryParameters['name'], 'Córdoba');
    expect(requests.single.queryParameters['language'], 'es');
    expect(cities, hasLength(2));
    expect(cities.first.label, 'Córdoba, Argentina');
    expect(cities.last.label, 'Córdoba, Andalucía, España');
    expect(cities.last.latitude, 37.89155);
  });

  test('searchCities returns an empty list when nothing matches', () async {
    service = WeatherService(settings, client: clientReturning((uri) => {'generationtime_ms': 0.5}));

    expect(await service!.searchCities('zzzzzz', languageCode: 'es'), isEmpty);
  });

  test('searchCities throws when the request fails', () async {
    service = WeatherService(settings, client: MockClient((_) async => http.Response('nope', 503)));

    await expectLater(service!.searchCities('Madrid', languageCode: 'es'), throwsA(isA<Exception>()));
  });
}

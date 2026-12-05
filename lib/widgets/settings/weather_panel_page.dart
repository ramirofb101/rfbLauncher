import 'package:arclauncher/l10n/app_localizations.dart';
import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/weather_service.dart';
import 'package:arclauncher/widgets/rounded_switch_list_tile.dart';
import 'package:arclauncher/widgets/settings/focusable_settings_tile.dart';
import 'package:arclauncher/widgets/settings/settings_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Status bar weather settings: on/off, city and temperature units.
class WeatherPanelPage extends StatelessWidget {
  static const String routeName = "weather_panel";

  const WeatherPanelPage({super.key});

  Future<void> _chooseCity(BuildContext context, SettingsService settings) async {
    final localizations = AppLocalizations.of(context)!;
    final weatherService = Provider.of<WeatherService>(context, listen: false);

    final query = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        insetPadding: const EdgeInsets.only(bottom: 120),
        contentPadding: const EdgeInsets.all(24),
        title: Text(localizations.weatherSearchCity),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(localizations.weatherSearchCityHelp),
          ),
          TextFormField(
            autofocus: true,
            initialValue: settings.weatherCityName ?? '',
            keyboardType: TextInputType.text,
            onFieldSubmitted: (value) => Navigator.of(context).pop(value),
          ),
        ],
      ),
    );
    if (query == null || query.trim().isEmpty || !context.mounted) return;

    List<WeatherCity> cities;
    try {
      cities = await weatherService.searchCities(query);
    } catch (_) {
      if (context.mounted) await _showMessage(context, localizations.weatherSearchFailed);
      return;
    }
    if (!context.mounted) return;
    if (cities.isEmpty) {
      await _showMessage(context, localizations.weatherCityNotFound);
      return;
    }

    final city = await showDialog<WeatherCity>(
      context: context,
      builder: (context) => SimpleDialog(
        insetPadding: const EdgeInsets.only(bottom: 40),
        title: Text(localizations.weatherSelectCity),
        children: [
          for (var i = 0; i < cities.length; i++)
            ListTile(
              autofocus: i == 0,
              onTap: () => Navigator.of(context).pop(cities[i]),
              title: Text(cities[i].label),
            ),
        ],
      ),
    );
    if (city == null) return;

    await settings.setWeatherLocation(city.name, city.latitude, city.longitude);
    // Picking a city means the person wants to see the weather.
    if (!settings.showWeatherInStatusBar) {
      await settings.setShowWeatherInStatusBar(true);
    }
  }

  Future<void> _showMessage(BuildContext context, String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => SimpleDialog(
        insetPadding: const EdgeInsets.only(bottom: 120),
        contentPadding: const EdgeInsets.all(24),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(message),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context)!;

    return Consumer<SettingsService>(
      builder: (context, settings, _) {
        return Column(
          children: [
            SettingsPageHeader(title: localizations.weather),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  RoundedSwitchListTile(
                    autofocus: true,
                    value: settings.showWeatherInStatusBar,
                    onChanged: (value) => settings.setShowWeatherInStatusBar(value),
                    title: Text(localizations.weather, style: Theme.of(context).textTheme.bodyMedium),
                    secondary: const Icon(Icons.wb_sunny_outlined),
                  ),
                  FocusableSettingsTile(
                    leading: const Icon(Icons.location_city),
                    title: Text(localizations.weatherCity, style: Theme.of(context).textTheme.bodyMedium),
                    trailing: Text(settings.weatherCityName ?? localizations.weatherCityNotSet),
                    onPressed: () => _chooseCity(context, settings),
                  ),
                  const SettingsSectionDivider(),
                  _unitTile(context, settings, localizations.weatherCelsius, WEATHER_UNIT_CELSIUS),
                  _unitTile(context, settings, localizations.weatherFahrenheit, WEATHER_UNIT_FAHRENHEIT),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _unitTile(BuildContext context, SettingsService settings, String label, String value) {
    final isSelected = settings.weatherUnit == value;
    return FocusableSettingsTile(
      frameLeading: false,
      leading: Icon(
        isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: isSelected ? Theme.of(context).colorScheme.secondary : Colors.grey,
      ),
      title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      onPressed: () => settings.setWeatherUnit(value),
    );
  }
}

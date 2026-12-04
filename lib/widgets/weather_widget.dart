import 'package:arclauncher/providers/settings_service.dart';
import 'package:arclauncher/providers/weather_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Status bar weather: condition icon, temperature in the chosen unit and the
/// city name. Refreshes when the launcher returns to the foreground.
class WeatherWidget extends StatefulWidget {
  final TextStyle textStyle;

  const WeatherWidget({super.key, required this.textStyle});

  @override
  State<WeatherWidget> createState() => _WeatherWidgetState();
}

class _WeatherWidgetState extends State<WeatherWidget> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<WeatherService>().refreshIfStale();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<WeatherService, SettingsService>(
      builder: (context, weather, settings, _) {
        final reading = weather.reading;
        final unit = settings.weatherUnit;
        final symbol = unit == WEATHER_UNIT_FAHRENHEIT ? 'F' : 'C';
        final temperature = reading == null ? '--' : reading.temperatureIn(unit).round().toString();
        final city = settings.weatherCityName;
        final shadows = widget.textStyle.shadows;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              reading == null ? Icons.cloud_queue : weatherIconFor(reading.weatherCode, reading.isDay),
              size: (widget.textStyle.fontSize ?? 20) + 2,
              color: widget.textStyle.color,
              shadows: shadows,
            ),
            const SizedBox(width: 6),
            Text('$temperature°$symbol', style: widget.textStyle.copyWith(fontWeight: FontWeight.bold)),
            if (city != null && city.isNotEmpty) ...[
              const SizedBox(width: 8),
              // A long name must not push the clock off the bar.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  city,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: widget.textStyle.copyWith(
                    fontSize: (widget.textStyle.fontSize ?? 20) - 4,
                    color: widget.textStyle.color?.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Maps a WMO weather code (as returned by Open-Meteo) to a Material icon.
IconData weatherIconFor(int code, bool isDay) {
  switch (code) {
    case 0:
    case 1:
      return isDay ? Icons.wb_sunny : Icons.nightlight_round;
    case 2:
      return isDay ? Icons.wb_cloudy : Icons.cloud;
    case 3:
      return Icons.cloud;
    case 45:
    case 48:
      return Icons.foggy;
    case 51:
    case 53:
    case 55:
    case 56:
    case 57:
      return Icons.grain;
    case 61:
    case 63:
    case 65:
    case 66:
    case 67:
    case 80:
    case 81:
    case 82:
      return Icons.water_drop;
    case 71:
    case 73:
    case 75:
    case 77:
    case 85:
    case 86:
      return Icons.ac_unit;
    case 95:
    case 96:
    case 99:
      return Icons.thunderstorm;
    default:
      return Icons.cloud_queue;
  }
}

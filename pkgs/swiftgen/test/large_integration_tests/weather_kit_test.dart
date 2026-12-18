// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('mac-os')
@Timeout(Duration(minutes: 5))
library;

import 'package:swiftgen/swiftgen.dart';
import 'package:test/test.dart';

import 'util.dart';

void main() {
  test('WeatherKit bindings', () async {
    // Generic types are not supported yet:
    // https://github.com/dart-lang/native/issues/3920
    const genericTypes = {
      'DailyWeatherStatistics',
      'DailyWeatherSummaryQuery',
      'DailyWeatherStatisticsQuery',
      'DailyWeatherSummary',
      'HourlyWeatherStatistics',
      'HourlyWeatherStatisticsQuery',
      'MonthlyWeatherStatistics',
      'MonthlyWeatherStatisticsQuery',
      'WeatherQuery',
      'Percentiles',
      'TrendBaseline',
      'TrendBaseline.Kind',
      'Trend',
      'Forecast',
    };

    // Properties referencing generic types (Foundation.Measurement<Unit>,
    // Forecast<T>, Percentiles<T>) pull those generic types in as stubs:
    // https://github.com/dart-lang/native/issues/3920
    const genericProperties = <String, Set<String>>{
      'DayWeather': {
        'highWindSpeed',
        'lowTemperature',
        'rainfallAmount',
        'snowfallAmount',
        'highTemperature',
        'precipitationAmount',
      },
      'HourWeather': {
        'visibility',
        'temperature',
        'snowfallAmount',
        'apparentTemperature',
        'precipitationAmount',
        'dewPoint',
        'pressure',
      },
      'MinuteWeather': {'precipitationIntensity'},
      'CurrentWeather': {
        'visibility',
        'temperature',
        'apparentTemperature',
        'precipitationIntensity',
        'dewPoint',
        'pressure',
      },
      'Weather': {'dailyForecast', 'hourlyForecast', 'minuteForecast'},
      'SnowfallAmount': {
        'amountLiquidEquivalent',
        'maximumLiquidEquivalent',
        'minimumLiquidEquivalent',
        'amount',
        'maximum',
        'minimum',
      },
      'DayPartForecast': {
        'highWindSpeed',
        'lowTemperature',
        'highTemperature',
        'maximumVisibility',
        'minimumVisibility',
      },
      'DayTemperatureSummary': {'lowTemperature', 'highTemperature'},
      'DayPrecipitationSummary': {'snowfallAmount', 'precipitationAmount'},
      'DayTemperatureStatistics': {
        'averageLowTemperature',
        'averageHighTemperature',
      },
      'HourTemperatureStatistics': {'percentiles'},
      'PrecipitationAmountByType': {
        'precipitation',
        'hail',
        'mixed',
        'sleet',
        'rainfall',
      },
      'DayPrecipitationStatistics': {
        'averagePrecipitationAmount',
        'averageSnowfallAmount',
      },
      'MonthTemperatureStatistics': {
        'averageLowTemperature',
        'averageHighTemperature',
      },
      'MonthPrecipitationStatistics': {
        'averagePrecipitationAmount',
        'averageSnowfallAmount',
      },
      'Wind': {'gust', 'speed', 'direction'},
    };

    void excludeGeneric(Compound node) {
      if (genericTypes.contains(qualifiedName(node))) {
        node.isIncluded = false;
      }
    }

    await generateAndVerifyAppleFramework(
      module: 'WeatherKit',
      visitor: Visitor(
        struct: excludeGeneric,
        enumClass: excludeGeneric,
        property: (node) {
          // Properties returning generic types:
          // https://github.com/dart-lang/native/issues/3920
          if (genericProperties[ownerName(node.parent)]?.contains(
                node.originalName,
              ) ??
              false) {
            node.isIncluded = false;
          }
        },
        enumCase: (node) {
          final owner = qualifiedName(node.parent);
          // Conflicts with NSObject.new() ObjC selector:
          // https://github.com/dart-lang/native/issues/3921
          if (owner == 'MoonPhase' && node.originalName == 'new') {
            node.isIncluded = false;
            return;
          }
          // Associated values use generic Trend<T>:
          // https://github.com/dart-lang/native/issues/3920
          if (owner == 'HistoricalComparison') {
            node.isIncluded = false;
          }
        },
      ),
      expectedSymbols: const [
        'WeatherServiceWrapper',
        'WeatherWrapper',
        'CurrentWeatherWrapper',
        'DayWeatherWrapper',
        'HourWeatherWrapper',
        'WeatherConditionWrapper',
        'WeatherAlertWrapper',
        'WindWrapper',
        'UVIndexWrapper',
        'MoonPhaseWrapper',
      ],
    );
  });
}

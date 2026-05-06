import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'locale_provider.dart';
import 'app_strings.dart';

extension LocalizationExtension on BuildContext {
  String tr(String key, {bool listen = true}) {
    final locale = listen
        ? watch<LocaleProvider>().locale.languageCode
        : read<LocaleProvider>().locale.languageCode;
    return AppStrings.values[locale]?[key] ?? key;
  }
}
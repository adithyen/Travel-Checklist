import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/backup/backup_service.dart';
import '../data/local/database.dart';
import '../data/notifications/notification_service.dart';
import '../data/repositories/travel_repository.dart';
import '../data/sync/sync_service.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final travelRepositoryProvider = Provider<TravelRepository>((ref) {
  return TravelRepository(ref.watch(databaseProvider));
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(databaseProvider));
});

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(
    ref.watch(databaseProvider),
    ref.watch(backupServiceProvider),
  );
});

class AppSettingsState {
  const AppSettingsState({
    this.themeMode = ThemeMode.system,
    this.hapticFeedback = true,
    this.defaultCurrency = 'INR',
    this.weightUnit = 'kg',
    this.hideInactiveItems = false,
    this.appPinCode,
  });

  final ThemeMode themeMode;
  final bool hapticFeedback;
  final String defaultCurrency;
  final String weightUnit;
  final bool hideInactiveItems;
  final String? appPinCode;

  AppSettingsState copyWith({
    ThemeMode? themeMode,
    bool? hapticFeedback,
    String? defaultCurrency,
    String? weightUnit,
    bool? hideInactiveItems,
    String? appPinCode,
    bool clearPin = false,
  }) {
    return AppSettingsState(
      themeMode: themeMode ?? this.themeMode,
      hapticFeedback: hapticFeedback ?? this.hapticFeedback,
      defaultCurrency: defaultCurrency ?? this.defaultCurrency,
      weightUnit: weightUnit ?? this.weightUnit,
      hideInactiveItems: hideInactiveItems ?? this.hideInactiveItems,
      appPinCode: clearPin ? null : (appPinCode ?? this.appPinCode),
    );
  }
}

class AppSettingsNotifier extends StateNotifier<AppSettingsState> {
  AppSettingsNotifier() : super(const AppSettingsState()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeStr = prefs.getString('pref_theme_mode') ?? 'system';
    final themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    state = AppSettingsState(
      themeMode: themeMode,
      hapticFeedback: prefs.getBool('pref_haptics') ?? true,
      defaultCurrency: prefs.getString('pref_currency') ?? 'INR',
      weightUnit: prefs.getString('pref_weight_unit') ?? 'kg',
      hideInactiveItems: prefs.getBool('pref_hide_inactive') ?? false,
      appPinCode: prefs.getString('pref_app_pin'),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pref_theme_mode', mode.name);
  }

  Future<void> setHapticFeedback(bool enabled) async {
    state = state.copyWith(hapticFeedback: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pref_haptics', enabled);
  }

  Future<void> setDefaultCurrency(String currency) async {
    state = state.copyWith(defaultCurrency: currency);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pref_currency', currency);
  }

  Future<void> setHideInactiveItems(bool hide) async {
    state = state.copyWith(hideInactiveItems: hide);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pref_hide_inactive', hide);
  }

  Future<void> setPinCode(String? pin) async {
    state = pin == null
        ? state.copyWith(clearPin: true)
        : state.copyWith(appPinCode: pin);
    final prefs = await SharedPreferences.getInstance();
    if (pin == null) {
      await prefs.remove('pref_app_pin');
    } else {
      await prefs.setString('pref_app_pin', pin);
    }
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettingsState>((ref) {
  return AppSettingsNotifier();
});

final journeysStreamProvider = StreamProvider<List<Journey>>((ref) {
  return ref.watch(travelRepositoryProvider).watchJourneys();
});

final categoriesStreamProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(travelRepositoryProvider).watchCategories();
});

final libraryItemsStreamProvider = StreamProvider<List<LibraryItem>>((ref) {
  return ref.watch(travelRepositoryProvider).watchLibraryItems();
});

final templatesStreamProvider = StreamProvider<List<Template>>((ref) {
  return ref.watch(travelRepositoryProvider).watchTemplates();
});

final allRemindersStreamProvider = StreamProvider<List<Reminder>>((ref) {
  return ref.watch(travelRepositoryProvider).watchAllReminders();
});

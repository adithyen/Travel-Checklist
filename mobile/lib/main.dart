import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/providers.dart';
import 'app/theme.dart';
import 'features/journeys/journeys_screen.dart';
import 'features/library/library_templates_screen.dart';
import 'features/reminders/reminders_screen.dart';
import 'features/settings/settings_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: TravelChecklistApp()));
}

class TravelChecklistApp extends ConsumerStatefulWidget {
  const TravelChecklistApp({super.key});

  @override
  ConsumerState<TravelChecklistApp> createState() => _TravelChecklistAppState();
}

class _TravelChecklistAppState extends ConsumerState<TravelChecklistApp> {
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(notificationServiceProvider).init());
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final needsPin = settings.appPinCode != null && !_unlocked;

    return MaterialApp(
      title: 'Travel Checklist',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      home: needsPin
          ? _PinUnlockScreen(
              expectedPin: settings.appPinCode!,
              onUnlocked: () => setState(() => _unlocked = true),
            )
          : const _RootNavigationShell(),
    );
  }
}

class _RootNavigationShell extends StatefulWidget {
  const _RootNavigationShell();

  @override
  State<_RootNavigationShell> createState() => _RootNavigationShellState();
}

class _RootNavigationShellState extends State<_RootNavigationShell> {
  int _index = 0;

  static const _screens = [
    JourneysScreen(),
    LibraryTemplatesScreen(),
    RemindersScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.luggage_outlined),
            selectedIcon: Icon(Icons.luggage_rounded),
            label: 'Journeys',
          ),
          NavigationDestination(
            icon: Icon(Icons.collections_bookmark_outlined),
            selectedIcon: Icon(Icons.collections_bookmark_rounded),
            label: 'Library',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications_rounded),
            label: 'Reminders',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class _PinUnlockScreen extends StatefulWidget {
  const _PinUnlockScreen({required this.expectedPin, required this.onUnlocked});
  final String expectedPin;
  final VoidCallback onUnlocked;

  @override
  State<_PinUnlockScreen> createState() => _PinUnlockScreenState();
}

class _PinUnlockScreenState extends State<_PinUnlockScreen> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline_rounded, size: 48, color: AppColors.cyan),
                const SizedBox(height: 16),
                const Text('Enter PIN to Unlock', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: _ctrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: 'PIN',
                    errorText: _error,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      if (_ctrl.text.trim() == widget.expectedPin) {
                        widget.onUnlocked();
                      } else {
                        setState(() => _error = 'Incorrect PIN');
                      }
                    },
                    child: const Text('Unlock'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

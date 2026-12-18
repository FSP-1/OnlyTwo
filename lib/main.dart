import 'dart:async';

import 'package:flutter/foundation.dart'
    show
        LicenseEntryWithLineBreaks,
        LicenseRegistry,
        TargetPlatform,
        defaultTargetPlatform,
        kIsWeb;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'core/l10n/onlytwo_localization.dart';
import 'core/navigation/home_navigation.dart';
import 'core/notifications/local_notifications.dart';
import 'features/activities/couple_activities_screen.dart';
import 'features/album/shared_album_screen.dart';
import 'features/appearance/appearance_settings.dart';
import 'features/appearance/onlytwo_theme.dart';
import 'features/bluetooth/bluetooth_screen.dart';
import 'features/calendar/calendar_notifications.dart';
import 'features/calendar/shared_calendar_screen.dart';
import 'features/chat/chat_message.dart';
import 'features/chat/private_chat_screen.dart';
import 'features/chat/transport_session.dart';
import 'features/encrypted_sms/encrypted_sms_screen.dart';
import 'features/goals/shared_goals_screen.dart';
import 'features/home/couple_home_screen.dart';
import 'features/identity/local_identity_repository.dart';
import 'features/identity/local_profile_screen.dart';
import 'features/journal/couple_journal_screen.dart';
import 'features/onboarding/first_run_screen.dart';
import 'features/pairing/pairing_repository.dart';
import 'features/relationship/relationship_space.dart';
import 'features/timeline/relationship_timeline_screen.dart';
import 'features/statistics/relationship_statistics_screen.dart';
import 'features/wifi_direct/wifi_direct_screen.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/PressStart2P-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(['Press Start 2P'], license);
  });
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/Roboto-PDF-LICENSE.txt',
    );
    yield LicenseEntryWithLineBreaks(['Roboto'], license);
  });
  runApp(const OnlyTwoApp());
}

class OnlyTwoApp extends StatefulWidget {
  const OnlyTwoApp({super.key});

  @override
  State<OnlyTwoApp> createState() => _OnlyTwoAppState();
}

class _OnlyTwoAppState extends State<OnlyTwoApp> {
  final _activity = ValueNotifier<int>(0);
  final _shell = GlobalKey<_OnlyTwoShellState>();
  final _appearance = AppearanceController();
  final _language = LanguagePreference();

  @override
  void initState() {
    super.initState();
    unawaited(_appearance.ready);
    unawaited(_language.load());
  }

  @override
  void dispose() {
    _language.dispose();
    _appearance.dispose();
    _activity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_appearance, _language]),
    builder: (context, _) => MaterialApp(
      title: 'OnlyTwo',
      locale: _language.value,
      supportedLocales: const [Locale('es', 'ES'), Locale('en', 'US')],
      localizationsDelegates: const [
        OnlyTwoLocalization.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: buildOnlyTwoTheme(_appearance.settings, Brightness.light),
      darkTheme: buildOnlyTwoTheme(_appearance.settings, Brightness.dark),
      themeMode: _appearance.settings.mode,
      builder: (_, child) => Listener(
        onPointerDown: (_) => _activity.value++,
        onPointerSignal: (_) => _activity.value++,
        child: HomeNavigation(
          selectHome: () => _shell.currentState?._select(_Section.home),
          child: child!,
        ),
      ),
      home: _OnlyTwoShell(
        key: _shell,
        activity: _activity,
        appearance: _appearance,
        language: _language,
      ),
    ),
  );
}

enum _Section { home, chat, couple, settings }

class _OnlyTwoShell extends StatefulWidget {
  const _OnlyTwoShell({
    super.key,
    required this.activity,
    required this.appearance,
    required this.language,
  });

  final LanguagePreference language;

  final Listenable activity;
  final AppearanceController appearance;

  @override
  State<_OnlyTwoShell> createState() => _OnlyTwoShellState();
}

class _OnlyTwoShellState extends State<_OnlyTwoShell> {
  final _identity = LocalIdentityRepository();
  late final _pairing = PairingRepository(identity: _identity);
  CalendarNotifications? _reminders;
  late Future<LocalProfile> _startup = _identity.loadForStartup();

  _Section _section = _Section.home;
  TransportSession? _transport;
  late final StreamSubscription<RelationshipChange> _relationship;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _reminders = CalendarNotifications(_pairing, const LocalNotifications());
    }
    _relationship = _pairing.changes.listen((change) {
      if (!change.active && _transport != null) _disconnect();
    });
  }

  @override
  void dispose() {
    unawaited(_relationship.cancel());
    _reminders?.dispose();
    _transport?.dispose();
    super.dispose();
  }

  void _useTransport(ChatTransport transport) {
    if (_transport != null) return;
    setState(
      () => _transport = TransportSession(transport, activity: widget.activity),
    );
  }

  void _disconnect() {
    final previous = _transport;
    if (previous == null) return;
    setState(() => _transport = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  Widget _transportChat(TransportSession session) =>
      switch (session.transport) {
        ChatTransport.sms => EncryptedSmsScreen(
          repository: _pairing,
          privateChat: true,
          session: session,
        ),
        ChatTransport.bluetooth => BluetoothScreen(
          repository: _pairing,
          privateChat: true,
          session: session,
        ),
        ChatTransport.wifiDirect => WifiDirectScreen(
          repository: _pairing,
          privateChat: true,
          session: session,
        ),
      };

  void _select(_Section section) {
    if (_section == section) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = section;
    });
  }

  void _openStatistics() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RelationshipStatisticsScreen(repository: _pairing),
    ),
  );

  void _openTimeline() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RelationshipTimelineScreen(repository: _pairing),
    ),
  );

  Future<void> _openActivities() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CoupleActivitiesScreen(repository: _pairing),
    ),
  );

  Future<void> _openGoals() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SharedGoalsScreen(
          repository: _pairing,
          automaticSync: _transport != null,
        ),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  Future<void> _openJournal() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => CoupleJournalScreen(
          repository: _pairing,
          automaticSync: _transport != null,
        ),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  Future<void> _openAlbum() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SharedAlbumScreen(
          repository: _pairing,
          automaticSync: _transport != null,
        ),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  Future<void> _openCalendar() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SharedCalendarScreen(
          repository: _pairing,
          reminders: _reminders,
          automaticSync: _transport != null,
        ),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  Widget _sectionBody() => switch (_section) {
    _Section.home => CoupleHomeScreen(
      identity: _identity,
      repository: _pairing,
      onChat: () => _select(_Section.chat),
      onCouple: () => _select(_Section.couple),
      onCalendar: _openCalendar,
      onAlbum: _openAlbum,
      onJournal: _openJournal,
      onGoals: _openGoals,
      onActivities: _openActivities,
      onTimeline: _openTimeline,
      onStatistics: _openStatistics,
    ),
    _Section.chat => PrivateChatScreen(
      repository: _pairing,
      onTransport: _useTransport,
    ),
    _Section.couple => RelationshipSpace(repository: _pairing),
    _Section.settings => LocalProfileScreen(
      identity: _identity,
      pairing: _pairing,
      appearance: widget.appearance,
      language: widget.language,
    ),
  };

  @override
  Widget build(BuildContext context) => FutureBuilder<LocalProfile>(
    future: _startup,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: Center(
            child: OutlinedButton(
              onPressed: () {
                setState(() {
                  _startup = _identity.loadForStartup();
                });
              },
              child: const CopyText('Volver a cargar el perfil'),
            ),
          ),
        );
      }
      final profile = snapshot.data;
      if (profile == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (profile.setup != ProfileSetup.ready) {
        return FirstRunScreen(
          repository: _identity,
          profile: profile,
          onProfileSaved: (profile) {
            setState(() {
              _startup = Future.value(profile);
            });
          },
          onFinished: (profile, linkNow) {
            setState(() {
              _startup = Future.value(profile);
              if (linkNow) _section = _Section.couple;
            });
          },
        );
      }
      return _buildShell(context);
    },
  );

  Widget _buildShell(BuildContext context) {
    final session = _transport;
    final showTransport = session != null && _section == _Section.chat;
    return Scaffold(
      body: Column(
        children: [
          if (session != null)
            _ConnectionBar(session: session, onDisconnect: _disconnect),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: session != null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!showTransport) _sectionBody(),
                  if (session != null)
                    Offstage(
                      key: ObjectKey(session),
                      offstage: !showTransport,
                      child: ExcludeFocus(
                        excluding: !showTransport,
                        child: _transportChat(session),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _section.index,
        onDestinationSelected: (index) => _select(_Section.values[index]),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: tr(context, 'Inicio'),
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: tr(context, 'Chat'),
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border_rounded),
            selectedIcon: Icon(Icons.favorite_rounded),
            label: tr(context, 'Nosotros'),
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: tr(context, 'Ajustes'),
          ),
        ],
      ),
    );
  }
}

class _ConnectionBar extends StatelessWidget {
  const _ConnectionBar({required this.session, required this.onDisconnect});

  final TransportSession session;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final activity = session.lastActivity;
          final lastTime = activity == null
              ? null
              : MaterialLocalizations.of(context)
                    .formatTimeOfDay(TimeOfDay.fromDateTime(activity));
          final String status;
          if (!session.ready) {
            status = 'Transporte no disponible';
          } else if (session.transport == ChatTransport.wifiDirect) {
            status = 'Pareja conectada';
          } else if (lastTime != null) {
            status = tr(context, 'Última actividad de tu pareja · {hora}', {
              'hora': lastTime,
            });
          } else {
            status = 'Esperando actividad de tu pareja';
          }
          return ListTile(
            dense: true,
            leading: Icon(session.ready ? Icons.link : Icons.link_off),
            title: Text(tr(context, session.label)),
            subtitle: Text(tr(context, status)),
            trailing: TextButton(
              onPressed: onDisconnect,
              child: const CopyText('Desconectar'),
            ),
          );
        },
      ),
    ),
  );
}

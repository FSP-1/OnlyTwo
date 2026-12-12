import 'package:material_ui/material_ui.dart';

import 'features/album/shared_album_screen.dart';
import 'features/calendar/shared_calendar_screen.dart';
import 'features/chat/private_chat_screen.dart';
import 'features/goals/shared_goals_screen.dart';
import 'features/home/couple_home_screen.dart';
import 'features/identity/local_identity_repository.dart';
import 'features/identity/local_profile_screen.dart';
import 'features/journal/couple_journal_screen.dart';
import 'features/pairing/pairing_repository.dart';
import 'features/pairing/pairing_screen.dart';
import 'features/timeline/relationship_timeline_screen.dart';

void main() => runApp(const OnlyTwoApp());

class OnlyTwoApp extends StatelessWidget {
  const OnlyTwoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'OnlyTwo',
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.pink)),
    home: const _OnlyTwoShell(),
  );
}

enum _Section { home, chat, couple, settings }

class _OnlyTwoShell extends StatefulWidget {
  const _OnlyTwoShell();

  @override
  State<_OnlyTwoShell> createState() => _OnlyTwoShellState();
}

class _OnlyTwoShellState extends State<_OnlyTwoShell> {
  final _identity = LocalIdentityRepository();
  late final _pairing = PairingRepository(identity: _identity);

  _Section _section = _Section.home;

  void _select(_Section section) {
    if (_section == section) return;
    setState(() {
      _section = section;
    });
  }

  void _openTimeline() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RelationshipTimelineScreen(repository: _pairing),
    ),
  );

  Future<void> _openGoals() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SharedGoalsScreen(repository: _pairing),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  Future<void> _openJournal() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => CoupleJournalScreen(repository: _pairing),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  Future<void> _openAlbum() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SharedAlbumScreen(repository: _pairing),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  Future<void> _openCalendar() async {
    final useChat = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => SharedCalendarScreen(repository: _pairing),
      ),
    );
    if (mounted && useChat == true) _select(_Section.chat);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: switch (_section) {
      _Section.home => CoupleHomeScreen(
        identity: _identity,
        repository: _pairing,
        onChat: () => _select(_Section.chat),
        onCouple: () => _select(_Section.couple),
        onCalendar: _openCalendar,
        onAlbum: _openAlbum,
        onJournal: _openJournal,
        onGoals: _openGoals,
        onTimeline: _openTimeline,
      ),
      _Section.chat => PrivateChatScreen(repository: _pairing),
      _Section.couple => PairingScreen(repository: _pairing),
      _Section.settings => LocalProfileScreen(
        identity: _identity,
        pairing: _pairing,
      ),
    },
    bottomNavigationBar: NavigationBar(
      selectedIndex: _section.index,
      onDestinationSelected: (index) => _select(_Section.values[index]),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded),
          label: 'Inicio',
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline_rounded),
          selectedIcon: Icon(Icons.chat_bubble_rounded),
          label: 'Chat',
        ),
        NavigationDestination(
          icon: Icon(Icons.favorite_border_rounded),
          selectedIcon: Icon(Icons.favorite_rounded),
          label: 'Nosotros',
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings_rounded),
          label: 'Ajustes',
        ),
      ],
    ),
  );
}

/// The signed-in Editor: the queue, the edition builder, published stories
/// and health, one at a time.
library;

import 'package:material_ui/material_ui.dart';

import '../ui/scope.dart';
import '../ui/theme.dart';
import 'edition_screen.dart';
import 'health_screen.dart';
import 'published_screen.dart';
import 'queue_screen.dart';

class DeskShell extends StatefulWidget {
  const DeskShell({required this.email, super.key});

  final String? email;

  @override
  State<DeskShell> createState() => _DeskShellState();
}

class _DeskShellState extends State<DeskShell> {
  int _index = 0;

  static const _destinations = [
    (Icons.inbox_outlined, 'Queue'),
    (Icons.view_agenda_outlined, 'Edition'),
    (Icons.article_outlined, 'Published'),
    (Icons.monitor_heart_outlined, 'Health'),
  ];

  @override
  Widget build(BuildContext context) {
    final auth = DeskScope.of(context).auth;
    final body = switch (_index) {
      0 => const QueueScreen(),
      1 => const EditionScreen(),
      2 => const PublishedScreen(),
      _ => const HealthScreen(),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text('Chairside Editor', style: headlineStyle(context)),
        actions: [
          if (widget.email case final email?)
            Center(child: Text(email, style: monoStyle(context))),
          const SizedBox(width: 8),
          TextButton(onPressed: auth.signOut, child: const Text('Sign out')),
          const SizedBox(width: 8),
        ],
      ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NavigationRail(
            selectedIndex: _index,
            labelType: NavigationRailLabelType.all,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: [
              for (final (icon, label) in _destinations)
                NavigationRailDestination(icon: Icon(icon), label: Text(label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: KeyedSubtree(key: ValueKey(_index), child: body),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_model.dart';
import '../core/l10n.dart';
import '../sync/sync_crypto.dart';
import 'common.dart';

/// The Settings row for sync: off, or on with when it last synced.
class SyncTile extends StatelessWidget {
  const SyncTile({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model.sync,
      builder: (context, _) {
        final sync = model.sync;
        return ListTile(
          leading: Icon(sync.enabled ? Icons.sync : Icons.sync_disabled_outlined),
          title: Text(tr('Sync between devices')),
          subtitle: Text(syncStatus()),
          trailing: sync.busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.chevron_right),
          onTap: () => showDialog<void>(context: context, builder: (_) => const SyncDialog()),
        );
      },
    );
  }
}

/// "Off", "On · synced 3 min ago", or what went wrong.
String syncStatus() {
  final sync = model.sync;
  if (!sync.enabled) return tr('Off');
  if (sync.error != null) return '${tr('On')} · ${tr(sync.error!)}';
  final last = sync.lastSynced;
  if (last == null) return '${tr('On')} · ${tr('Syncing…')}';
  final minutes = DateTime.now().difference(last).inMinutes;
  return '${tr('On')} · ${minutes < 1 ? tr('Synced just now') : tr('Synced %d min ago', [minutes])}';
}

/// Turns sync on (a new code, or one from another device), shows the code, and turns it off.
class SyncDialog extends StatefulWidget {
  const SyncDialog({super.key});

  @override
  State<SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends State<SyncDialog> {
  final _typed = TextEditingController();
  bool _entering = false;
  String? _problem;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final ok = await model.sync.turnOn(_typed.text);
    if (!mounted) return;
    setState(() {
      _problem = ok ? null : tr('Enter the six words exactly as your other device shows them');
      if (ok) _entering = false;
    });
  }

  /// Asks how to turn off: on this device only, or also erasing the server copy.
  Future<void> _turnOff() async {
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Turn off sync?')),
        content: Text(tr(
            'This device keeps its bookmarks, notes and settings. To also remove the synced copy from the server, choose Turn Off and Erase: other devices using this code then stop syncing too.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Turn Off and Erase'))),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Turn Off'))),
        ],
        actionsOverflowAlignment: OverflowBarAlignment.end,
      ),
    );
    if (choice == null) return;
    try {
      await model.sync.turnOff(erase: choice);
    } catch (_) {
      if (mounted) toast(context, tr('Could not reach the sync server'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: model.sync,
      builder: (context, _) {
        final sync = model.sync;
        final code = sync.code;
        final List<Widget> body;
        final List<Widget> actions;
        if (code != null) {
          body = [
            Text(tr('Your sync code'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              // Always left to right, so the words read in order in every language.
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(children: [
                  Expanded(
                    child: SelectableText(code,
                        key: const Key('syncCode'),
                        style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 0.5, height: 1.4)),
                  ),
                  IconButton(
                    tooltip: tr('Copy'),
                    icon: const Icon(Icons.copy_outlined),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: code));
                      toast(context, tr('Copied'));
                    },
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Text(tr(
                'To sync another device, choose Sync between devices there (in Settings on a phone, tablet or Apple TV, in the File menu on a Mac), then I Have a Code, and enter these six words.')),
            const SizedBox(height: 8),
            Text(tr('Keep the code private: anyone who has it can see your synced notes and bookmarks.'),
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            Text(syncStatus(), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary)),
          ];
          actions = [
            TextButton(onPressed: _turnOff, child: Text(tr('Turn Off'))),
            FilledButton(onPressed: sync.busy ? null : sync.syncNow, child: Text(tr('Sync Now'))),
          ];
        } else if (_entering) {
          body = [
            Text(tr('Enter the sync code shown on your other device.')),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                key: const Key('syncCodeField'),
                controller: _typed,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                minLines: 1,
                maxLines: 2,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _join(),
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: tr('six words'),
                  errorText: _problem,
                  errorMaxLines: 3,
                ),
              ),
            ),
          ];
          actions = [
            TextButton(onPressed: () => setState(() => _entering = false), child: Text(tr('Back'))),
            FilledButton(onPressed: sync.busy ? null : _join, child: Text(tr('Sync'))),
          ];
        } else {
          body = [
            Text(tr(
                'Keep your bookmarks, notes, reading position and settings the same on your phone, tablet and computer.')),
            const SizedBox(height: 12),
            for (final line in [
              tr('No account: a private six-word code links your devices.'),
              tr('Encrypted on your device: the server cannot read your notes.'),
              tr('Off until you turn it on, and you can turn it off at any time.'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.check, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(line)),
                ]),
              ),
          ];
          actions = [
            TextButton(
                key: const Key('syncHaveCode'),
                onPressed: () => setState(() => _entering = true),
                child: Text(tr('I Have a Code'))),
            FilledButton(
              key: const Key('syncStart'),
              onPressed: sync.busy ? null : () => sync.turnOn(newSyncCode()),
              child: Text(tr('Start Sync')),
            ),
          ];
        }
        return AlertDialog(
          icon: Icon(Icons.sync, size: 40, color: AppColors.accent),
          title: Text(tr('Sync between devices')),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: body)),
          ),
          actions: actions,
          actionsOverflowAlignment: OverflowBarAlignment.end,
        );
      },
    );
  }
}

/// In the reader: another device is further on. Offered, never forced; it goes away when opened or dismissed.
class SyncedPositionOffer extends StatelessWidget {
  const SyncedPositionOffer({super.key});

  @override
  Widget build(BuildContext context) {
    final p = model.offeredPosition;
    if (p == null || p.page == model.page) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      elevation: 3,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
        child: Row(children: [
          Icon(Icons.devices_outlined, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(tr('Your other device is on page %d', [p.page]))),
          TextButton(onPressed: model.takeOfferedPosition, child: Text(tr('Go'))),
          IconButton(
            tooltip: tr('Dismiss'),
            onPressed: () => model.takeOfferedPosition(open: false),
            icon: const Icon(Icons.close, size: 20),
          ),
        ]),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/controller.dart';
import 'style.dart';

class Settings extends ConsumerStatefulWidget {
  const Settings({super.key});
  @override
  ConsumerState<Settings> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<Settings> {
  int minutes = -1;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    readReminder();
  }

  Future<void> readReminder() async {
    try {
      final m = await device.invokeMethod<int>('reminderTime');
      if (mounted) setState(() => minutes = m ?? -1);
    } catch (_) {
      if (mounted) notice(context, 'Could not read reminder settings.');
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        notice(
          context,
          'This action could not be completed. Your journal is available.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(
    String key,
    String label,
    String value, {
    bool number = false,
  }) async {
    var input = value, error = '';
    final result = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text(label),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            maxLength: number ? 3 : 40,
            keyboardType: number ? TextInputType.number : TextInputType.text,
            onChanged: (v) => input = v,
            decoration: InputDecoration(
              errorText: error.isEmpty ? null : error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final v = input.trim();
                if (v.isEmpty ||
                    number &&
                        ((int.tryParse(v) ?? 0) < 1 || int.parse(v) > 999)) {
                  update(
                    () => error = number
                        ? 'Choose 1–999 cards.'
                        : 'Enter a nickname.',
                  );
                  return;
                }
                Navigator.pop(c, v);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result != null && mounted) {
      await ref.read(studyProvider).pref(key, result);
    }
  }

  Future<void> reminder(int value) async {
    final ok = await device.invokeMethod<bool>('setReminder', value);
    if (!mounted) return;
    if (ok == true) {
      setState(() => minutes = value);
    } else {
      notice(
        context,
        'Allow notifications in Android settings to receive reminders.',
      );
    }
  }

  Future<void> chooseTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: minutes < 0
          ? const TimeOfDay(hour: 19, minute: 0)
          : TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (t != null) await reminder(t.hour * 60 + t.minute);
  }

  Future<void> export() async {
    final raw = await ref.read(studyProvider).store.backup();
    final ok = await device.invokeMethod<bool>('export', raw);
    if (mounted && ok == true) notice(context, 'Backup saved.');
  }

  Future<void> restore() async {
    final raw = await device.invokeMethod<String>('import');
    if (raw == null || !mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Replace this journal?'),
        content: const Text(
          'Restoring replaces your nickname, goals, bookmarks, reviews and points with the selected backup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep journal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    final c = ref.read(studyProvider);
    await c.store.restore(raw, c.bank.map((q) => q.id).toSet());
    await c.refresh();
    if (mounted) notice(context, 'Journal restored.');
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(studyProvider), j = c.journal;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: busy,
        child: PageBody([
          Text('Your journal', style: serif(context, 36)),
          const Section('Personal study'),
          Panel(
            Column(
              children: [
                ListTile(
                  title: const Text('Nickname'),
                  subtitle: Text(j.nickname),
                  onTap: () =>
                      run(() => change('nickname', 'Nickname', j.nickname)),
                ),
                ListTile(
                  title: const Text('Daily goal'),
                  trailing: Text('${j.goal} cards'),
                  onTap: () => run(
                    () =>
                        change('goal', 'Daily goal', '${j.goal}', number: true),
                  ),
                ),
                ListTile(
                  title: const Text('Weekly goal'),
                  trailing: Text('${j.weekly} cards'),
                  onTap: () => run(
                    () => change(
                      'weekly',
                      'Weekly goal',
                      '${j.weekly}',
                      number: true,
                    ),
                  ),
                ),
                ListTile(
                  title: const Text('Theme'),
                  trailing: DropdownButton<String>(
                    value: j.prefs['theme'] ?? 'system',
                    items: [
                      for (final v in ['system', 'light', 'dark'])
                        DropdownMenuItem(
                          value: v,
                          child: Text(v[0].toUpperCase() + v.substring(1)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) run(() => c.pref('theme', v));
                    },
                  ),
                ),
              ],
            ),
            padding: EdgeInsets.zero,
          ),
          const Section('Daily reminder'),
          Panel(
            Column(
              children: [
                SwitchListTile(
                  title: const Text('Study reminder'),
                  subtitle: Text(
                    minutes < 0
                        ? 'Off'
                        : TimeOfDay(
                            hour: minutes ~/ 60,
                            minute: minutes % 60,
                          ).format(context),
                  ),
                  value: minutes >= 0,
                  onChanged: (on) =>
                      run(() => on ? chooseTime() : reminder(-1)),
                ),
                if (minutes >= 0)
                  TextButton(
                    onPressed: () => run(chooseTime),
                    child: const Text('Change time'),
                  ),
              ],
            ),
            padding: EdgeInsets.zero,
          ),
          const Section('Offline backup'),
          Panel(
            Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.file_download_outlined),
                  title: const Text('Export journal'),
                  subtitle: const Text('Save a local JSON file'),
                  onTap: () => run(export),
                ),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: const Text('Restore from file'),
                  onTap: () => run(restore),
                ),
              ],
            ),
            padding: EdgeInsets.zero,
          ),
          if (busy) const LinearProgressIndicator(),
        ]),
      ),
    );
  }
}

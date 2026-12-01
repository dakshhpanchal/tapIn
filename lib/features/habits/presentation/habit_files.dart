import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/features/habits/data/loop_importer.dart';
import 'package:opennutritracker/features/habits/domain/habit.dart';
import 'package:opennutritracker/features/habits/domain/habit_summary.dart';
import 'package:opennutritracker/features/habits/presentation/habits_cubit.dart';

/// Lets the user pick a Loop backup, shows what is in it, and takes it in.
Future<void> importLoopBackup(
  BuildContext context, {
  Future<Uint8List?> Function() pick = _pickBytes,
}) async {
  final cubit = context.read<HabitsCubit>();
  final messenger = ScaffoldMessenger.of(context);
  String message;
  try {
    final bytes = await pick();
    if (bytes == null || !context.mounted) return;
    final backup = readLoopBackup(bytes);
    if (backup.habits.isEmpty) {
      throw const LoopImportException('There are no habits in this backup.');
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _Preview(backup: backup, existing: cubit.state.habits),
    );
    if (ok != true) return;
    await cubit.importHabits(backup.habits);
    final n = backup.habits.length;
    message = '$n ${n == 1 ? 'habit' : 'habits'} imported.';
  } on LoopImportException catch (e) {
    message = e.message;
  } on FileSystemException {
    message = 'The file could not be read.';
  } on PlatformException {
    message = 'The file could not be read.';
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<Uint8List?> _pickBytes() async {
  final picked = await FilePicker.pickFile(type: FileType.any);
  if (picked == null) return null;
  final path = picked.path;
  if (path == null) {
    throw const LoopImportException('The file could not be read.');
  }
  return File(path).readAsBytes();
}

Future<void> exportHabitsCsv(BuildContext context) async {
  final habits = context.read<HabitsCubit>().state.habits;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final saved = await FilePicker.saveFile(
      fileName: 'tapin-habits.csv',
      bytes: Uint8List.fromList(utf8.encode(habitsToCsv(habits))),
    );
    if (saved == null) return;
    messenger.showSnackBar(const SnackBar(content: Text('Habits exported.')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not export: $e')));
  }
}

class _Preview extends StatelessWidget {
  final LoopBackup backup;
  final List<Habit> existing;

  const _Preview({required this.backup, required this.existing});

  @override
  Widget build(BuildContext context) {
    final text = MaterialLocalizations.of(context);
    final span = backup.span;
    final known = backup.known(existing);
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final lines = [
      '${count(backup.habits.length, 'habit', 'habits')}'
          '${backup.archivedCount > 0 ? ', ${backup.archivedCount} archived' : ''}',
      count(backup.entryCount, 'logged day', 'logged days'),
      if (span != null)
        '${text.formatMediumDate(dateOf(span.$1))} to '
            '${text.formatMediumDate(dateOf(span.$2))}, '
            '${dateOf(span.$2).year}',
      if (known > 0)
        '${count(known, 'habit is', 'habits are')} here already and will be '
            'updated. Days you logged only in tapIn are kept.',
      if (backup.habits.any((h) => h.reminder != null))
        'Reminders come too. Turn them off in Loop, or you will get both.',
    ];
    return AlertDialog(
      scrollable: true,
      title: const Text('Import from Loop?'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(line),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        Semantics(
          identifier: 'habit-import-confirm',
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Import'),
          ),
        ),
      ],
    );
  }
}

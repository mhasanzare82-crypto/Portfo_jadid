import 'package:sqflite/sqflite.dart';
import 'package:portfo_azar/modular_library/shared/database/app_database.dart';
import '../data/project_address_book_data.dart';

class ProjectAddressBookRepository {
  Future<List<ProjectAddressBookEntry>> getEntries() async {
    final db = await AppDatabase.instance.database;
    await _ensureSeeded(db);
    final rows = await db.query('project_address_book', orderBy: 'branch_name COLLATE NOCASE ASC');
    return rows.map(ProjectAddressBookEntry.fromMap).toList(growable: false);
  }

  Future<void> _ensureSeeded(Database db) async {
    // Refresh the versioned snapshot so newly registered branches appear after an app update.
    final batch = db.batch();
    for (final entry in projectAddressBookEntries) {
      batch.insert('project_address_book', entry.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }
}
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final root = await getDatabasesPath();
    _db = await openDatabase(
      p.join(root, 'portfo_azar.db'),
      version: 7,
      onConfigure: (db) async { await db.execute('PRAGMA foreign_keys = ON'); },
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE account_info (id INTEGER PRIMARY KEY AUTOINCREMENT, initial_balance REAL NOT NULL DEFAULT 0, daily_target_amount REAL NOT NULL DEFAULT 0, weekly_target_amount REAL NOT NULL DEFAULT 0, monthly_target_amount REAL NOT NULL DEFAULT 0, daily_target_percent REAL NOT NULL DEFAULT 0, weekly_target_percent REAL NOT NULL DEFAULT 0, monthly_target_percent REAL NOT NULL DEFAULT 0)',
        );
        await db.execute(
          'CREATE TABLE assets (asset_id INTEGER PRIMARY KEY AUTOINCREMENT, asset_symbol TEXT NOT NULL UNIQUE, asset_name TEXT NOT NULL DEFAULT \'\', asset_enabled INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL)',
        );
        await _createTradesSchema(db);
        await _createProjectAddressBookTable(db);
        await _createAppSettingsTable(db);
        await db.insert('assets', {
          'asset_symbol': 'GOLDUSDT',
          'asset_name': 'Gold USDT',
          'asset_enabled': 1,
          'created_at': DateTime.now().toIso8601String(),
        });
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE account_info ADD COLUMN daily_target_percent REAL NOT NULL DEFAULT 0');
          await db.execute('ALTER TABLE account_info ADD COLUMN weekly_target_percent REAL NOT NULL DEFAULT 0');
          await db.execute('ALTER TABLE account_info ADD COLUMN monthly_target_percent REAL NOT NULL DEFAULT 0');
        }
        if (oldVersion < 3) {
          await _upgradeTradesSchema(db);
        }
        if (oldVersion < 4) {
          await _upgradeExtendedTradeSchema(db);
        }
        if (oldVersion < 5) {
          await _createProjectAddressBookTable(db);
        }
        if (oldVersion < 6) {
          await db.execute('DROP TABLE IF EXISTS lbank_futures_symbols');
        }
        if (oldVersion < 7) {
          await _createAppSettingsTable(db);
        }
      },
    );
    return _db!;
  }

  Future<void> _createAppSettingsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        setting_key TEXT PRIMARY KEY,
        setting_value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createProjectAddressBookTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS project_address_book (
        branch_name TEXT PRIMARY KEY,
        feature_name TEXT NOT NULL,
        status TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        file_paths TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createTradesSchema(Database db) async {
    await db.execute('''
      CREATE TABLE trades (
        trade_id TEXT PRIMARY KEY,
        asset_symbol TEXT NOT NULL,
        trade_direction TEXT NOT NULL,
        trade_type TEXT NOT NULL DEFAULT 'scalp',
        trade_status TEXT NOT NULL,
        trade_timeframe TEXT NOT NULL DEFAULT '',
        margin_mode TEXT NOT NULL DEFAULT 'isolated',
        liquidation_price REAL NOT NULL DEFAULT 0,
        maintenance_margin_ratio REAL NOT NULL DEFAULT 0,
        budget_cost REAL NOT NULL DEFAULT 0,
        dollar_rate REAL NOT NULL DEFAULT 0,
        margin_amount REAL NOT NULL DEFAULT 0,
        leverage_value REAL NOT NULL DEFAULT 0,
        volume_amount REAL NOT NULL DEFAULT 0,
        fee_per_hundred REAL NOT NULL DEFAULT 0,
        trade_fee REAL NOT NULL DEFAULT 0,
        entry_price REAL,
        exit_price REAL,
        stop_price REAL,
        target_price REAL,
        risk_distance REAL NOT NULL DEFAULT 0,
        reward_distance REAL NOT NULL DEFAULT 0,
        risk_value REAL NOT NULL DEFAULT 0,
        reward_value REAL NOT NULL DEFAULT 0,
        trade_risk_reward REAL NOT NULL DEFAULT 0,
        final_pnl REAL NOT NULL DEFAULT 0,
        final_roi_percent REAL NOT NULL DEFAULT 0,
        final_roi_dollar REAL NOT NULL DEFAULT 0,
        final_risk_reward REAL NOT NULL DEFAULT 0,
        max_drawdown_price_percent REAL NOT NULL DEFAULT 0,
        max_drawdown_dollar REAL NOT NULL DEFAULT 0,
        max_drawdown_margin_percent REAL NOT NULL DEFAULT 0,
        duration_seconds INTEGER NOT NULL DEFAULT 0,
        entry_setup TEXT NOT NULL DEFAULT '',
        entry_reason TEXT NOT NULL DEFAULT '',
        entry_motivation TEXT NOT NULL DEFAULT '',
        expected_scenario TEXT NOT NULL DEFAULT '',
        entry_time TEXT NOT NULL,
        exit_time TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE trade_images (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trade_id TEXT NOT NULL,
        image_path TEXT NOT NULL,
        image_type TEXT NOT NULL DEFAULT 'entry',
        image_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL DEFAULT '',
        FOREIGN KEY(trade_id) REFERENCES trades(trade_id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE trade_pnl_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trade_id TEXT NOT NULL,
        recorded_at TEXT NOT NULL,
        market_price REAL NOT NULL DEFAULT 0,
        pnl_usdt REAL NOT NULL DEFAULT 0,
        roi_percent REAL NOT NULL DEFAULT 0,
        FOREIGN KEY(trade_id) REFERENCES trades(trade_id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_trades_status_time ON trades(trade_status, entry_time)');
    await db.execute('CREATE INDEX idx_trade_pnl_history_trade_time ON trade_pnl_history(trade_id, recorded_at)');
    await _createExtendedTradeTables(db);
  }

  Future<void> _upgradeTradesSchema(DatabaseExecutor db) async {
    const columns = <String, String>{
      'trade_type': "TEXT NOT NULL DEFAULT 'scalp'",
      'trade_timeframe': "TEXT NOT NULL DEFAULT ''",
      'margin_mode': "TEXT NOT NULL DEFAULT 'isolated'",
      'liquidation_price': 'REAL NOT NULL DEFAULT 0',
      'maintenance_margin_ratio': 'REAL NOT NULL DEFAULT 0',
      'budget_cost': 'REAL NOT NULL DEFAULT 0',
      'dollar_rate': 'REAL NOT NULL DEFAULT 0',
      'margin_amount': 'REAL NOT NULL DEFAULT 0',
      'leverage_value': 'REAL NOT NULL DEFAULT 0',
      'trade_fee': 'REAL NOT NULL DEFAULT 0',
      'stop_price': 'REAL',
      'target_price': 'REAL',
      'risk_distance': 'REAL NOT NULL DEFAULT 0',
      'reward_distance': 'REAL NOT NULL DEFAULT 0',
      'risk_value': 'REAL NOT NULL DEFAULT 0',
      'reward_value': 'REAL NOT NULL DEFAULT 0',
      'trade_risk_reward': 'REAL NOT NULL DEFAULT 0',
      'final_roi_percent': 'REAL NOT NULL DEFAULT 0',
      'final_roi_dollar': 'REAL NOT NULL DEFAULT 0',
      'final_risk_reward': 'REAL NOT NULL DEFAULT 0',
      'max_drawdown_price_percent': 'REAL NOT NULL DEFAULT 0',
      'max_drawdown_dollar': 'REAL NOT NULL DEFAULT 0',
      'max_drawdown_margin_percent': 'REAL NOT NULL DEFAULT 0',
      'duration_seconds': 'INTEGER NOT NULL DEFAULT 0',
      'entry_setup': "TEXT NOT NULL DEFAULT ''",
      'entry_reason': "TEXT NOT NULL DEFAULT ''",
      'entry_motivation': "TEXT NOT NULL DEFAULT ''",
      'expected_scenario': "TEXT NOT NULL DEFAULT ''",
    };
    final existing = await db.rawQuery('PRAGMA table_info(trades)');
    final existingNames = existing.map((row) => row['name'] as String).toSet();
    for (final entry in columns.entries) {
      if (!existingNames.contains(entry.key)) {
        await db.execute('ALTER TABLE trades ADD COLUMN ${entry.key} ${entry.value}');
      }
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS trade_images (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trade_id TEXT NOT NULL,
        image_path TEXT NOT NULL,
        FOREIGN KEY(trade_id) REFERENCES trades(trade_id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS trade_pnl_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        trade_id TEXT NOT NULL,
        recorded_at TEXT NOT NULL,
        market_price REAL NOT NULL DEFAULT 0,
        pnl_usdt REAL NOT NULL DEFAULT 0,
        roi_percent REAL NOT NULL DEFAULT 0,
        FOREIGN KEY(trade_id) REFERENCES trades(trade_id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_trades_status_time ON trades(trade_status, entry_time)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_trade_pnl_history_trade_time ON trade_pnl_history(trade_id, recorded_at)');
  }

  Future<void> _createExtendedTradeTables(Database db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS trade_experiences (experience_id TEXT PRIMARY KEY, trade_id TEXT NOT NULL, experience_title TEXT, experience_description TEXT, audio_paths TEXT NOT NULL DEFAULT '[]', experience_created_at TEXT NOT NULL, FOREIGN KEY(trade_id) REFERENCES trades(trade_id) ON DELETE CASCADE)''');
    await db.execute('''CREATE TABLE IF NOT EXISTS experience_images (experience_image_id INTEGER PRIMARY KEY AUTOINCREMENT, experience_id TEXT NOT NULL, image_path TEXT NOT NULL, image_order INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL, FOREIGN KEY(experience_id) REFERENCES trade_experiences(experience_id) ON DELETE CASCADE)''');
    await _createCustomFieldTables(db);
    await _createPreTradeTables(db);
    await _createTradeNotesIfNeeded(db);
    await _createAdvancedNoteTablesIfNeeded(db);
    await _createAnalysisTable(db);
    await _createCustomGalleryTables(db);
  }

  Future<void> _upgradeExtendedTradeSchema(Database db) async {
    final columns=await db.rawQuery('PRAGMA table_info(trade_images)');
    final names=columns.map((r)=>r['name'] as String).toSet();
    final additions=<String,String>{'image_type': "TEXT NOT NULL DEFAULT 'entry'",'image_order':'INTEGER NOT NULL DEFAULT 0','created_at': "TEXT NOT NULL DEFAULT ''"};
    for(final entry in additions.entries){if(!names.contains(entry.key)){await db.execute('ALTER TABLE trade_images ADD COLUMN ${entry.key} ${entry.value}');}}
    await _createExtendedTradeTables(db);
  }

Future<void> _createCustomFieldTables(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE custom_fields (
        field_id INTEGER PRIMARY KEY AUTOINCREMENT,

        field_name TEXT NOT NULL,

        field_type TEXT NOT NULL,

        category TEXT NOT NULL DEFAULT 'عمومی',

        is_required INTEGER NOT NULL DEFAULT 0,

        is_enabled INTEGER NOT NULL DEFAULT 1,

        field_order INTEGER NOT NULL DEFAULT 0,

        options_text TEXT,

        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE trade_custom_values (
        value_id INTEGER PRIMARY KEY AUTOINCREMENT,

        trade_id TEXT NOT NULL,

        field_id INTEGER NOT NULL,

        value_text TEXT,

        created_at TEXT NOT NULL,

        UNIQUE (
          trade_id,
          field_id
        ),

        FOREIGN KEY (trade_id)
          REFERENCES trades (trade_id)
          ON DELETE CASCADE,

        FOREIGN KEY (field_id)
          REFERENCES custom_fields (field_id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_custom_values_trade
      ON trade_custom_values (trade_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_custom_values_field
      ON trade_custom_values (field_id)
    ''');
  }

  Future<void> _createPreTradeTables(
    Database db,
  ) async {
    await db.execute('''
      CREATE TABLE pre_trade_items (
        item_id INTEGER PRIMARY KEY AUTOINCREMENT,

        item_title TEXT NOT NULL,

        category TEXT NOT NULL,

        folder_name TEXT NOT NULL DEFAULT '',

        item_type TEXT NOT NULL,

        is_required INTEGER NOT NULL DEFAULT 0,

        is_enabled INTEGER NOT NULL DEFAULT 1,

        item_order INTEGER NOT NULL DEFAULT 0,

        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE trade_pre_trade_values (
        value_id INTEGER PRIMARY KEY AUTOINCREMENT,

        trade_id TEXT NOT NULL,

        item_id INTEGER NOT NULL,

        value_text TEXT,

        created_at TEXT NOT NULL,

        UNIQUE (
          trade_id,
          item_id
        ),

        FOREIGN KEY (trade_id)
          REFERENCES trades (trade_id)
          ON DELETE CASCADE,

        FOREIGN KEY (item_id)
          REFERENCES pre_trade_items (item_id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_pre_trade_items_category
      ON pre_trade_items (category)
    ''');

    await db.execute('''
      CREATE INDEX idx_pre_trade_items_enabled
      ON pre_trade_items (is_enabled)
    ''');

    await db.execute('''
      CREATE INDEX idx_pre_trade_values_trade
      ON trade_pre_trade_values (trade_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_pre_trade_values_item
      ON trade_pre_trade_values (item_id)
    ''');
  }

  Future<void> _createTradeNotesIfNeeded(
    Database db,
  ) async {
    final tables = await db.rawQuery('''
      SELECT name
      FROM sqlite_master
      WHERE type='table'
      AND name='trade_notes'
    ''');

    if (tables.isEmpty) {
      await db.execute('''
        CREATE TABLE trade_notes (
          id INTEGER PRIMARY KEY AUTOINCREMENT,

          title TEXT NOT NULL,

          content TEXT NOT NULL,

          subject TEXT,

          note_type TEXT NOT NULL DEFAULT 'عمومی',

          asset_symbol TEXT,

          trade_id TEXT,

          source TEXT,

          source_file_name TEXT,

          created_at TEXT NOT NULL,

          updated_at TEXT NOT NULL,

          FOREIGN KEY (trade_id)
            REFERENCES trades(trade_id)
            ON DELETE SET NULL
        )
      ''');
    }

    final tagTables = await db.rawQuery('''
      SELECT name
      FROM sqlite_master
      WHERE type='table'
      AND name='note_tags'
    ''');

    if (tagTables.isEmpty) {
      await db.execute('''
        CREATE TABLE note_tags (
          tag_id INTEGER PRIMARY KEY AUTOINCREMENT,

          tag_name TEXT NOT NULL UNIQUE,

          created_at TEXT NOT NULL
        )
      ''');
    }

    final relationTables = await db.rawQuery('''
      SELECT name
      FROM sqlite_master
      WHERE type='table'
      AND name='trade_note_tags'
    ''');

    if (relationTables.isEmpty) {
      await db.execute('''
        CREATE TABLE trade_note_tags (
          note_id INTEGER NOT NULL,

          tag_id INTEGER NOT NULL,

          PRIMARY KEY (note_id, tag_id),

          FOREIGN KEY (note_id)
            REFERENCES trade_notes(id)
            ON DELETE CASCADE,

          FOREIGN KEY (tag_id)
            REFERENCES note_tags(tag_id)
            ON DELETE CASCADE
        )
      ''');
    }
  }

  Future<void> _createAdvancedNoteTablesIfNeeded(
    Database db,
  ) async {
    final subjectTables = await db.rawQuery('''
      SELECT name
      FROM sqlite_master
      WHERE type='table'
      AND name='note_subjects'
    ''');

    if (subjectTables.isEmpty) {
      await db.execute('''
        CREATE TABLE note_subjects (
          subject_id INTEGER PRIMARY KEY AUTOINCREMENT,

          subject_name TEXT NOT NULL,

          parent_id INTEGER,

          created_at TEXT NOT NULL,

          updated_at TEXT NOT NULL,

          FOREIGN KEY (parent_id)
            REFERENCES note_subjects(subject_id)
            ON DELETE SET NULL
        )
      ''');
    }

    final relationTables = await db.rawQuery('''
      SELECT name
      FROM sqlite_master
      WHERE type='table'
      AND name='trade_note_subjects'
    ''');

    if (relationTables.isEmpty) {
      await db.execute('''
        CREATE TABLE trade_note_subjects (
          note_id INTEGER NOT NULL,

          subject_id INTEGER NOT NULL,

          PRIMARY KEY (note_id, subject_id),

          FOREIGN KEY (note_id)
            REFERENCES trade_notes(id)
            ON DELETE CASCADE,

          FOREIGN KEY (subject_id)
            REFERENCES note_subjects(subject_id)
            ON DELETE CASCADE
        )
      ''');
    }

    final mediaTables = await db.rawQuery('''
      SELECT name
      FROM sqlite_master
      WHERE type='table'
      AND name='trade_note_media'
    ''');

    if (mediaTables.isEmpty) {
      await db.execute('''
        CREATE TABLE trade_note_media (
          media_id INTEGER PRIMARY KEY AUTOINCREMENT,

          note_id INTEGER NOT NULL,

          media_type TEXT NOT NULL,

          file_path TEXT NOT NULL,

          file_name TEXT,

          media_order INTEGER NOT NULL DEFAULT 0,

          created_at TEXT NOT NULL,

          FOREIGN KEY (note_id)
            REFERENCES trade_notes(id)
            ON DELETE CASCADE
        )
      ''');
    }
  }

  Future<void> _createAnalysisTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS analyses (
        analysis_id TEXT PRIMARY KEY,
        asset_symbol TEXT NOT NULL DEFAULT 'GOLDUSDT',
        timeframe TEXT NOT NULL DEFAULT '15m',
        title TEXT NOT NULL DEFAULT '',
        content TEXT NOT NULL DEFAULT '',
        target_price REAL,
        target_title TEXT NOT NULL DEFAULT '',
        website_url TEXT NOT NULL DEFAULT 'https://www.tradingview.com/chart/',
        image_paths TEXT NOT NULL DEFAULT '[]',
        audio_paths TEXT NOT NULL DEFAULT '[]',
        status TEXT NOT NULL DEFAULT 'valid',
        created_at TEXT NOT NULL,
        triggered_at TEXT
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_analyses_status_symbol
      ON analyses(status, asset_symbol)
    ''');
  }

  Future<void> _createCustomGalleryTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_gallery_topics (
        topic_id INTEGER PRIMARY KEY AUTOINCREMENT,
        topic_name TEXT NOT NULL UNIQUE,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_gallery_images (
        image_id INTEGER PRIMARY KEY AUTOINCREMENT,
        topic_id INTEGER NOT NULL,
        image_path TEXT NOT NULL,
        image_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (topic_id)
          REFERENCES custom_gallery_topics(topic_id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_custom_gallery_images_topic
      ON custom_gallery_images(topic_id)
    ''');
  }
}

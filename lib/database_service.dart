// // database_service.dart
// import 'package:sqflite/sqflite.dart';
// import 'package:path/path.dart';

// class InventoryDatabase {
//   static const _databaseName = "inventory.db";
//   static const _databaseVersion = 2;

//   // Add inMemory constructor
//   factory InventoryDatabase.inMemory() {
//     return InventoryDatabase._init(inMemory: true);
//   }

//   static final InventoryDatabase instance = InventoryDatabase._init();
//   Database? _database;
//   Database? get databaseRef => _database;
//   final bool _inMemory;

//   InventoryDatabase._init({bool inMemory = false}) : _inMemory = inMemory;

//   Future<Database> get database async {
//     return _database ??= await _initDatabase();
//   }

//   Future<Database> _initDatabase() async {
//     final dbPath = _inMemory ? ':memory:' : await getDatabasesPath();
//     final path = _inMemory ? ':memory:' : join(dbPath, _databaseName);

//     return await openDatabase(
//       path,
//       version: _databaseVersion,
//       onCreate: _onCreate,
//       onUpgrade: _onUpgrade,
//       onConfigure: (db) async {
//         await db.execute('PRAGMA foreign_keys = ON');
//         await db.execute('PRAGMA journal_mode = WAL');
//       },
//     );
//   }

//   Future<void> _onCreate(Database db, int version) async {
//     await db.execute('''
//       CREATE TABLE inventory (
//         id INTEGER PRIMARY KEY AUTOINCREMENT,
//         name TEXT NOT NULL,
//         qty INTEGER NOT NULL CHECK(qty BETWEEN 0 AND 1000),
//         last_updated INTEGER NOT NULL,
//         category TEXT DEFAULT NULL
//       )
//     ''');

//     await db.execute('''
//       CREATE VIRTUAL TABLE IF NOT EXISTS inventory_fts USING fts5(
//         id UNINDEXED,
//         name,
//         category,
//         content='inventory',
//         tokenize='porter unicode61'
//       )
//     ''');

//     await db.execute('''
//       CREATE INDEX idx_inventory_quickaccess
//       ON inventory(qty, last_updated, category)
//     ''');
//   }

//   Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {}

//   Future<void> close() async {
//     if (_database != null) {
//       await _database!.close();
//       _database = null;
//     }
//   }
// }

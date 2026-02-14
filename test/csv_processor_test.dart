import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:izam_mobile_team_task_feb_26/bloc/inventory_bloc.dart';
import 'package:izam_mobile_team_task_feb_26/database/database_service.dart';
import 'package:izam_mobile_team_task_feb_26/isolates/csv_processor_isolate.dart';
import 'package:izam_mobile_team_task_feb_26/repositories/inventory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('CSV Processor Tests', () {
    late InventoryDatabase database;
    late InventoryRepository repository;
    late InventoryBloc bloc;
    late String testCsvPath;

    setUp(() async {
      database = InventoryDatabase.inMemory();
      repository = InventoryRepository(database);
      bloc = InventoryBloc(repository);

      testCsvPath = '${Directory.systemTemp.path}/test_inventory.csv';

      const csvContent = '''id,name,qty,price,category,last_updated
1,Valid Item 1,100,50.00,electronics,2025-05-04T14:56:17.879934
2,"Item,With,Commas",200,75.50,home,2025-05-04T14:55:17.879934
3,Valid Item 3,300,100.00,books,2025-05-04T14:54:17.879934
4,Invalid Negative Qty,-5,25.00,toys,2025-05-04T14:53:17.879934
5,Valid Item 5,500,150.00,sports,2025-05-04T14:52:17.879934
6,Invalid Overflow Qty,2000,200.00,music,2025-05-04T14:51:17.879934
7,Valid Item 7,700,175.00,clothing,2025-05-04T14:50:17.879934
8,Missing Qty,,80.00,food,2025-05-04T14:49:17.879934
9,Valid Item 9,900,225.00,garden,2025-05-04T14:48:17.879934
10,Invalid Price,100,invalid,auto,2025-05-04T14:47:17.879934
11,Valid Item 11,50,30.00,office,2025-05-04T14:46:17.879934
12,L"quoted"Item,150,45.00,tech,2025-05-04T14:45:17.879934
13,Valid Item 13,250,60.00,kitchen,2025-05-04T14:44:17.879934''';

      await File(testCsvPath).writeAsString(csvContent);
    });

    tearDown(() async {
      await bloc.close();
      await database.close();

      if (await File(testCsvPath).exists()) {
        await File(testCsvPath).delete();
      }
    });

    test('Process CSV with error detection', () async {
      final progressUpdates = <ProgressUpdate>[];

      final summary = await CsvProcessor.processFile(
        filePath: testCsvPath,
        bloc: bloc,
        onProgress: (update) {
          progressUpdates.add(update);
        },
      );

      await Future.delayed(const Duration(milliseconds: 3000));

      expect(summary.processed, greaterThan(0));
      expect(summary.succeeded, greaterThan(0));
      expect(summary.failed, greaterThanOrEqualTo(5));
      expect(summary.errors.length, greaterThanOrEqualTo(5));

      final errorReasons = summary.errors.map((e) => e.reason).toList();
      expect(
        errorReasons.any(
          (r) => r.contains('Qty out of range') || r.contains('negative'),
        ),
        true,
      );

      final count = await repository.getItemCount();
      expect(count, greaterThan(0));
    });

    test('Progress callbacks are triggered', () async {
      final progressUpdates = <ProgressUpdate>[];

      await CsvProcessor.processFile(
        filePath: testCsvPath,
        bloc: bloc,
        onProgress: (update) {
          progressUpdates.add(update);
        },
      );

      await Future.delayed(const Duration(milliseconds: 3000));

      expect(progressUpdates.isNotEmpty, true);
    });

    test('Error list contains line numbers', () async {
      final summary = await CsvProcessor.processFile(
        filePath: testCsvPath,
        bloc: bloc,
      );

      await Future.delayed(const Duration(milliseconds: 3000));

      expect(summary.errors.isNotEmpty, true);

      for (final error in summary.errors) {
        expect(error.lineNumber, greaterThan(0));
        expect(error.line.isNotEmpty, true);
        expect(error.reason.isNotEmpty, true);
      }
    });

    test('Valid records are processed correctly', () async {
      final summary = await CsvProcessor.processFile(
        filePath: testCsvPath,
        bloc: bloc,
      );

      await Future.delayed(const Duration(milliseconds: 3000));

      expect(summary.succeeded, greaterThan(0));

      final count = await repository.getItemCount();
      expect(count, summary.succeeded);
    });

    test('Duration is measured', () async {
      final summary = await CsvProcessor.processFile(
        filePath: testCsvPath,
        bloc: bloc,
      );

      await Future.delayed(const Duration(milliseconds: 3000));

      expect(summary.duration.inMilliseconds, greaterThan(0));
    });

    test('Large file with progress every 1000 lines', () async {
      final largeCsvPath = '${Directory.systemTemp.path}/large_test.csv';
      final buffer = StringBuffer('id,name,qty,price,category,last_updated\n');

      for (int i = 1; i <= 2500; i++) {
        if (i % 100 == 0) {
          buffer.write(
            '$i,Invalid Item $i,-1,50.00,test,2025-05-04T14:56:17.879934\n',
          );
        } else {
          buffer.write(
            '$i,Valid Item $i,${i % 1000},50.00,test,2025-05-04T14:56:17.879934\n',
          );
        }
      }

      await File(largeCsvPath).writeAsString(buffer.toString());

      final progressUpdates = <ProgressUpdate>[];

      final summary = await CsvProcessor.processFile(
        filePath: largeCsvPath,
        bloc: bloc,
        onProgress: (update) {
          progressUpdates.add(update);
        },
      );

      await Future.delayed(const Duration(milliseconds: 5000));

      expect(progressUpdates.length, greaterThanOrEqualTo(2));

      final progressAt1000 = progressUpdates
          .where((p) => p.processed >= 1000)
          .toList();
      expect(progressAt1000.isNotEmpty, true);

      expect(summary.processed, 2500);
      expect(summary.failed, greaterThanOrEqualTo(20));

      if (await File(largeCsvPath).exists()) {
        await File(largeCsvPath).delete();
      }
    });

    test('Malformed CSV rows are detected', () async {
      final malformedCsvPath = '${Directory.systemTemp.path}/malformed.csv';
      final csvContent = '''id,name,qty,price,category,last_updated
1,Item 1,100,50.00,cat,2025-05-04T14:56:17.879934
2,Item 2
3,Item 3,300,75.00,cat,2025-05-04T14:56:17.879934
4,Item 4,,,cat,2025-05-04T14:56:17.879934
5,Item 5,500,100.00,cat,2025-05-04T14:56:17.879934''';

      await File(malformedCsvPath).writeAsString(csvContent);

      final summary = await CsvProcessor.processFile(
        filePath: malformedCsvPath,
        bloc: bloc,
      );

      await Future.delayed(const Duration(milliseconds: 3000));

      expect(summary.errors.length, greaterThanOrEqualTo(2));

      if (await File(malformedCsvPath).exists()) {
        await File(malformedCsvPath).delete();
      }
    });
  });
}

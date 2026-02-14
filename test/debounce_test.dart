import 'package:flutter_test/flutter_test.dart';
import 'package:izam_mobile_team_task_feb_26/bloc/inventory_bloc.dart';
import 'package:izam_mobile_team_task_feb_26/database/database_service.dart';
import 'package:izam_mobile_team_task_feb_26/repositories/inventory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Debounce Tests', () {
    late InventoryDatabase database;
    late InventoryRepository repository;
    late InventoryBloc bloc;

    setUp(() async {
      database = InventoryDatabase.inMemory();
      repository = InventoryRepository(database);
      bloc = InventoryBloc(repository);
    });

    tearDown(() async {
      await bloc.close();
      await database.close();
    });

    test('Burst of updates reduced to one per 500ms', () async {
      final updates = <DateTime>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          updates.add(DateTime.now());
        }
      });

      final startTime = DateTime.now();

      for (int i = 0; i < 10; i++) {
        bloc.add(UpdateQuantity(itemId: 1, name: 'Test Item', qty: 100 + i));
        await Future.delayed(const Duration(milliseconds: 50));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      final item = await repository.getItem(1);
      expect(item.qty, 109);

      expect(updates.length, 1);

      final elapsed = DateTime.now().difference(startTime);
      expect(elapsed.inMilliseconds, greaterThan(500));
    });

    test('Multiple items debounced independently', () async {
      final successStates = <InventorySuccess>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
        }
      });

      for (int i = 0; i < 5; i++) {
        bloc.add(UpdateQuantity(itemId: 1, name: 'Item 1', qty: 10 + i));
        bloc.add(UpdateQuantity(itemId: 2, name: 'Item 2', qty: 20 + i));
        await Future.delayed(const Duration(milliseconds: 50));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      final item1 = await repository.getItem(1);
      final item2 = await repository.getItem(2);

      expect(item1.qty, 14);
      expect(item2.qty, 24);
    });

    test('Rapid consecutive updates to same item', () async {
      final updateTimes = <DateTime>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          updateTimes.add(DateTime.now());
        }
      });

      bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: 10));
      await Future.delayed(const Duration(milliseconds: 100));

      bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: 20));
      await Future.delayed(const Duration(milliseconds: 100));

      bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: 30));

      await Future.delayed(const Duration(milliseconds: 700));

      final item = await repository.getItem(1);
      expect(item.qty, 30);

      expect(updateTimes.length, 1);
    });

    test('Debounce timer resets on new update', () async {
      bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: 10));

      await Future.delayed(const Duration(milliseconds: 300));

      bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: 20));

      await Future.delayed(const Duration(milliseconds: 400));

      final count = await repository.getItemCount();
      expect(count, 0);

      await Future.delayed(const Duration(milliseconds: 200));

      final item = await repository.getItem(1);
      expect(item.qty, 20);
    });
  });
}

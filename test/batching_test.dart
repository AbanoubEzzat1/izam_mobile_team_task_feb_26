import 'package:flutter_test/flutter_test.dart';
import 'package:izam_mobile_team_task_feb_26/bloc/inventory_bloc.dart';
import 'package:izam_mobile_team_task_feb_26/database/database_service.dart';
import 'package:izam_mobile_team_task_feb_26/repositories/inventory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Batching Tests', () {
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

    test('Batch writes after 10 valid events', () async {
      final successStates = <InventorySuccess>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
        }
      });

      for (int i = 1; i <= 10; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      expect(successStates.length, 1);
      expect(successStates[0].updatedCount, 10);

      final count = await repository.getItemCount();
      expect(count, 10);
    });

    test('Batch writes after 2 seconds of idle time', () async {
      final successStates = <InventorySuccess>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
        }
      });

      for (int i = 1; i <= 5; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      expect(successStates.isEmpty, true);

      await Future.delayed(const Duration(milliseconds: 1500));

      expect(successStates.length, 1);
      expect(successStates[0].updatedCount, 5);

      final count = await repository.getItemCount();
      expect(count, 5);
    });

    test('Multiple batches with exact size boundaries', () async {
      final successStates = <InventorySuccess>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
        }
      });

      for (int i = 1; i <= 25; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 5));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      expect(successStates.length, 2);
      expect(successStates[0].updatedCount, 10);
      expect(successStates[1].updatedCount, 10);

      await Future.delayed(const Duration(milliseconds: 2100));

      expect(successStates.length, 3);
      expect(successStates[2].updatedCount, 5);

      final count = await repository.getItemCount();
      expect(count, 25);
    });

    test('Idle timer resets on new updates', () async {
      final successStates = <InventorySuccess>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
        }
      });

      for (int i = 1; i <= 3; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 1200));
      expect(successStates.isEmpty, true);

      bloc.add(UpdateQuantity(itemId: 4, name: 'Item 4', qty: 40));

      await Future.delayed(const Duration(milliseconds: 1200));
      expect(successStates.isEmpty, true);

      await Future.delayed(const Duration(milliseconds: 1000));

      expect(successStates.length, 1);
      expect(successStates[0].updatedCount, 4);
    });

    test('Batch size takes precedence over idle timer', () async {
      final successStates = <InventorySuccess>[];
      final timestamps = <DateTime>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
          timestamps.add(DateTime.now());
        }
      });

      final startTime = DateTime.now();

      for (int i = 1; i <= 10; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      expect(successStates.length, 1);

      final elapsed = timestamps[0].difference(startTime);
      expect(elapsed.inMilliseconds, lessThan(2000));
    });

    test('Empty batches are not written', () async {
      final successStates = <InventorySuccess>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
        }
      });

      await Future.delayed(const Duration(milliseconds: 2500));

      expect(successStates.isEmpty, true);

      final count = await repository.getItemCount();
      expect(count, 0);
    });

    test('Batching works with debounced updates', () async {
      final successStates = <InventorySuccess>[];

      bloc.state.listen((state) {
        if (state is InventorySuccess) {
          successStates.add(state);
        }
      });

      for (int i = 1; i <= 15; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));

        if (i <= 10) {
          await Future.delayed(const Duration(milliseconds: 50));
        }
      }

      await Future.delayed(const Duration(milliseconds: 700));

      expect(successStates.length, 1);
      expect(successStates[0].updatedCount, 10);

      final count = await repository.getItemCount();
      expect(count, 15);
    });
  });
}

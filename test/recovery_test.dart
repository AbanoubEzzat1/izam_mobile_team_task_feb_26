import 'package:flutter_test/flutter_test.dart';
import 'package:izam_mobile_team_task_feb_26/bloc/inventory_bloc.dart';
import 'package:izam_mobile_team_task_feb_26/database/database_service.dart';
import 'package:izam_mobile_team_task_feb_26/models/item.dart';
import 'package:izam_mobile_team_task_feb_26/repositories/inventory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class FailingRepository extends InventoryRepository {
  int attemptCount = 0;
  int failUntilAttempt;

  FailingRepository(super.database, this.failUntilAttempt);

  @override
  Future<void> bulkUpdate(List<Item> items) async {
    attemptCount++;
    if (attemptCount < failUntilAttempt) {
      throw Exception('Simulated database error');
    }
    await super.bulkUpdate(items);
  }
}

class AlwaysFailingRepository extends InventoryRepository {
  int attemptCount = 0;

  AlwaysFailingRepository(super.database);

  @override
  Future<void> bulkUpdate(List<Item> items) async {
    attemptCount++;
    throw Exception('Simulated persistent database error');
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Recovery Tests', () {
    late InventoryDatabase database;

    setUp(() async {
      database = InventoryDatabase.inMemory();
    });

    tearDown(() async {
      await database.close();
    });

    test('Successful retry after first failure', () async {
      final repository = FailingRepository(database, 2);
      final bloc = InventoryBloc(repository);

      final states = <InventoryState>[];
      bloc.state.listen((state) {
        states.add(state);
      });

      for (int i = 1; i <= 10; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      await Future.delayed(const Duration(seconds: 2));

      expect(repository.attemptCount, 2);

      expect(states.any((s) => s is InventorySuccess), true);

      final count = await repository.getItemCount();
      expect(count, 10);

      await bloc.close();
    });

    test(
      'Successful retry after second failure with exponential backoff',
      () async {
        final repository = FailingRepository(database, 3);
        final bloc = InventoryBloc(repository);

        final timestamps = <DateTime>[];
        bloc.state.listen((state) {
          timestamps.add(DateTime.now());
        });

        for (int i = 1; i <= 10; i++) {
          bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
        }

        await Future.delayed(const Duration(milliseconds: 700));

        await Future.delayed(const Duration(seconds: 5));

        expect(repository.attemptCount, 3);

        if (timestamps.length >= 3) {
          final firstRetry = timestamps[1].difference(timestamps[0]);
          final secondRetry = timestamps[2].difference(timestamps[1]);

          expect(firstRetry.inMilliseconds, greaterThanOrEqualTo(900));
          expect(secondRetry.inMilliseconds, greaterThanOrEqualTo(1900));
        }

        final count = await repository.getItemCount();
        expect(count, 10);

        await bloc.close();
      },
    );

    test('Max 3 retries then failure', () async {
      final repository = AlwaysFailingRepository(database);
      final bloc = InventoryBloc(repository);

      final states = <InventoryState>[];
      bloc.state.listen((state) {
        states.add(state);
      });

      for (int i = 1; i <= 10; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      await Future.delayed(const Duration(seconds: 8));

      expect(repository.attemptCount, 4);

      expect(states.any((s) => s is InventoryError), true);

      final errorState = states.whereType<InventoryError>().first;
      expect(errorState.message, contains('Failed after'));

      final count = await repository.getItemCount();
      expect(count, 0);

      await bloc.close();
    });

    test('Exponential backoff timing: 1s, 2s, 4s', () async {
      final repository = AlwaysFailingRepository(database);
      final bloc = InventoryBloc(repository);

      final timestamps = <DateTime>[];
      bloc.state.listen((state) {
        timestamps.add(DateTime.now());
      });

      for (int i = 1; i <= 10; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      await Future.delayed(const Duration(seconds: 8));

      expect(timestamps.length, greaterThanOrEqualTo(4));

      if (timestamps.length >= 4) {
        final delay1 = timestamps[1].difference(timestamps[0]);
        final delay2 = timestamps[2].difference(timestamps[1]);
        final delay3 = timestamps[3].difference(timestamps[2]);

        expect(delay1.inMilliseconds, greaterThanOrEqualTo(900));
        expect(delay1.inMilliseconds, lessThan(1500));

        expect(delay2.inMilliseconds, greaterThanOrEqualTo(1900));
        expect(delay2.inMilliseconds, lessThan(2500));

        expect(delay3.inMilliseconds, greaterThanOrEqualTo(3900));
        expect(delay3.inMilliseconds, lessThan(4500));
      }

      await bloc.close();
    });

    test('Recovery succeeds on third attempt', () async {
      final repository = FailingRepository(database, 4);
      final bloc = InventoryBloc(repository);

      final states = <InventoryState>[];
      bloc.state.listen((state) {
        states.add(state);
      });

      for (int i = 1; i <= 10; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      await Future.delayed(const Duration(seconds: 8));

      expect(repository.attemptCount, 4);

      expect(states.any((s) => s is InventorySuccess), true);

      final count = await repository.getItemCount();
      expect(count, 10);

      await bloc.close();
    });

    test('Multiple batches with independent retry logic', () async {
      final repository = FailingRepository(database, 2);
      final bloc = InventoryBloc(repository);

      for (int i = 1; i <= 10; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));
      await Future.delayed(const Duration(seconds: 2));

      repository.attemptCount = 0;
      repository.failUntilAttempt = 2;

      for (int i = 11; i <= 20; i++) {
        bloc.add(UpdateQuantity(itemId: i, name: 'Item $i', qty: i * 10));
      }

      await Future.delayed(const Duration(milliseconds: 700));
      await Future.delayed(const Duration(seconds: 2));

      final count = await repository.getItemCount();
      expect(count, 20);

      await bloc.close();
    });
  });
}

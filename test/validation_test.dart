import 'package:flutter_test/flutter_test.dart';
import 'package:izam_mobile_team_task_feb_26/bloc/inventory_bloc.dart';
import 'package:izam_mobile_team_task_feb_26/database/database_service.dart';
import 'package:izam_mobile_team_task_feb_26/repositories/inventory_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('Validation Tests', () {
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

    test('Invalid quantities never reach database - negative values', () async {
      bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: -1));
      bloc.add(UpdateQuantity(itemId: 2, name: 'Item', qty: -100));
      bloc.add(UpdateQuantity(itemId: 3, name: 'Item', qty: -5));

      await Future.delayed(const Duration(milliseconds: 700));

      final count = await repository.getItemCount();
      expect(count, 0);
    });

    test('Invalid quantities never reach database - overflow values', () async {
      bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: 1001));
      bloc.add(UpdateQuantity(itemId: 2, name: 'Item', qty: 2000));
      bloc.add(UpdateQuantity(itemId: 3, name: 'Item', qty: 5000));

      await Future.delayed(const Duration(milliseconds: 700));

      final count = await repository.getItemCount();
      expect(count, 0);
    });

    test('Valid quantities at boundaries are accepted', () async {
      bloc.add(UpdateQuantity(itemId: 1, name: 'Item 1', qty: 0));
      bloc.add(UpdateQuantity(itemId: 2, name: 'Item 2', qty: 1000));

      await Future.delayed(const Duration(milliseconds: 700));

      final item1 = await repository.getItem(1);
      final item2 = await repository.getItem(2);

      expect(item1.qty, 0);
      expect(item2.qty, 1000);
    });

    test('Mixed valid and invalid quantities', () async {
      final states = <InventoryState>[];

      bloc.state.listen((state) {
        states.add(state);
      });

      bloc.add(UpdateQuantity(itemId: 1, name: 'Valid', qty: 100));
      bloc.add(UpdateQuantity(itemId: 2, name: 'Invalid Low', qty: -5));
      bloc.add(UpdateQuantity(itemId: 3, name: 'Valid', qty: 500));
      bloc.add(UpdateQuantity(itemId: 4, name: 'Invalid High', qty: 1500));
      bloc.add(UpdateQuantity(itemId: 5, name: 'Valid', qty: 250));

      await Future.delayed(const Duration(milliseconds: 700));

      final count = await repository.getItemCount();
      expect(count, 3);

      final item1 = await repository.getItem(1);
      final item3 = await repository.getItem(3);
      final item5 = await repository.getItem(5);

      expect(item1.qty, 100);
      expect(item3.qty, 500);
      expect(item5.qty, 250);

      expect(() => repository.getItem(2), throwsA(isA<Exception>()));
      expect(() => repository.getItem(4), throwsA(isA<Exception>()));
    });

    test('Validation happens before debouncing', () async {
      for (int i = 0; i < 10; i++) {
        bloc.add(UpdateQuantity(itemId: 1, name: 'Item', qty: -1));
        await Future.delayed(const Duration(milliseconds: 50));
      }

      await Future.delayed(const Duration(milliseconds: 700));

      final count = await repository.getItemCount();
      expect(count, 0);
    });

    test('Valid range is 0 to 1000 inclusive', () async {
      final testCases = [
        (id: 1, qty: -1, valid: false),
        (id: 2, qty: 0, valid: true),
        (id: 3, qty: 500, valid: true),
        (id: 4, qty: 1000, valid: true),
        (id: 5, qty: 1001, valid: false),
      ];

      for (final testCase in testCases) {
        bloc.add(
          UpdateQuantity(
            itemId: testCase.id,
            name: 'Item ${testCase.id}',
            qty: testCase.qty,
          ),
        );
      }

      await Future.delayed(const Duration(milliseconds: 700));

      final count = await repository.getItemCount();
      expect(count, 3);

      final validIds = testCases.where((t) => t.valid).map((t) => t.id);
      for (final id in validIds) {
        final item = await repository.getItem(id);
        expect(item.qty, testCases.firstWhere((t) => t.id == id).qty);
      }
    });
  });
}

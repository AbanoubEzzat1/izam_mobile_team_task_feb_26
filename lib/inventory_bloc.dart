// import 'dart:async';
// import 'dart:math';
// import '../models/item.dart';
// import '../repositories/inventory_repository.dart';

// enum InventoryEventType { update }

// class InventoryEvent {
//   final InventoryEventType type;
//   final Item item;
//   final DateTime timestamp;

//   InventoryEvent(this.type, this.item) : timestamp = DateTime.now();
// }

// class InventoryState {
//   final List<Item> items;
//   final int pendingWrites;
//   final bool hasError;
//   final String? errorMessage;

//   InventoryState({
//     this.items = const [],
//     this.pendingWrites = 0,
//     this.hasError = false,
//     this.errorMessage,
//   });

//   InventoryState copyWith({
//     List<Item>? items,
//     int? pendingWrites,
//     bool? hasError,
//     String? errorMessage,
//   }) {
//     return InventoryState(
//       items: items ?? this.items,
//       pendingWrites: pendingWrites ?? this.pendingWrites,
//       hasError: hasError ?? this.hasError,
//       errorMessage: errorMessage ?? this.errorMessage,
//     );
//   }
// }

// class InventoryBloc {
//   final InventoryRepository _repository;
//   final _inputController = StreamController<InventoryEvent>();
//   final _stateController = StreamController<InventoryState>.broadcast();

//   late final Stream<InventoryState> state;

//   final List<Item> _pendingItems = [];
//   Timer? _batchTimer;
//   bool _isWriting = false;
//   final Map<int, Timer> _itemTimers = {};

//   static const int _maxBatchSize = 10;
//   static const Duration _idleTimeout = Duration(seconds: 2);
//   static const Duration _debounceTime = Duration(milliseconds: 500);
//   static const int _maxRetries = 3;

//   InventoryBloc({required InventoryRepository repository})
//       : _repository = repository {
//     state = _stateController.stream;

//     _inputController.stream
//         .transform(_debounceTransformer())
//         .where(_validateQuantity)
//         .listen(_handleEvent);

//     _startBatchTimer();
//   }

//   StreamTransformer<InventoryEvent, InventoryEvent> _debounceTransformer() {
//     return StreamTransformer.fromHandlers(
//       handleData: (event, sink) {
//         _itemTimers[event.item.id]?.cancel();
//         _itemTimers[event.item.id] = Timer(_debounceTime, () {
//           _itemTimers.remove(event.item.id);
//           sink.add(event);
//         });
//       },
//     );
//   }

//   bool _validateQuantity(InventoryEvent event) {
//     return event.item.qty >= 0 && event.item.qty <= 1000;
//   }

//   void _handleEvent(InventoryEvent event) {
//     _pendingItems.add(event.item);
//     _stateController.add(InventoryState(
//       pendingWrites: _pendingItems.length,
//     ));

//     if (_pendingItems.length >= _maxBatchSize) {
//       _flushBatch();
//     }
//   }

//   void _startBatchTimer() {
//     _batchTimer?.cancel();
//     _batchTimer = Timer.periodic(_idleTimeout, (_) {
//       if (_pendingItems.isNotEmpty && !_isWriting) {
//         _flushBatch();
//       }
//     });
//   }

//   Future<void> _flushBatch() async {
//     if (_pendingItems.isEmpty || _isWriting) return;

//     _isWriting = true;
//     _batchTimer?.cancel();

//     final itemsToWrite = List<Item>.from(_pendingItems);
//     _pendingItems.clear();

//     await _writeWithRetry(itemsToWrite, retryCount: 0);

//     _isWriting = false;
//     _startBatchTimer();
//   }

//   Future<void> _writeWithRetry(List<Item> items,
//       {required int retryCount}) async {
//     try {
//       await _repository.bulkUpdate(items);
//       _stateController.add(InventoryState(
//         pendingWrites: _pendingItems.length,
//       ));
//     } catch (e) {
//       if (retryCount < _maxRetries) {
//         final backoffDuration = Duration(seconds: pow(2, retryCount).toInt());
//         await Future.delayed(backoffDuration);
//         await _writeWithRetry(items, retryCount: retryCount + 1);
//       } else {
//         _stateController.add(InventoryState(
//           hasError: true,
//           errorMessage: 'Failed to write batch after $_maxRetries retries',
//           pendingWrites: _pendingItems.length,
//         ));
//         _pendingItems.addAll(items);
//       }
//     }
//   }

//   void addUpdate(Item item) {
//     _inputController.add(InventoryEvent(InventoryEventType.update, item));
//   }

//   Future<void> dispose() async {
//     await _flushBatch();
//     for (final timer in _itemTimers.values) {
//       timer.cancel();
//     }
//     _itemTimers.clear();
//     await _inputController.close();
//     await _stateController.close();
//     _batchTimer?.cancel();
//   }
// }

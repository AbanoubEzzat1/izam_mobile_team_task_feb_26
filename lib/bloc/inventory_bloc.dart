import 'dart:async';
import '../models/item.dart';
import '../repositories/inventory_repository.dart';

abstract class InventoryEvent {
  final DateTime timestamp = DateTime.now();
}

class UpdateQuantity extends InventoryEvent {
  final int itemId;
  final String name;
  final int qty;
  final String? category;

  UpdateQuantity({
    required this.itemId,
    required this.name,
    required this.qty,
    this.category,
  });
}

abstract class InventoryState {}

class InventoryInitial extends InventoryState {}

class InventoryUpdating extends InventoryState {}

class InventorySuccess extends InventoryState {
  final int updatedCount;
  InventorySuccess(this.updatedCount);
}

class InventoryError extends InventoryState {
  final String message;
  InventoryError(this.message);
}

class InventoryBloc {
  final InventoryRepository _repository;
  final _inputController = StreamController<InventoryEvent>();
  late final StreamController<InventoryState> _stateController;
  late final Stream<InventoryState> _state;

  final Map<int, Timer> _debounceTimers = {};
  final Map<int, UpdateQuantity> _pendingUpdates = {};
  final List<Item> _batchBuffer = [];
  Timer? _idleTimer;
  StreamSubscription? _subscription;

  static const int maxBatchSize = 10;
  static const Duration debounceDuration = Duration(milliseconds: 500);
  static const Duration idleDuration = Duration(seconds: 2);
  static const int maxRetries = 3;

  InventoryBloc(this._repository) {
    _stateController = StreamController<InventoryState>.broadcast();
    _state = _stateController.stream;

    _subscription = _inputController.stream.listen(_processEvent);
  }

  Stream<InventoryState> get state => _state;

  void add(InventoryEvent event) {
    _inputController.add(event);
  }

  void _processEvent(InventoryEvent event) {
    if (event is UpdateQuantity) {
      _handleUpdateQuantity(event);
    }
  }

  void _handleUpdateQuantity(UpdateQuantity event) {
    if (!_isValidQuantity(event.qty)) {
      return;
    }

    _debounceTimers[event.itemId]?.cancel();

    _pendingUpdates[event.itemId] = event;

    _debounceTimers[event.itemId] = Timer(debounceDuration, () {
      final update = _pendingUpdates.remove(event.itemId);
      if (update != null) {
        _addToBatch(update);
      }
      _debounceTimers.remove(event.itemId);
    });
  }

  bool _isValidQuantity(int qty) {
    return qty >= 0 && qty <= 1000;
  }

  void _addToBatch(UpdateQuantity event) {
    final item = Item(
      id: event.itemId,
      name: event.name,
      qty: event.qty,
      lastUpdated: event.timestamp,
      category: event.category,
    );

    _batchBuffer.add(item);

    _resetIdleTimer();

    if (_batchBuffer.length >= maxBatchSize) {
      _flushBatch();
    }
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(idleDuration, () {
      if (_batchBuffer.isNotEmpty) {
        _flushBatch();
      }
    });
  }

  Future<void> _flushBatch() async {
    if (_batchBuffer.isEmpty) return;

    _idleTimer?.cancel();

    final itemsToWrite = List<Item>.from(_batchBuffer);
    _batchBuffer.clear();

    await _writeBatchWithRetry(itemsToWrite);
  }

  Future<void> _writeBatchWithRetry(List<Item> items, [int attempt = 0]) async {
    try {
      _stateController.add(InventoryUpdating());
      await _repository.bulkUpdate(items);
      _stateController.add(InventorySuccess(items.length));
    } catch (e) {
      if (attempt < maxRetries) {
        final delay = Duration(seconds: 1 << attempt);
        await Future.delayed(delay);
        await _writeBatchWithRetry(items, attempt + 1);
      } else {
        _stateController
            .add(InventoryError('Failed after $maxRetries retries: $e'));
      }
    }
  }

  Future<void> close() async {
    await _flushBatch();

    for (var timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    _pendingUpdates.clear();
    _idleTimer?.cancel();

    await _subscription?.cancel();
    await _inputController.close();
    await _stateController.close();
  }
}

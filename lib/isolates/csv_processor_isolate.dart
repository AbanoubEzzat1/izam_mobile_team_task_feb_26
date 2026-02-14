import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:csv/csv.dart';
import 'package:izam_mobile_team_task_feb_26/bloc/inventory_bloc.dart';

class CsvError {
  final int lineNumber;
  final String line;
  final String reason;

  CsvError({
    required this.lineNumber,
    required this.line,
    required this.reason,
  });
}

class CsvProcessorSummary {
  final int processed;
  final int succeeded;
  final int failed;
  final Duration duration;
  final List<CsvError> errors;

  CsvProcessorSummary({
    required this.processed,
    required this.succeeded,
    required this.failed,
    required this.duration,
    required this.errors,
  });
}

class ProgressUpdate {
  final int processed;
  final int total;

  ProgressUpdate({required this.processed, required this.total});
}

class IsolateMessage {
  final String filePath;
  final SendPort sendPort;

  IsolateMessage({required this.filePath, required this.sendPort});
}

class CsvProcessor {
  static Future<CsvProcessorSummary> processFile({
    required String filePath,
    required InventoryBloc bloc,
    void Function(ProgressUpdate)? onProgress,
  }) async {
    final receivePort = ReceivePort();
    final completer = Completer<CsvProcessorSummary>();

    await Isolate.spawn(
      parseCSVIsolate,
      IsolateMessage(filePath: filePath, sendPort: receivePort.sendPort),
    );

    final errors = <CsvError>[];
    int processed = 0;
    int succeeded = 0;
    int failed = 0;
    DateTime? startTime;

    receivePort.listen((message) {
      if (message is Map<String, dynamic>) {
        if (message['type'] == 'init') {
          startTime = DateTime.now();
        } else if (message['type'] == 'progress') {
          processed = message['processed'];
          onProgress?.call(
            ProgressUpdate(
              processed: message['processed'],
              total: message['total'],
            ),
          );
        } else if (message['type'] == 'valid_row') {
          bloc.add(
            UpdateQuantity(
              itemId: message['id'],
              name: message['name'],
              qty: message['qty'],
              category: message['category'],
            ),
          );
          succeeded++;
        } else if (message['type'] == 'error') {
          errors.add(
            CsvError(
              lineNumber: message['lineNumber'],
              line: message['line'],
              reason: message['reason'],
            ),
          );
          failed++;
        } else if (message['type'] == 'complete') {
          final duration = startTime != null
              ? DateTime.now().difference(startTime!)
              : Duration.zero;

          completer.complete(
            CsvProcessorSummary(
              processed: processed,
              succeeded: succeeded,
              failed: failed,
              duration: duration,
              errors: errors,
            ),
          );
          receivePort.close();
        }
      }
    });

    return completer.future;
  }
}

void parseCSVIsolate(IsolateMessage message) async {
  final sendPort = message.sendPort;
  final filePath = message.filePath;

  try {
    final file = File(filePath);
    if (!await file.exists()) {
      sendPort.send({
        'type': 'error',
        'lineNumber': 0,
        'line': '',
        'reason': 'File not found: $filePath',
      });
      sendPort.send({'type': 'complete'});
      return;
    }

    sendPort.send({'type': 'init'});

    final lines = await file.readAsLines();
    final total = lines.length - 1;

    int lineNumber = 0;
    int processed = 0;

    for (int i = 0; i < lines.length; i++) {
      lineNumber = i + 1;

      if (i == 0) continue;

      final line = lines[i];

      try {
        final rows = const CsvToListConverter().convert(line);

        if (rows.isEmpty || rows[0].isEmpty) {
          sendPort.send({
            'type': 'error',
            'lineNumber': lineNumber,
            'line': line,
            'reason': 'Empty row',
          });
          continue;
        }

        final row = rows[0];

        if (row.length < 6) {
          sendPort.send({
            'type': 'error',
            'lineNumber': lineNumber,
            'line': line,
            'reason': 'Insufficient columns (expected 6, got ${row.length})',
          });
          continue;
        }

        final id = _parseId(row[0]);
        final name = _parseName(row[1]);
        final qty = _parseQty(row[2]);
        final price = _parsePrice(row[3]);
        final category = _parseCategory(row[4]);

        if (id == null) {
          sendPort.send({
            'type': 'error',
            'lineNumber': lineNumber,
            'line': line,
            'reason': 'Invalid id: ${row[0]}',
          });
          continue;
        }

        if (name == null || name.isEmpty) {
          sendPort.send({
            'type': 'error',
            'lineNumber': lineNumber,
            'line': line,
            'reason': 'Invalid or empty name: ${row[1]}',
          });
          continue;
        }

        if (qty == null) {
          sendPort.send({
            'type': 'error',
            'lineNumber': lineNumber,
            'line': line,
            'reason': 'Invalid qty: ${row[2]}',
          });
          continue;
        }

        if (qty < 0 || qty > 1000) {
          sendPort.send({
            'type': 'error',
            'lineNumber': lineNumber,
            'line': line,
            'reason': 'Qty out of range (0-1000): $qty',
          });
          continue;
        }

        if (price == null) {
          sendPort.send({
            'type': 'error',
            'lineNumber': lineNumber,
            'line': line,
            'reason': 'Invalid price: ${row[3]}',
          });
          continue;
        }

        sendPort.send({
          'type': 'valid_row',
          'id': id,
          'name': name,
          'qty': qty,
          'category': category,
        });

        processed++;

        if (processed % 1000 == 0) {
          sendPort.send({
            'type': 'progress',
            'processed': processed,
            'total': total,
          });
        }
      } catch (e) {
        sendPort.send({
          'type': 'error',
          'lineNumber': lineNumber,
          'line': line,
          'reason': 'Parse error: $e',
        });
      }
    }

    sendPort.send({'type': 'progress', 'processed': processed, 'total': total});

    sendPort.send({'type': 'complete'});
  } catch (e) {
    sendPort.send({
      'type': 'error',
      'lineNumber': 0,
      'line': '',
      'reason': 'Fatal error: $e',
    });
    sendPort.send({'type': 'complete'});
  }
}

int? _parseId(dynamic value) {
  if (value is int) return value;
  if (value is String) return int.tryParse(value);
  return null;
}

String? _parseName(dynamic value) {
  if (value == null) return null;
  return value.toString().trim();
}

int? _parseQty(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed);
  }
  return null;
}

double? _parsePrice(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return double.tryParse(trimmed);
  }
  return null;
}

String? _parseCategory(dynamic value) {
  if (value == null) return null;
  final str = value.toString().trim();
  return str.isEmpty ? null : str;
}

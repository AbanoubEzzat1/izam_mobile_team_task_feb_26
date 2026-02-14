import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:faker/faker.dart';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool isLoading = true;
  double progress = 0;
  String status = "Starting...";
  String? filePath;
  int recordCount = 35000;
  int fileSize = 0;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  Future<void> _generate() async {
    try {
      setState(() {
        isLoading = true;
        status = "Generating records...";
      });
      print("TRACE: Start generating CSV records");

      const errorRate = 0.01;
      final faker = Faker();
      final random = Random();
      final date = DateTime.now();

      List<List<dynamic>> csvData = [
        ['id', 'name', 'qty', 'price', 'category', 'last_updated'],
      ];

      for (int i = 1; i <= recordCount; i++) {
        final injectError = random.nextDouble() < errorRate;

        csvData.add([
          i,
          _generateItemName(faker, injectError),
          _generateQuantity(random, injectError),
          _generatePrice(random, injectError),
          _generateCategory(faker, injectError),
          _generateTimestamp(date, i, random),
        ]);

        if (i % 500 == 0) {
          progress = i / recordCount;
          status = "Generating: ${(progress * 100).toStringAsFixed(0)}%";
          setState(() {});
          print("TRACE: Generated $i / $recordCount records");
          await Future.delayed(const Duration(milliseconds: 1));
        }
      }

      status = "Converting to CSV...";
      setState(() {});
      print("TRACE: Converting records to CSV format");

      final csv = const ListToCsvConverter().convert(csvData);

      status = "Saving file...";
      setState(() {});
      print("TRACE: Saving CSV to local directory");

      final dir = await getApplicationDocumentsDirectory();
      final pathFile =
          '${dir.path}${Platform.pathSeparator}inventory_${recordCount}_records.csv';

      final file = File(pathFile);
      await file.writeAsString(csv);

      final size = await file.length();

      filePath = pathFile;
      fileSize = size;
      isLoading = false;
      status = "Success";
      setState(() {});
      print(
        "TRACE: File saved successfully at $filePath (${fileSize / 1024} KB)",
      );
    } catch (e, st) {
      isLoading = false;
      status = "Error: $e";
      setState(() {});
      print("ERROR TRACE: $e\n$st");
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text("CSV Generator")),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: isLoading
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(value: progress),
                      const SizedBox(height: 20),
                      Text(status),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: Colors.green,
                        size: 80,
                      ),
                      const SizedBox(height: 20),
                      Text(
                        status,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text("Records: $recordCount"),
                      const SizedBox(height: 5),
                      Text(
                        "File Size: ${(fileSize / 1024).toStringAsFixed(2)} KB",
                      ),
                      const SizedBox(height: 5),
                      SelectableText("Path:\n$filePath"),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: _generate,
                        child: const Text("Generate Again"),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

String _generateItemName(Faker faker, bool injectError) {
  if (injectError && Random().nextBool()) {
    final name = Random().nextBool() ? 'Item,With,Commas' : 'L"quoted"Item';
    print("TRACE: Injected name error: $name");
    return name;
  }
  final name = '${faker.food.dish()} v${Random().nextInt(100)}';
  return name;
}

dynamic _generateQuantity(Random random, bool injectError) {
  if (injectError) {
    final qty = Random().nextBool() ? -1 : random.nextInt(2000);
    print("TRACE: Injected qty error: $qty");
    return qty;
  }
  return random.nextInt(1000);
}

dynamic _generatePrice(Random random, bool injectError) {
  if (injectError && Random().nextDouble() > 0.7) {
    print("TRACE: Injected price error");
    return 'invalid_price';
  }
  return (random.nextDouble() * 1000).toStringAsFixed(2);
}

String _generateCategory(Faker faker, bool injectError) {
  if (injectError && Random().nextDouble() > 0.5) {
    print("TRACE: Injected category error");
    return '';
  }
  return faker.lorem.word();
}

String _generateTimestamp(DateTime baseDate, int index, Random random) {
  final variation = index * random.nextInt(10);
  return baseDate.subtract(Duration(minutes: variation)).toIso8601String();
}

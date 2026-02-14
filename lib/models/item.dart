class Item {
  final int id;
  final String name;
  final int qty;
  final DateTime lastUpdated;
  final String? category;

  Item({
    required this.id,
    required this.name,
    required this.qty,
    required this.lastUpdated,
    this.category,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'qty': qty,
      'last_updated': lastUpdated.millisecondsSinceEpoch,
      'category': category,
    };
  }

  factory Item.fromMap(Map<String, dynamic> map) {
    return Item(
      id: map['id'] is int ? map['id'] : int.parse(map['id'].toString()),
      name: map['name'].toString(),
      qty: map['qty'] is int ? map['qty'] : int.parse(map['qty'].toString()),
      lastUpdated: map['last_updated'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['last_updated'])
          : DateTime.tryParse(map['last_updated']?.toString() ?? '') ??
              DateTime.now(),
      category: map['category']?.toString(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is Item &&
        other.id == id &&
        other.name == name &&
        other.qty == qty &&
        other.category == category;
  }

  @override
  int get hashCode {
    return id.hashCode ^ name.hashCode ^ qty.hashCode ^ category.hashCode;
  }
}

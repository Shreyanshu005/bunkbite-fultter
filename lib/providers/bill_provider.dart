import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/menu_item_model.dart';

class BillLineItem {
  final MenuItem item;
  final int quantity;

  BillLineItem({required this.item, required this.quantity});

  double get total => item.price * quantity;

  BillLineItem copyWith({MenuItem? item, int? quantity}) {
    return BillLineItem(
      item: item ?? this.item,
      quantity: quantity ?? this.quantity,
    );
  }
}

class BillState {
  static const double gstRate = 0.05;

  final Map<String, BillLineItem> items;
  final int? billNumber;
  final DateTime? generatedAt;
  final bool isGenerating;

  BillState({
    this.items = const {},
    this.billNumber,
    this.generatedAt,
    this.isGenerating = false,
  });

  List<BillLineItem> get selectedItems => items.values.toList();

  int quantityFor(String itemId) => items[itemId]?.quantity ?? 0;

  double get subtotal => selectedItems.fold(0, (sum, line) => sum + line.total);

  double get gst => subtotal * gstRate;

  double get grandTotal => subtotal + gst;

  bool get hasItems => items.isNotEmpty;

  BillState copyWith({
    Map<String, BillLineItem>? items,
    int? billNumber,
    DateTime? generatedAt,
    bool? isGenerating,
    bool clearGeneratedBill = false,
  }) {
    return BillState(
      items: items ?? this.items,
      billNumber: clearGeneratedBill ? null : billNumber ?? this.billNumber,
      generatedAt: clearGeneratedBill ? null : generatedAt ?? this.generatedAt,
      isGenerating: isGenerating ?? this.isGenerating,
    );
  }
}

class BillNotifier extends StateNotifier<BillState> {
  static const String _billCounterKey = 'admin_bill_counter';

  BillNotifier() : super(BillState());

  void increment(MenuItem item) {
    final current = state.items[item.id];
    final nextQuantity = (current?.quantity ?? 0) + 1;
    final updatedItems = Map<String, BillLineItem>.from(state.items)
      ..[item.id] = BillLineItem(item: item, quantity: nextQuantity);

    state = state.copyWith(items: updatedItems, clearGeneratedBill: true);
  }

  void decrement(MenuItem item) {
    final current = state.items[item.id];
    if (current == null) return;

    final updatedItems = Map<String, BillLineItem>.from(state.items);
    if (current.quantity <= 1) {
      updatedItems.remove(item.id);
    } else {
      updatedItems[item.id] = current.copyWith(quantity: current.quantity - 1);
    }

    state = state.copyWith(items: updatedItems, clearGeneratedBill: true);
  }

  void remove(String itemId) {
    final updatedItems = Map<String, BillLineItem>.from(state.items)
      ..remove(itemId);
    state = state.copyWith(items: updatedItems, clearGeneratedBill: true);
  }

  void clear() {
    state = BillState();
  }

  Future<int> generateBill() async {
    if (!state.hasItems || state.isGenerating) {
      return state.billNumber ?? 0;
    }

    state = state.copyWith(isGenerating: true);
    final prefs = await SharedPreferences.getInstance();
    final nextBillNumber = (prefs.getInt(_billCounterKey) ?? 0) + 1;
    await prefs.setInt(_billCounterKey, nextBillNumber);

    state = state.copyWith(
      billNumber: nextBillNumber,
      generatedAt: DateTime.now(),
      isGenerating: false,
    );

    return nextBillNumber;
  }
}

final billProvider = StateNotifierProvider<BillNotifier, BillState>((ref) {
  return BillNotifier();
});

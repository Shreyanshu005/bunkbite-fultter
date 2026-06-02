import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/canteen_model.dart';
import '../../models/menu_item_model.dart';
import '../../providers/bill_provider.dart';
import '../../providers/owner_provider.dart';
import 'sheets/owner_canteen_selector_sheet.dart';

class BillGeneratorScreen extends ConsumerStatefulWidget {
  const BillGeneratorScreen({super.key});

  @override
  ConsumerState<BillGeneratorScreen> createState() =>
      _BillGeneratorScreenState();
}

class _BillGeneratorScreenState extends ConsumerState<BillGeneratorScreen> {
  final GlobalKey _receiptKey = GlobalKey();
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final selectedCanteen = ref.read(ownerProvider).selectedCanteen;
      if (selectedCanteen != null) {
        ref.read(ownerProvider.notifier).fetchCanteenMenu(selectedCanteen.id);
      }
    });
  }

  Future<void> _generateBill() async {
    final billState = ref.read(billProvider);
    if (!billState.hasItems) {
      _showSnackBar('Add at least one item to generate a bill');
      return;
    }

    await ref.read(billProvider.notifier).generateBill();
    if (!mounted) return;

    _showSnackBar('Bill generated');
    final selectedCanteen = ref.read(ownerProvider).selectedCanteen;
    if (selectedCanteen != null && MediaQuery.sizeOf(context).width < 760) {
      _showReceiptSheet(selectedCanteen);
    }
  }

  Future<void> _shareReceipt() async {
    final billState = ref.read(billProvider);
    if (billState.billNumber == null) {
      await _generateBill();
      if (ref.read(billProvider).billNumber == null) return;
    }

    setState(() => _isSharing = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _receiptKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      final image = await boundary?.toImage(pixelRatio: 3);
      final byteData = await image?.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData?.buffer.asUint8List();

      if (bytes == null) {
        _showSnackBar('Receipt is not ready to share');
        return;
      }

      final billNumber = ref.read(billProvider).billNumber ?? 0;
      await SharePlus.instance.share(
        ShareParams(
          text: 'BunkBite bill #$billNumber',
          files: [
            XFile.fromData(
              bytes,
              name: 'bunkbite_bill_$billNumber.png',
              mimeType: 'image/png',
            ),
          ],
        ),
      );
    } catch (e) {
      _showSnackBar('Unable to share receipt');
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showReceiptSheet(Canteen canteen) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(child: _ThermalReceipt(canteen: canteen)),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ownerState = ref.watch(ownerProvider);
    final billState = ref.watch(billProvider);
    final selectedCanteen = ownerState.selectedCanteen;

    ref.listen(ownerProvider, (previous, next) {
      if (previous?.selectedCanteen?.id != next.selectedCanteen?.id &&
          next.selectedCanteen != null) {
        ref.read(billProvider.notifier).clear();
        ref
            .read(ownerProvider.notifier)
            .fetchCanteenMenu(next.selectedCanteen!.id);
      }
    });

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: Text(
          'Bill Generator',
          style: GoogleFonts.urbanist(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Clear bill',
            onPressed: billState.hasItems
                ? () => ref.read(billProvider.notifier).clear()
                : null,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: selectedCanteen == null
          ? _NoCanteenView(
              onSelect: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const OwnerCanteenSelectorSheet(),
                );
              },
            )
          : Stack(
              children: [
                Column(
                  children: [
                    _CanteenHeader(canteen: selectedCanteen),
                    Expanded(
                      child: ownerState.isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : Row(
                              children: [
                                Expanded(
                                  flex: 6,
                                  child: _MenuPicker(
                                    menuItems: ownerState.menu,
                                    selectedCanteen: selectedCanteen,
                                  ),
                                ),
                                if (MediaQuery.sizeOf(context).width >= 760)
                                  Expanded(
                                    flex: 4,
                                    child: _BillPanel(
                                      receiptKey: _receiptKey,
                                      canteen: selectedCanteen,
                                      isSharing: _isSharing,
                                      onGenerateBill: _generateBill,
                                      onShareReceipt: _shareReceipt,
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    if (MediaQuery.sizeOf(context).width < 760)
                      _MobileBillBar(
                        isSharing: _isSharing,
                        onGenerateBill: _generateBill,
                        onShareReceipt: _shareReceipt,
                      ),
                  ],
                ),
                if (MediaQuery.sizeOf(context).width < 760)
                  Positioned(
                    left: -400,
                    top: 0,
                    child: _ReceiptPreview(
                      receiptKey: _receiptKey,
                      canteen: selectedCanteen,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _CanteenHeader extends StatelessWidget {
  final Canteen canteen;

  const _CanteenHeader({required this.canteen});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      color: Colors.white,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0x1A0B7D3B),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.receipt_long, color: Color(0xFF0B7D3B)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  canteen.name,
                  style: GoogleFonts.urbanist(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  canteen.place,
                  style: GoogleFonts.urbanist(
                    color: Colors.grey[600],
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuPicker extends ConsumerWidget {
  final List<MenuItem> menuItems;
  final Canteen selectedCanteen;

  const _MenuPicker({required this.menuItems, required this.selectedCanteen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (menuItems.isEmpty) {
      return Center(
        child: Text(
          'No menu items available',
          style: GoogleFonts.urbanist(color: Colors.grey),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () {
        return ref
            .read(ownerProvider.notifier)
            .fetchCanteenMenu(selectedCanteen.id);
      },
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: menuItems.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = menuItems[index];
          return _BillMenuItem(item: item);
        },
      ),
    );
  }
}

class _BillMenuItem extends ConsumerWidget {
  final MenuItem item;

  const _BillMenuItem({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quantity = ref.watch(billProvider).quantityFor(item.id);
    final isOutOfStock = item.availableQuantity == 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D9E9E9E),
            blurRadius: 10,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(10),
              image: item.image != null && item.image!.isNotEmpty
                  ? DecorationImage(
                      image: NetworkImage(item.image!),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            child: item.image == null || item.image!.isEmpty
                ? const Icon(Icons.fastfood, color: Colors.grey)
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.urbanist(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '₹${item.price.toStringAsFixed(2)}',
                  style: GoogleFonts.urbanist(
                    color: const Color(0xFF0B7D3B),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  isOutOfStock
                      ? 'Out of stock'
                      : '${item.availableQuantity} available',
                  style: GoogleFonts.urbanist(
                    color: isOutOfStock ? Colors.red : Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          _QuantityControl(
            quantity: quantity,
            canAdd: !isOutOfStock && quantity < item.availableQuantity,
            onAdd: () => ref.read(billProvider.notifier).increment(item),
            onRemove: quantity > 0
                ? () => ref.read(billProvider.notifier).decrement(item)
                : null,
          ),
        ],
      ),
    );
  }
}

class _QuantityControl extends StatelessWidget {
  final int quantity;
  final bool canAdd;
  final VoidCallback onAdd;
  final VoidCallback? onRemove;

  const _QuantityControl({
    required this.quantity,
    required this.canAdd,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: 'Remove item',
          onPressed: onRemove,
          icon: const Icon(Icons.remove, size: 18),
          style: IconButton.styleFrom(
            fixedSize: const Size(36, 36),
            padding: EdgeInsets.zero,
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            quantity.toString(),
            textAlign: TextAlign.center,
            style: GoogleFonts.urbanist(fontWeight: FontWeight.bold),
          ),
        ),
        IconButton.filled(
          tooltip: 'Add item',
          onPressed: canAdd ? onAdd : null,
          icon: const Icon(Icons.add, size: 18),
          style: IconButton.styleFrom(
            fixedSize: const Size(36, 36),
            padding: EdgeInsets.zero,
            backgroundColor: const Color(0xFF0B7D3B),
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _BillPanel extends StatelessWidget {
  final GlobalKey receiptKey;
  final Canteen canteen;
  final bool isSharing;
  final Future<void> Function() onGenerateBill;
  final Future<void> Function() onShareReceipt;

  const _BillPanel({
    required this.receiptKey,
    required this.canteen,
    required this.isSharing,
    required this.onGenerateBill,
    required this.onShareReceipt,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: double.infinity,
      color: Colors.white,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _BillSummary(onGenerateBill: onGenerateBill),
            const SizedBox(height: 16),
            _ReceiptPreview(receiptKey: receiptKey, canteen: canteen),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isSharing ? null : onShareReceipt,
                icon: isSharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.ios_share),
                label: Text(isSharing ? 'Sharing...' : 'Share Receipt'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0B7D3B),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileBillBar extends StatelessWidget {
  final bool isSharing;
  final Future<void> Function() onGenerateBill;
  final Future<void> Function() onShareReceipt;

  const _MobileBillBar({
    required this.isSharing,
    required this.onGenerateBill,
    required this.onShareReceipt,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final billState = ref.watch(billProvider);

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 12,
                offset: Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${billState.selectedItems.length} items',
                          style: GoogleFonts.urbanist(color: Colors.grey[600]),
                        ),
                        Text(
                          '₹${billState.grandTotal.toStringAsFixed(2)}',
                          style: GoogleFonts.urbanist(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: billState.hasItems ? onGenerateBill : null,
                    child: const Text('Generate'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: billState.hasItems && !isSharing
                        ? onShareReceipt
                        : null,
                    icon: const Icon(Icons.ios_share, size: 18),
                    label: const Text('Share'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0B7D3B),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BillSummary extends ConsumerWidget {
  final Future<void> Function() onGenerateBill;

  const _BillSummary({required this.onGenerateBill});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billState = ref.watch(billProvider);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bill Summary',
            style: GoogleFonts.urbanist(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (billState.selectedItems.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Select items to build a bill',
                  style: GoogleFonts.urbanist(color: Colors.grey),
                ),
              ),
            )
          else
            ...billState.selectedItems.map((line) => _SummaryLine(line: line)),
          const Divider(height: 24),
          _AmountRow(label: 'Subtotal', amount: billState.subtotal),
          _AmountRow(label: 'GST (5%)', amount: billState.gst),
          _AmountRow(
            label: 'Grand Total',
            amount: billState.grandTotal,
            isTotal: true,
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: billState.hasItems && !billState.isGenerating
                  ? onGenerateBill
                  : null,
              icon: billState.isGenerating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.receipt_long),
              label: Text(
                billState.billNumber == null
                    ? 'Generate Bill'
                    : 'Bill #${billState.billNumber} Generated',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0B7D3B),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryLine extends ConsumerWidget {
  final BillLineItem line;

  const _SummaryLine({required this.line});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${line.item.name} x ${line.quantity}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.urbanist(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '₹${line.total.toStringAsFixed(2)}',
            style: GoogleFonts.urbanist(fontWeight: FontWeight.bold),
          ),
          IconButton(
            tooltip: 'Remove item',
            onPressed: () =>
                ref.read(billProvider.notifier).remove(line.item.id),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  final String label;
  final double amount;
  final bool isTotal;

  const _AmountRow({
    required this.label,
    required this.amount,
    this.isTotal = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.urbanist(
                fontSize: isTotal ? 17 : 14,
                fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ),
          Text(
            '₹${amount.toStringAsFixed(2)}',
            style: GoogleFonts.urbanist(
              fontSize: isTotal ? 17 : 14,
              fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
              color: isTotal ? const Color(0xFF0B7D3B) : Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptPreview extends StatelessWidget {
  final GlobalKey receiptKey;
  final Canteen canteen;

  const _ReceiptPreview({required this.receiptKey, required this.canteen});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: receiptKey,
      child: _ThermalReceipt(canteen: canteen),
    );
  }
}

class _ThermalReceipt extends ConsumerWidget {
  final Canteen canteen;

  const _ThermalReceipt({required this.canteen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final billState = ref.watch(billProvider);
    final generatedAt = billState.generatedAt ?? DateTime.now();
    final dateText = DateFormat('dd MMM yyyy, hh:mm a').format(generatedAt);

    return Container(
      width: 320,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: DefaultTextStyle(
        style: GoogleFonts.robotoMono(fontSize: 12, color: Colors.black),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Image.asset('assets/images/newlogo.png', height: 44),
            const SizedBox(height: 8),
            Text(
              canteen.name.toUpperCase(),
              textAlign: TextAlign.center,
              style: GoogleFonts.robotoMono(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black,
              ),
            ),
            Text(canteen.place, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            _ReceiptDash(),
            _ReceiptInfoRow(label: 'Bill No', value: _billNo(billState)),
            _ReceiptInfoRow(label: 'Date', value: dateText),
            _ReceiptDash(),
            _ReceiptItemHeader(),
            const SizedBox(height: 6),
            if (billState.selectedItems.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Text('No items selected', textAlign: TextAlign.center),
              )
            else
              ...billState.selectedItems.map(
                (line) => _ReceiptItemLine(line: line),
              ),
            _ReceiptDash(),
            _ReceiptTotalRow(label: 'Subtotal', amount: billState.subtotal),
            _ReceiptTotalRow(label: 'GST 5%', amount: billState.gst),
            const SizedBox(height: 4),
            _ReceiptTotalRow(
              label: 'TOTAL',
              amount: billState.grandTotal,
              isTotal: true,
            ),
            _ReceiptDash(),
            const Text('Thank you for ordering!', textAlign: TextAlign.center),
            const SizedBox(height: 4),
            const Text('Powered by BunkBite', textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  String _billNo(BillState billState) {
    final billNumber = billState.billNumber;
    if (billNumber == null) return 'Draft';
    return '#${billNumber.toString().padLeft(5, '0')}';
  }
}

class _ReceiptDash extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Text('----------------------------------------'),
    );
  }
}

class _ReceiptInfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _ReceiptInfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 70, child: Text(label)),
        Expanded(child: Text(value, textAlign: TextAlign.right)),
      ],
    );
  }
}

class _ReceiptItemHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(flex: 5, child: Text('ITEM')),
        Expanded(flex: 2, child: Text('QTY', textAlign: TextAlign.center)),
        Expanded(flex: 3, child: Text('AMT', textAlign: TextAlign.right)),
      ],
    );
  }
}

class _ReceiptItemLine extends StatelessWidget {
  final BillLineItem line;

  const _ReceiptItemLine({required this.line});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              '${line.item.name}\n${line.quantity} x ₹${line.item.price.toStringAsFixed(2)}',
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(line.quantity.toString(), textAlign: TextAlign.center),
          ),
          Expanded(
            flex: 3,
            child: Text(
              '₹${line.total.toStringAsFixed(2)}',
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptTotalRow extends StatelessWidget {
  final String label;
  final double amount;
  final bool isTotal;

  const _ReceiptTotalRow({
    required this.label,
    required this.amount,
    this.isTotal = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: isTotal ? 15 : 12,
                fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            '₹${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: isTotal ? 15 : 12,
              fontWeight: isTotal ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoCanteenView extends StatelessWidget {
  final VoidCallback onSelect;

  const _NoCanteenView({required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'No Canteen Selected',
            style: GoogleFonts.urbanist(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            onPressed: onSelect,
            child: const Text('Select Canteen'),
          ),
        ],
      ),
    );
  }
}

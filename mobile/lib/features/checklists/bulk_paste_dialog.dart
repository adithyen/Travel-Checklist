import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/parsers/bulk_item_parser.dart';
import '../../app/providers.dart';

class BulkPasteDialog extends ConsumerStatefulWidget {
  const BulkPasteDialog({super.key, required this.journeyId});
  final String journeyId;

  @override
  ConsumerState<BulkPasteDialog> createState() => _BulkPasteDialogState();
}

class _BulkPasteDialogState extends ConsumerState<BulkPasteDialog> {
  final _ctrl = TextEditingController();
  List<ParsedBulkItem> _parsed = const [];
  bool _saving = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Bulk Paste Items'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste one item per line with optional quantities and units:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _ctrl,
                maxLines: 6,
                onChanged: (v) => setState(() => _parsed = BulkItemParser.parse(v)),
                decoration: const InputDecoration(
                  hintText: '3 T-shirts\n2 pairs of jeans\n1 power bank\n5 pairs of socks\n2 water bottles',
                ),
              ),
              if (_parsed.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Preview (${_parsed.length} items):',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 6),
                ..._parsed.map(
                  (p) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Icon(
                          p.isAmbiguous ? Icons.help_outline_rounded : Icons.check_circle_outline_rounded,
                          size: 16,
                          color: p.isAmbiguous ? Colors.amber : Colors.green,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${p.name} · ${p.quantity == p.quantity.truncateToDouble() ? p.quantity.toInt() : p.quantity} ${p.unit}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _parsed.isEmpty || _saving
              ? null
              : () async {
                  setState(() => _saving = true);
                  final repo = ref.read(travelRepositoryProvider);
                  for (final p in _parsed) {
                    await repo.addPackingItem(
                      journeyId: widget.journeyId,
                      name: p.name,
                      quantity: p.quantity,
                      unit: p.unit,
                    );
                  }
                  if (context.mounted) Navigator.pop(context, _parsed.length);
                },
          child: Text('Add ${_parsed.length} Items'),
        ),
      ],
    );
  }
}

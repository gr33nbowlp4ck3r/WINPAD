import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/app_models.dart';
import '../services/remote_client.dart';
import '../services/storage_service.dart';

class ShortcutsTab extends StatefulWidget {
  const ShortcutsTab({
    super.key,
    required this.client,
    required this.storage,
  });

  final RemoteClient client;
  final StorageService storage;

  @override
  State<ShortcutsTab> createState() => _ShortcutsTabState();
}

class _ShortcutsTabState extends State<ShortcutsTab> {
  late List<ShortcutItem> _items;
  bool _editMode = false;

  @override
  void initState() {
    super.initState();
    _items = widget.storage.loadShortcuts();
  }

  Future<void> _save() => widget.storage.saveShortcuts(_items);

  Future<void> _runShortcut(ShortcutItem item) async {
    HapticFeedback.mediumImpact();
    if (!item.isPower) {
      widget.client.sendHotkey(item.keys);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Confirm ${item.label}'),
        content: Text(
          'Send "${item.label}" command to ${widget.client.pcName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF59E0B)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(item.label),
          ),
        ],
      ),
    );

    if (confirmed == true && item.powerAction != null) {
      widget.client.sendPower(item.powerAction!, confirmed: true);
    }
  }

  Future<void> _openEditor([ShortcutItem? existing]) async {
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final keysCtrl = TextEditingController(
      text: existing != null && !existing.isPower ? existing.keys.join('+') : '',
    );

    final result = await showDialog<ShortcutItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'New Shortcut' : 'Edit Shortcut'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: 'Button label'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: keysCtrl,
              decoration: const InputDecoration(
                labelText: 'Keys (comma or + separated)',
                hintText: 'ctrl+shift+t',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final label = labelCtrl.text.trim();
              final keys = keysCtrl.text
                  .toLowerCase()
                  .split(RegExp(r'[+,\s]+'))
                  .where((k) => k.isNotEmpty)
                  .toList();
              if (label.isEmpty || keys.isEmpty) return;
              Navigator.of(ctx).pop(
                ShortcutItem(
                  id: existing?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
                  label: label,
                  keys: keys,
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (result == null) return;
    setState(() {
      if (existing == null) {
        _items.add(result);
      } else {
        final idx = _items.indexWhere((e) => e.id == existing.id);
        if (idx >= 0) _items[idx] = result;
      }
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Shortcuts',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _editMode = !_editMode),
                icon: Icon(_editMode ? Icons.check : Icons.edit_outlined, size: 18),
                label: Text(_editMode ? 'Done' : 'Edit'),
              ),
              IconButton(
                tooltip: 'Add shortcut',
                onPressed: () => _openEditor(),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        Expanded(
          child: _editMode
              ? ReorderableListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _items.length,
                  onReorder: (oldIndex, newIndex) async {
                    setState(() {
                      if (newIndex > oldIndex) newIndex--;
                      final item = _items.removeAt(oldIndex);
                      _items.insert(newIndex, item);
                    });
                    await _save();
                  },
                  itemBuilder: (ctx, idx) {
                    final item = _items[idx];
                    return Card(
                      key: ValueKey(item.id),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.drag_handle),
                        title: Text(item.label),
                        subtitle: Text(item.comboLabel),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!item.isPower)
                              IconButton(
                                icon: const Icon(Icons.edit, size: 18),
                                onPressed: () => _openEditor(item),
                              ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () async {
                                setState(() => _items.removeAt(idx));
                                await _save();
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 140,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.2,
                  ),
                  itemCount: _items.length,
                  itemBuilder: (ctx, idx) {
                    final item = _items[idx];
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _runShortcut(item),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                item.isPower
                                    ? Icons.power_settings_new
                                    : Icons.keyboard_command_key,
                                size: 20,
                                color: item.isPower
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFF9AA5B4),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.label,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                item.comboLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF7C8798),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

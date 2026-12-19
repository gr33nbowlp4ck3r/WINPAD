import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/remote_client.dart';

class KeyboardTab extends StatefulWidget {
  const KeyboardTab({super.key, required this.client});
  final RemoteClient client;

  @override
  State<KeyboardTab> createState() => _KeyboardTabState();
}

class _KeyboardTabState extends State<KeyboardTab> {
  final _inputCtrl = TextEditingController();
  String _prevText = '';
  final Set<String> _stickyMods = {};

  static const _modifiers = ['ctrl', 'alt', 'shift', 'win'];
  static const _specials = ['esc', 'tab', 'del', 'home', 'end', 'pageup', 'pagedown'];
  static const _fKeys = [
    'f1', 'f2', 'f3', 'f4', 'f5', 'f6',
    'f7', 'f8', 'f9', 'f10', 'f11', 'f12',
  ];

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  void _onTextChanged(String next) {
    if (next.length < _prevText.length) {
      final count = _prevText.length - next.length;
      for (var i = 0; i < count; i++) {
        widget.client.sendKey('backspace');
      }
    } else if (next.length > _prevText.length) {
      final added = next.substring(_prevText.length);
      if (_stickyMods.isNotEmpty) {
        widget.client.sendHotkey([..._stickyMods, added.toLowerCase()]);
        setState(() => _stickyMods.clear());
        _inputCtrl.clear();
        _prevText = '';
        return;
      }
      widget.client.sendText(added);
    }
    _prevText = next;
  }

  void _tapKey(String key) {
    HapticFeedback.selectionClick();
    if (_stickyMods.isNotEmpty) {
      widget.client.sendHotkey([..._stickyMods, key]);
      setState(() => _stickyMods.clear());
    } else {
      widget.client.sendKey(key);
    }
  }

  Widget _keyChip(String label, String keyName, {bool wide = false}) {
    return SizedBox(
      height: 46,
      width: wide ? 68 : 54,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          side: const BorderSide(color: Color(0xFF28303D)),
          backgroundColor: const Color(0xFF141A22),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: () => _tapKey(keyName),
        child: Text(label, style: const TextStyle(fontSize: 12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextField(
          controller: _inputCtrl,
          onChanged: _onTextChanged,
          onSubmitted: (_) {
            widget.client.sendKey('enter');
            _inputCtrl.clear();
            _prevText = '';
          },
          textInputAction: TextInputAction.send,
          decoration: InputDecoration(
            labelText: 'Tap to open phone keyboard',
            hintText: 'Letters, symbols, and Enter sync live',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: 'Clear box',
              onPressed: () {
                _inputCtrl.clear();
                _prevText = '';
              },
              icon: const Icon(Icons.close),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Sticky modifiers (tap to hold for next key)',
          style: TextStyle(fontSize: 12, color: Color(0xFF9AA5B4)),
        ),
        const SizedBox(height: 8),
        Row(
          children: _modifiers.map((mod) {
            final active = _stickyMods.contains(mod);
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: SizedBox(
                  height: 46,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: active
                          ? const Color(0xFF38BDF8)
                          : const Color(0xFF151B23),
                      foregroundColor: active
                          ? const Color(0xFF07131D)
                          : const Color(0xFFE6E9EF),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: active
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF28303D),
                        ),
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        if (active) {
                          _stickyMods.remove(mod);
                        } else {
                          _stickyMods.add(mod);
                        }
                      });
                    },
                    child: Text(mod.toUpperCase(), style: const TextStyle(fontSize: 12)),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _specials
                .map((k) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _keyChip(k.toUpperCase(), k, wide: k.length > 4),
                    ))
                .toList(),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _keyChip('←', 'left'),
            _keyChip('↑', 'up'),
            _keyChip('↓', 'down'),
            _keyChip('→', 'right'),
            _keyChip('BKSP', 'backspace', wide: true),
            _keyChip('RET', 'enter', wide: true),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'Function keys',
          style: TextStyle(fontSize: 12, color: Color(0xFF9AA5B4)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _fKeys.map((fk) => _keyChip(fk.toUpperCase(), fk)).toList(),
        ),
      ],
    );
  }
}

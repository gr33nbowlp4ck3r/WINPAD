import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/remote_client.dart';

class TrackpadTab extends StatefulWidget {
  const TrackpadTab({super.key, required this.client});
  final RemoteClient client;

  @override
  State<TrackpadTab> createState() => _TrackpadTabState();
}

class _TrackpadTabState extends State<TrackpadTab> {
  final Map<int, Offset> _pointers = {};
  int _maxPointersInGesture = 0;
  DateTime? _gestureStart;
  Offset _totalDelta = Offset.zero;
  double _accumDx = 0;
  double _accumDy = 0;
  double _accumSx = 0;
  double _accumSy = 0;
  bool _isDraggingLeft = false;
  DateTime? _lastTapUp;
  Timer? _flushTimer;

  @override
  void initState() {
    super.initState();
    // Batch and flush pointer deltas every 8 ms (~125 Hz) to eliminate Wi-Fi jitter
    _flushTimer = Timer.periodic(const Duration(milliseconds: 8), (_) {
      final dx = _accumDx.round();
      final dy = _accumDy.round();
      final sx = _accumSx.round();
      final sy = _accumSy.round();
      if (dx != 0 || dy != 0 || sx != 0 || sy != 0) {
        _accumDx -= dx;
        _accumDy -= dy;
        _accumSx -= sx;
        _accumSy -= sy;
        widget.client.sendMotion(dx: dx, dy: dy, sx: sx, sy: sy);
      }
    });
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    if (_isDraggingLeft) {
      widget.client.sendClick('left', action: 'up');
    }
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent e) {
    final now = DateTime.now();
    if (_pointers.isEmpty) {
      _maxPointersInGesture = 0;
      _totalDelta = Offset.zero;
      _gestureStart = now;

      // Tap-and-drag: quick second touch holds left mouse button down
      if (_lastTapUp != null &&
          now.difference(_lastTapUp!).inMilliseconds < 240) {
        _isDraggingLeft = true;
        widget.client.sendClick('left', action: 'down');
        HapticFeedback.lightImpact();
      }
    }
    _pointers[e.pointer] = e.localPosition;
    _maxPointersInGesture = max(_maxPointersInGesture, _pointers.length);
  }

  void _onPointerMove(PointerMoveEvent e) {
    final prev = _pointers[e.pointer];
    if (prev == null) return;
    final delta = e.localPosition - prev;
    _pointers[e.pointer] = e.localPosition;
    _totalDelta += delta;

    final s = widget.client.settings;
    final activeCount = _pointers.length;

    if (activeCount == 1) {
      // Mild velocity-based pointer acceleration
      final speed = delta.distance;
      final accel = 1.0 + min(speed / 24.0, 0.9);
      _accumDx += delta.dx * s.sensitivity * accel;
      _accumDy += delta.dy * s.sensitivity * accel;
    } else if (activeCount == 2) {
      final dir = s.naturalScroll ? 1.0 : -1.0;
      final scale = 6.0 * s.scrollSpeed * dir;
      _accumSx += (-delta.dx * scale) / activeCount;
      _accumSy += (delta.dy * scale) / activeCount;
    }
  }

  void _onPointerUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isNotEmpty) return;

    final durationMs = _gestureStart == null
        ? 999
        : DateTime.now().difference(_gestureStart!).inMilliseconds;
    final moved = _totalDelta.distance;

    if (_isDraggingLeft) {
      widget.client.sendClick('left', action: 'up');
      _isDraggingLeft = false;
      _lastTapUp = null;
      return;
    }

    // Three-finger swipe gestures for Windows Task View / virtual desktops
    if (_maxPointersInGesture >= 3 && moved > 65) {
      HapticFeedback.mediumImpact();
      if (_totalDelta.dy.abs() > _totalDelta.dx.abs() && _totalDelta.dy < 0) {
        widget.client.sendHotkey(['win', 'tab']); // Task View
      } else if (_totalDelta.dx > 0) {
        widget.client.sendHotkey(['ctrl', 'win', 'left']);
      } else {
        widget.client.sendHotkey(['ctrl', 'win', 'right']);
      }
      return;
    }

    // Quick tap detection
    if (durationMs < 220 && moved < 14) {
      if (_maxPointersInGesture == 2) {
        HapticFeedback.lightImpact();
        widget.client.sendClick('right');
        _lastTapUp = null;
      } else if (_maxPointersInGesture == 1) {
        final now = DateTime.now();
        if (_lastTapUp != null &&
            now.difference(_lastTapUp!).inMilliseconds < 280) {
          HapticFeedback.lightImpact();
          widget.client.sendClick('left', action: 'double');
          _lastTapUp = null;
        } else {
          HapticFeedback.selectionClick();
          widget.client.sendClick('left');
          _lastTapUp = now;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Expanded(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: _onPointerUp,
              onPointerCancel: _onPointerUp,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF12171F),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF232B38)),
                ),
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.all(14),
                child: const Text(
                  '1-finger move/tap · 2-finger scroll/right-click · 3-finger swipe desktops',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Color(0xFF6B7686)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: FilledButton.tonal(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      widget.client.sendClick('left');
                    },
                    child: const Text('Left Click'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: FilledButton.tonal(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      widget.client.sendClick('right');
                    },
                    child: const Text('Right Click'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/gestures.dart';

import '../../core/protocol/messages.dart';
import '../../core/settings/client_settings.dart';
import 'picture_geometry.dart';

/// Turns Flutter pointer events over the picture into InputEvent messages.
///
/// - Mouse: absolute pointer with the held buttons; wheel and touchpad
///   scrolling become wheel events.
/// - Pen: absolute pen with pressure, hover, barrel button and eraser.
/// - Touch, [TouchMode.direct]: touch contacts on the host (up to ten).
/// - Touch, [TouchMode.trackpad]: one finger moves the host's pointer,
///   a tap clicks, a two-finger tap right-clicks, two fingers scroll, and a
///   tap followed by a touch-and-drag drags with the left button held.
class RemoteInput {
  RemoteInput(this._send);

  final void Function(InputEventMessage event) _send;

  /// Logical pixels of scrolling per wheel notch (Flutter on Windows reports 100 per notch).
  static const double pixelsPerNotch = 100;

  static const _tapTime = Duration(milliseconds: 250);
  static const _tapSlop = 12.0;
  static const _dragAfterTap = Duration(milliseconds: 300);

  /// Relative movement per logical pixel in trackpad mode, on top of the picture scale.
  static const double trackpadSpeed = 1.6;

  final _clock = Stopwatch()..start();
  final Map<int, int> _touchIds = {};
  final Map<int, Offset> _fingers = {};
  double _wheelX = 0;
  double _wheelY = 0;
  double _moveX = 0;
  double _moveY = 0;

  // Trackpad gesture state.
  Duration? _gestureStart;
  double _gestureTravel = 0;
  int _gestureFingers = 0;
  Duration? _lastTap;
  bool _dragging = false;
  bool _dragArmed = false;

  void handle(PointerEvent event, PictureGeometry geometry, TouchMode touchMode) {
    switch (event.kind) {
      case PointerDeviceKind.touch:
        if (touchMode == TouchMode.direct) {
          _directTouch(event, geometry);
        } else {
          _trackpad(event, geometry);
        }
      case PointerDeviceKind.stylus || PointerDeviceKind.invertedStylus:
        _pen(event, geometry);
      case PointerDeviceKind.trackpad:
        _touchpad(event);
      case PointerDeviceKind.mouse || PointerDeviceKind.unknown:
        _mouse(event, geometry);
    }
  }

  /// Ends everything in progress (the picture went away, or input was revoked).
  void reset() {
    for (final id in _touchIds.values) {
      _send(
        InputEventMessage(
          kind: InputKinds.pointer,
          device: InputDevices.touch,
          action: InputActions.cancel,
          pointerId: id,
        ),
      );
    }
    _touchIds.clear();
    _fingers.clear();
    if (_dragging) {
      _send(const InputEventMessage(kind: InputKinds.button, action: InputActions.up, buttons: InputButtons.left));
    }
    _dragging = false;
    _dragArmed = false;
    _gestureStart = null;
  }

  void _mouse(PointerEvent event, PictureGeometry geometry) {
    if (event is PointerScrollEvent) {
      _wheel(event.scrollDelta.dx, event.scrollDelta.dy);
      return;
    }
    final action = switch (event) {
      PointerDownEvent() => InputActions.down,
      PointerUpEvent() => InputActions.up,
      PointerCancelEvent() => InputActions.cancel,
      PointerMoveEvent() || PointerHoverEvent() => InputActions.move,
      _ => null,
    };
    if (action == null) {
      return;
    }
    if (event is PointerDownEvent && !geometry.contains(event.localPosition)) {
      return;
    }
    final (x, y) = geometry.toPicture(event.localPosition);
    _send(
      InputEventMessage(
        kind: InputKinds.pointer,
        device: InputDevices.mouse,
        action: action,
        x: x,
        y: y,
        // Flutter's primary, secondary and middle bits are the protocol's.
        buttons: event.buttons & (InputButtons.left | InputButtons.right | InputButtons.middle),
      ),
    );
  }

  /// Precision touchpads on Windows report pan/zoom gestures instead of wheel events.
  void _touchpad(PointerEvent event) {
    if (event is PointerPanZoomUpdateEvent) {
      _wheel(-event.panDelta.dx, -event.panDelta.dy);
    } else if (event is PointerScrollEvent) {
      _wheel(event.scrollDelta.dx, event.scrollDelta.dy);
    }
  }

  void _wheel(double dx, double dy) {
    _wheelX += dx * 120 / pixelsPerNotch;
    _wheelY += dy * 120 / pixelsPerNotch;
    final x = _wheelX.truncate();
    final y = _wheelY.truncate();
    if (x == 0 && y == 0) {
      return;
    }
    _wheelX -= x;
    _wheelY -= y;
    _send(InputEventMessage(kind: InputKinds.wheel, deltaX: x, deltaY: y));
  }

  void _pen(PointerEvent event, PictureGeometry geometry) {
    final action = switch (event) {
      PointerDownEvent() => InputActions.down,
      PointerMoveEvent() => InputActions.move,
      PointerUpEvent() => InputActions.up,
      PointerCancelEvent() => InputActions.cancel,
      PointerHoverEvent() => InputActions.hover,
      _ => null,
    };
    if (action == null || (event is PointerDownEvent && !geometry.contains(event.localPosition))) {
      return;
    }
    final (x, y) = geometry.toPicture(event.localPosition);
    final range = event.pressureMax - event.pressureMin;
    final pressure = range <= 0
        ? (event.down ? 512 : 0)
        : ((event.pressure - event.pressureMin) / range * 1024).round();
    _send(
      InputEventMessage(
        kind: InputKinds.pointer,
        device: InputDevices.pen,
        action: action,
        x: x,
        y: y,
        buttons:
            (event.buttons & kSecondaryStylusButton != 0 ? InputButtons.barrel : 0) |
            (event.kind == PointerDeviceKind.invertedStylus ? InputButtons.eraser : 0),
        pressure: pressure.clamp(0, 1024),
      ),
    );
  }

  void _directTouch(PointerEvent event, PictureGeometry geometry) {
    final String action;
    switch (event) {
      case PointerDownEvent():
        if (!geometry.contains(event.localPosition) || _touchIds.length >= 10) {
          return;
        }
        var id = 0;
        while (_touchIds.containsValue(id)) {
          id++;
        }
        _touchIds[event.pointer] = id;
        action = InputActions.down;
      case PointerMoveEvent():
        action = InputActions.move;
      case PointerUpEvent():
        action = InputActions.up;
      case PointerCancelEvent():
        action = InputActions.cancel;
      default:
        return;
    }
    final id = _touchIds[event.pointer];
    if (id == null) {
      return;
    }
    if (action == InputActions.up || action == InputActions.cancel) {
      _touchIds.remove(event.pointer);
    }
    final (x, y) = geometry.toPicture(event.localPosition);
    final range = event.pressureMax - event.pressureMin;
    _send(
      InputEventMessage(
        kind: InputKinds.pointer,
        device: InputDevices.touch,
        action: action,
        pointerId: id,
        x: x,
        y: y,
        pressure: range <= 0 ? 0 : ((event.pressure - event.pressureMin) / range * 1024).round().clamp(0, 1024),
      ),
    );
  }

  void _trackpad(PointerEvent event, PictureGeometry geometry) {
    final now = _clock.elapsed;
    switch (event) {
      case PointerDownEvent():
        if (_fingers.isEmpty) {
          _gestureStart = now;
          _gestureTravel = 0;
          _gestureFingers = 0;
          _dragArmed = _lastTap != null && now - _lastTap! < _dragAfterTap;
        }
        _fingers[event.pointer] = event.localPosition;
        if (_fingers.length > _gestureFingers) {
          _gestureFingers = _fingers.length;
        }
      case PointerMoveEvent():
        final last = _fingers[event.pointer];
        if (last == null) {
          return;
        }
        _fingers[event.pointer] = event.localPosition;
        final delta = event.localPosition - last;
        _gestureTravel += delta.distance;
        if (_fingers.length == 1) {
          if (_dragArmed && !_dragging && _gestureTravel > _tapSlop / 2) {
            _dragging = true;
            _send(
              const InputEventMessage(kind: InputKinds.button, action: InputActions.down, buttons: InputButtons.left),
            );
          }
          _relative(delta * geometry.streamPerLogical * trackpadSpeed);
        } else {
          // Two fingers scroll; each finger reports, so halve the movement. Content follows the fingers.
          _wheel(-delta.dx / 2 * 3, -delta.dy / 2 * 3);
        }
      case PointerUpEvent() || PointerCancelEvent():
        if (_fingers.remove(event.pointer) == null || _fingers.isNotEmpty) {
          return;
        }
        final start = _gestureStart;
        final quick = start != null && now - start < _tapTime && _gestureTravel < _tapSlop;
        if (_dragging) {
          _dragging = false;
          _send(const InputEventMessage(kind: InputKinds.button, action: InputActions.up, buttons: InputButtons.left));
          _lastTap = null;
        } else if (quick && event is PointerUpEvent) {
          final button = _gestureFingers >= 2 ? InputButtons.right : InputButtons.left;
          _send(InputEventMessage(kind: InputKinds.button, action: InputActions.down, buttons: button));
          _send(InputEventMessage(kind: InputKinds.button, action: InputActions.up, buttons: button));
          _lastTap = button == InputButtons.left ? now : null;
        } else {
          _lastTap = null;
        }
        _dragArmed = false;
        _gestureStart = null;
      default:
        break;
    }
  }

  void _relative(Offset delta) {
    _moveX += delta.dx;
    _moveY += delta.dy;
    final x = _moveX.truncate();
    final y = _moveY.truncate();
    if (x == 0 && y == 0) {
      return;
    }
    _moveX -= x;
    _moveY -= y;
    _send(InputEventMessage(kind: InputKinds.move, deltaX: x, deltaY: y));
  }
}

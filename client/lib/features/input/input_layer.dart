import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/protocol/messages.dart';
import '../../core/settings/client_settings.dart';
import '../../core/video/video_decoder.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_services.dart' show videoView;
import '../../ui/sl_theme.dart';
import '../connection/connection_controller.dart';
import 'key_codes.dart';
import 'picture_geometry.dart';
import 'remote_input.dart';

/// The host's picture with its mouse pointer drawn on top, and, when the
/// host allows it, the input layer: pointer events become InputEvents and
/// hardware key presses go to the host while the picture has focus.
class RemotePicture extends StatefulWidget {
  const RemotePicture({super.key, required this.controller, required this.settings});

  final ConnectionController controller;
  final ClientSettings settings;

  @override
  State<RemotePicture> createState() => _RemotePictureState();
}

class _RemotePictureState extends State<RemotePicture> {
  late final RemoteInput _input = RemoteInput(widget.controller.sendInput);
  final _focus = FocusNode(debugLabel: 'remote-picture');
  bool _wasAllowed = false;

  @override
  void dispose() {
    _input.reset();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!widget.controller.inputAllowed) {
      return KeyEventResult.ignored;
    }
    final code = keyCodes[event.physicalKey];
    switch (event) {
      case KeyDownEvent() || KeyRepeatEvent():
        if (code != null) {
          widget.controller.sendInput(InputEventMessage(kind: InputKinds.key, action: InputActions.down, code: code));
        } else if (event.character case final text? when text.isNotEmpty) {
          widget.controller.sendInput(InputEventMessage(kind: InputKinds.text, text: text));
        } else {
          return KeyEventResult.ignored;
        }
      case KeyUpEvent():
        if (code == null) {
          return KeyEventResult.ignored;
        }
        widget.controller.sendInput(InputEventMessage(kind: InputKinds.key, action: InputActions.up, code: code));
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final video = controller.video!;
    final allowed = controller.inputAllowed;
    if (_wasAllowed && !allowed) {
      _input.reset();
    }
    _wasAllowed = allowed;

    return ClipRRect(
      borderRadius: SlRadius.card,
      child: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final geometry = PictureGeometry(
              viewport: constraints.biggest,
              width: video.width,
              height: video.height,
              fit: widget.settings.pictureFit,
            );
            void handle(PointerEvent event) {
              if (event is PointerDownEvent) {
                _focus.requestFocus();
              }
              _input.handle(event, geometry, widget.settings.touchMode);
            }

            // Always the whole viewport. Sized by its children, the stack took the
            // size of the hidden pointer (zero width while the host's pointer is on
            // another display) and clipped the picture away: a black screen until
            // the pointer came back.
            final picture = SizedBox.fromSize(
              size: constraints.biggest,
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned.fromRect(
                    rect: geometry.rect,
                    child: KeyedSubtree(
                      key: const Key('hud-picture'),
                      child: _Unpadded(buffer: controller.videoBuffer, child: videoView(controller.textureId!)),
                    ),
                  ),
                  if (controller.cursorShape case final shape?)
                    _Cursor(shape: shape, position: controller.cursorPosition, geometry: geometry),
                ],
              ),
            );
            if (!allowed) {
              return picture;
            }
            return Focus(
              focusNode: _focus,
              autofocus: true,
              onKeyEvent: _onKey,
              child: MouseRegion(
                // The host's pointer is drawn on the picture; hide this device's own.
                cursor: controller.cursorShape == null ? MouseCursor.defer : SystemMouseCursors.none,
                child: Listener(
                  key: const Key('input-layer'),
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: handle,
                  onPointerMove: handle,
                  onPointerUp: handle,
                  onPointerCancel: handle,
                  onPointerHover: handle,
                  onPointerSignal: handle,
                  onPointerPanZoomUpdate: handle,
                  child: picture,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The host's pointer image at its position, scaled like the picture.
/// Shows only the picture part of a padded decoder buffer: the texture is
/// enlarged so its padding falls outside, then clipped.
class _Unpadded extends StatelessWidget {
  const _Unpadded({required this.buffer, required this.child});

  final DecodedBuffer? buffer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final buffer = this.buffer;
    if (buffer == null || !buffer.isPadded) {
      return child;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // One more row or column is cut on a padded side: the texture's
        // filtering blends the last picture row with the padding beside it.
        final visibleWidth = buffer.width > buffer.visibleWidth ? buffer.visibleWidth - 1 : buffer.visibleWidth;
        final visibleHeight = buffer.height > buffer.visibleHeight ? buffer.visibleHeight - 1 : buffer.visibleHeight;
        final width = constraints.maxWidth * buffer.width / visibleWidth;
        final height = constraints.maxHeight * buffer.height / visibleHeight;
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: width,
            maxWidth: width,
            minHeight: height,
            maxHeight: height,
            child: child,
          ),
        );
      },
    );
  }
}

class _Cursor extends StatefulWidget {
  const _Cursor({required this.shape, required this.position, required this.geometry});

  final CursorShapeMessage shape;
  final ValueListenable<CursorPositionMessage?> position;
  final PictureGeometry geometry;

  @override
  State<_Cursor> createState() => _CursorState();
}

class _CursorState extends State<_Cursor> {
  ui.Image? _image;
  CursorShapeMessage? _decoded;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(_Cursor old) {
    super.didUpdateWidget(old);
    if (!identical(old.shape, widget.shape)) {
      _decode();
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  void _decode() {
    final shape = widget.shape;
    _decoded = shape;
    ui.decodeImageFromPixels(shape.rgba, shape.width, shape.height, ui.PixelFormat.rgba8888, (image) {
      if (!mounted || !identical(_decoded, shape)) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) {
      return const SizedBox.shrink();
    }
    final shape = widget.shape;
    final scale = widget.geometry.rect.width / (shape.displayWidth == 0 ? widget.geometry.width : shape.displayWidth);
    return ValueListenableBuilder<CursorPositionMessage?>(
      valueListenable: widget.position,
      builder: (context, position, _) {
        if (position == null || !position.visible) {
          return const SizedBox.shrink();
        }
        final at = widget.geometry.fromPicture(position.x, position.y);
        return Positioned(
          key: const Key('host-cursor'),
          left: at.dx - shape.hotspotX * scale,
          top: at.dy - shape.hotspotY * scale,
          width: shape.width * scale,
          height: shape.height * scale,
          child: IgnorePointer(
            child: RawImage(image: image, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
          ),
        );
      },
    );
  }
}

/// On-screen keyboard for the host: the device's keyboard types text, and a
/// row of keys it lacks (Esc, Tab, arrows, Delete) with Ctrl, Alt and the
/// Windows key that apply to the next key or letter.
class SoftKeyboardBar extends StatefulWidget {
  const SoftKeyboardBar({super.key, required this.send});

  final void Function(InputEventMessage event) send;

  @override
  State<SoftKeyboardBar> createState() => _SoftKeyboardBarState();
}

class _SoftKeyboardBarState extends State<SoftKeyboardBar> {
  // The field always holds this; typing adds after it, Backspace eats into it.
  static const _sentinel = '​​';

  final _text = TextEditingController(text: _sentinel);
  final _focus = FocusNode(debugLabel: 'soft-keyboard');
  final Set<String> _modifiers = {};

  @override
  void initState() {
    super.initState();
    _resetField();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _resetField() {
    _text.value = const TextEditingValue(
      text: _sentinel,
      selection: TextSelection.collapsed(offset: _sentinel.length),
    );
  }

  void _key(String code) {
    final held = _modifiers.toList();
    for (final modifier in held) {
      widget.send(InputEventMessage(kind: InputKinds.key, action: InputActions.down, code: modifier));
    }
    widget.send(InputEventMessage(kind: InputKinds.key, action: InputActions.down, code: code));
    widget.send(InputEventMessage(kind: InputKinds.key, action: InputActions.up, code: code));
    for (final modifier in held.reversed) {
      widget.send(InputEventMessage(kind: InputKinds.key, action: InputActions.up, code: modifier));
    }
    if (held.isNotEmpty) {
      setState(_modifiers.clear);
    }
  }

  void _changed(String value) {
    if (value.length < _sentinel.length) {
      for (var i = value.length; i < _sentinel.length; i++) {
        _key('Backspace');
      }
    } else {
      final typed = value.replaceAll('​', '');
      if (typed.isNotEmpty) {
        _type(typed);
      }
    }
    _resetField();
  }

  void _type(String typed) {
    if (_modifiers.isEmpty) {
      widget.send(InputEventMessage(kind: InputKinds.text, text: typed));
      return;
    }
    // With Ctrl, Alt or Win held, letters and digits are keys (Ctrl+C, not "c").
    for (final rune in typed.runes) {
      final c = String.fromCharCode(rune).toUpperCase();
      final code = RegExp(r'^[A-Z]$').hasMatch(c)
          ? 'Key$c'
          : RegExp(r'^[0-9]$').hasMatch(c)
          ? 'Digit$c'
          : null;
      if (code != null) {
        _key(code);
      } else {
        widget.send(InputEventMessage(kind: InputKinds.text, text: String.fromCharCode(rune)));
      }
    }
  }

  void _toggle(String modifier) => setState(() {
    if (!_modifiers.remove(modifier)) {
      _modifiers.add(modifier);
    }
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget key(String label, String code, {IconData? icon}) =>
        _BarKey(key: Key('soft-$code'), label: label, icon: icon, onTap: () => _key(code));
    Widget modifier(String label, String code) =>
        _BarKey(key: Key('soft-$code'), label: label, selected: _modifiers.contains(code), onTap: () => _toggle(code));

    return Container(
      padding: const EdgeInsets.all(SlSpace.xs),
      decoration: BoxDecoration(
        color: SlColors.low,
        borderRadius: SlRadius.overlay,
        border: Border.all(color: SlColors.outlineVariant),
      ),
      child: Row(
        children: [
          // Off-screen field that receives the device keyboard's text.
          SizedBox(
            width: 1,
            height: 1,
            child: Opacity(
              opacity: 0,
              child: TextField(
                key: const Key('soft-keyboard-field'),
                controller: _text,
                focusNode: _focus,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword,
                textInputAction: TextInputAction.newline,
                maxLines: null,
                onChanged: _changed,
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  modifier('Ctrl', 'ControlLeft'),
                  modifier('Alt', 'AltLeft'),
                  modifier('Win', 'MetaLeft'),
                  key('Esc', 'Escape'),
                  key('Tab', 'Tab'),
                  key('', 'ArrowLeft', icon: Icons.arrow_back),
                  key('', 'ArrowUp', icon: Icons.arrow_upward),
                  key('', 'ArrowDown', icon: Icons.arrow_downward),
                  key('', 'ArrowRight', icon: Icons.arrow_forward),
                  key(l.keyDelete, 'Delete'),
                  key('', 'Enter', icon: Icons.keyboard_return),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: l.keyboardShowDevice,
            onPressed: () {
              _focus.unfocus();
              _focus.requestFocus();
              SystemChannels.textInput.invokeMethod<void>('TextInput.show');
            },
            icon: const Icon(Icons.keyboard, size: 20, color: SlColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _BarKey extends StatelessWidget {
  const _BarKey({super.key, required this.label, required this.onTap, this.icon, this.selected = false});

  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(2),
    child: Material(
      color: selected ? SlColors.primary.withValues(alpha: 0.2) : SlColors.high,
      shape: RoundedRectangleBorder(
        borderRadius: SlRadius.control,
        side: BorderSide(color: selected ? SlColors.primary : SlColors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: SlRadius.control,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: SlSpace.sm),
          child: icon != null
              ? Icon(icon, size: 18, color: SlColors.onSurface)
              : Text(label, style: SlText.labelMd.copyWith(color: selected ? SlColors.primary : SlColors.onSurface)),
        ),
      ),
    ),
  );
}

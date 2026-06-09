import 'dart:convert';
import 'dart:io';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Offset, Rect;
import 'package:screen_retriever/screen_retriever.dart';

/// Manages the separate customer-facing window on Windows desktop setups.
/// Android tablets use a single screen — this service is a no-op there.
class CustomerDisplayWindowService {
  CustomerDisplayWindowService._();
  static final CustomerDisplayWindowService instance = CustomerDisplayWindowService._();

  static const _windowArg = 'customer_display';
  int? _windowId;

  bool get isSupported => !kIsWeb && Platform.isWindows;

  /// True when this isolate is the dedicated customer-display sub-window.
  static bool isCustomerDisplayWindow(List<String> args) {
    return args.isNotEmpty && args.first == 'multi_window';
  }

  /// Open (or focus) the customer display on a second monitor when available.
  Future<void> ensureOpen() async {
    if (!isSupported) return;

    try {
      if (_windowId != null) {
        final controller = WindowController.fromWindowId(_windowId!);
        await controller.show();
        return;
      }

      final controller = await DesktopMultiWindow.createWindow(_windowArg);
      _windowId = controller.windowId;

      final displays = await ScreenRetriever.instance.getAllDisplays();
      final target   = displays.length > 1 ? displays[1] : displays.first;
      final pos      = target.visiblePosition ?? Offset.zero;
      final size     = target.size;

      await controller.setTitle('Customer Display');
      await controller.setFrame(Rect.fromLTWH(
        pos.dx + 40,
        pos.dy + 40,
        (size.width * 0.85).clamp(640, 1200),
        (size.height * 0.85).clamp(480, 900),
      ));
      await controller.show();
    } catch (e) {
      debugPrint('[CustomerDisplay] Failed to open sub-window: $e');
    }
  }

  Future<void> close() async {
    if (_windowId == null) return;
    try {
      final controller = WindowController.fromWindowId(_windowId!);
      await controller.close();
    } catch (_) {}
    _windowId = null;
  }

  /// Broadcast cart updates to the customer display sub-window.
  Future<void> broadcastState(Map<String, dynamic> state) async {
    if (!isSupported || _windowId == null) return;
    try {
      await DesktopMultiWindow.invokeMethod(
        _windowId!,
        'update_display',
        jsonEncode(state),
      );
    } catch (e) {
      debugPrint('[CustomerDisplay] Broadcast failed: $e');
    }
  }
}

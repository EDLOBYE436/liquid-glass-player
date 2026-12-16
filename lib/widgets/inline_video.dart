import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/player_service.dart';

/// Renders only the official player. Queue, artwork layout and transport
/// controls are owned by NowPlayingScreen.
class InlineVideo extends StatefulWidget {
  const InlineVideo(
      {required super.key, required this.player, required this.serial});
  final PlayerService player;
  final int serial;

  @override
  State<InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<InlineVideo> with WidgetsBindingObserver {
  late final source = widget.player.videoSource;
  bool visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (widget.player.online && widget.player.videoSerial == widget.serial) {
        widget.player.pause();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = ModalRoute.isCurrentOf(context) ?? true;
    if (visible &&
        !active &&
        widget.player.online &&
        widget.player.videoSerial == widget.serial) {
      widget.player.pause();
    }
    visible = active;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.player.detachVideo(widget.serial);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void created(int id) {
      if (mounted) widget.player.attachVideo(id, widget.serial);
    }

    const viewType = 'com.worldis391/inline';
    const codec = StandardMessageCodec();
    final Widget video;
    if (Platform.isIOS) {
      video = UiKitView(
          viewType: viewType,
          creationParams: source,
          creationParamsCodec: codec,
          onPlatformViewCreated: created);
    } else if (Platform.isAndroid) {
      video = AndroidView(
          viewType: viewType,
          creationParams: source,
          creationParamsCodec: codec,
          onPlatformViewCreated: created);
    } else {
      video = const Center(child: Text('YouTube · iPhone or Android'));
    }
    return Center(
        child: SizedBox(
            width: double.infinity,
            height: (MediaQuery.sizeOf(context).width * 0.57).clamp(204, 340),
            child: ColoredBox(color: Colors.black, child: video)));
  }
}

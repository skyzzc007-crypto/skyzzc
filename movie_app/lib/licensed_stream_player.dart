import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'models/catalog_models.dart';

/// Plays direct HTTPS streams returned by an explicitly authorized adapter.
/// It does not scrape provider pages or bypass DRM, login, or restrictions.
class LicensedStreamPlayer extends StatefulWidget {
  final PlaybackSource source;
  const LicensedStreamPlayer({super.key, required this.source});
  @override State<LicensedStreamPlayer> createState() => _LicensedStreamPlayerState();
}

class _LicensedStreamPlayerState extends State<LicensedStreamPlayer> {
  VideoPlayerController? _controller;
  String? _error;
  bool _loading = true;
  @override void initState() { super.initState(); _initialize(); }
  Future<void> _initialize() async {
    final source = widget.source;
    final uri = Uri.tryParse(source.url);
    final path = uri?.path.toLowerCase() ?? '';
    final supported = path.endsWith('.m3u8') || path.endsWith('.mp4') || path.endsWith('.m4v') || path.endsWith('.mov');
    if (source.kind != SourceKind.inAppStream || !source.playableInApp || uri == null || uri.scheme != 'https' || uri.host.isEmpty || !supported) {
      setState(() { _loading = false; _error = '此来源不是已验证的 HTTPS HLS/MP4 直播放流。请使用来源提供的官方播放页面。'; });
      return;
    }
    final controller = VideoPlayerController.networkUrl(uri);
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _error = '播放源暂时无法打开。请检查来源权限或切换其他已授权线路。'; });
      await controller.dispose();
      _controller = null;
    }
  }
  @override void dispose() { _controller?.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      appBar: AppBar(title: Text(widget.source.name), actions: [Padding(padding: const EdgeInsets.only(right: 12), child: Center(child: Text(widget.source.quality, style: Theme.of(context).textTheme.labelSmall)))]),
      body: Center(child: _loading ? const CircularProgressIndicator() : _error != null ? Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)) : controller == null ? const Text('播放器未就绪') : AspectRatio(aspectRatio: controller.value.aspectRatio, child: Stack(alignment: Alignment.bottomCenter, children: [VideoPlayer(controller), VideoProgressIndicator(controller, allowScrubbing: true, padding: const EdgeInsets.all(12)), Align(alignment: Alignment.center, child: IconButton.filled(iconSize: 42, onPressed: () { setState(() { controller.value.isPlaying ? controller.pause() : controller.play(); }); }, icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow)))]))),
    );
  }
}
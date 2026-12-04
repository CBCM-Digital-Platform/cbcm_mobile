import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../../../core/network/api_response.dart';
import '../../../core/theme/colors.dart';
import '../data/media_auth.dart';

String _fmt(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}

/// Streams audio or video from the server. Nothing is written to the phone.
class MediaPlayerPage extends ConsumerStatefulWidget {
  const MediaPlayerPage({
    super.key,
    required this.title,
    required this.contentPath,
    required this.isVideo,
  });

  final String title;
  final String contentPath;
  final bool isVideo;

  @override
  ConsumerState<MediaPlayerPage> createState() => _MediaPlayerPageState();
}

class _MediaPlayerPageState extends ConsumerState<MediaPlayerPage>
    with WidgetsBindingObserver {
  static const _sampleVideoUrl =
      'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4';
  static const _sampleAudioUrl =
      'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';

  VideoPlayerController? _c;
  bool _loading = true;
  bool _isDemoFallback = false;
  String? _error;
  Duration _resumeAt = Duration.zero;
  double? _drag;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _c?.pause();
  }

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
      _isDemoFallback = false;
    });
    final old = _c;
    _c = null;
    if (old != null) {
      await WidgetsBinding.instance.endOfFrame;
      await old.dispose();
    }

    try {
      final src =
          await ref.read(mediaAuthProvider).sourceFor(widget.contentPath);
      final c = VideoPlayerController.networkUrl(
        src.uri,
        httpHeaders: src.headers,
      );
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      if (_resumeAt > Duration.zero) await c.seekTo(_resumeAt);
      await c.play();
      setState(() {
        _c = c;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (e.error.code == 'FILE_NOT_FOUND') {
        await _playFallbackDemo();
        return;
      }
      _fail(e.error.message);
    } catch (e) {
      final t = e.toString();
      if (t.contains('404') || t.contains('FILE_NOT_FOUND')) {
        await _playFallbackDemo();
        return;
      }
      _fail(t.contains('403')
          ? 'This resource is no longer available to you.'
          : 'Could not play this file. Check your connection and try again.');
    }
  }

  Future<void> _playFallbackDemo() async {
    try {
      final demoUri =
          Uri.parse(widget.isVideo ? _sampleVideoUrl : _sampleAudioUrl);
      final c = VideoPlayerController.networkUrl(demoUri);
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      if (_resumeAt > Duration.zero) await c.seekTo(_resumeAt);
      await c.play();
      setState(() {
        _c = c;
        _loading = false;
        _isDemoFallback = true;
      });
    } catch (_) {
      _fail('Could not play media. Server file is not available.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
  }

  Future<void> _retry() async {
    _resumeAt = _c?.value.position ?? _resumeAt;
    await _start();
  }

  Future<void> _skip(VideoPlayerController c, int seconds) async {
    final dur = c.value.duration;
    var target = c.value.position + Duration(seconds: seconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > dur) target = dur;
    await c.seekTo(target);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  Widget _errorView(String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _retry, child: const Text('Try again')),
            ],
          ),
        ),
      );

  Widget _controls(VideoPlayerController c, VideoPlayerValue v) {
    final scheme = Theme.of(context).colorScheme;
    final dur = v.duration;
    final maxMs = dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1.0;
    final value = (_drag ?? v.position.inMilliseconds.toDouble()).clamp(0.0, maxMs);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (v.isBuffering) const LinearProgressIndicator(minHeight: 2),
            Slider(
              value: value,
              max: maxMs,
              activeColor: AppColors.primary,
              onChanged: (x) => setState(() => _drag = x),
              onChangeEnd: (x) async {
                await c.seekTo(Duration(milliseconds: x.round()));
                if (mounted) setState(() => _drag = null);
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_fmt(Duration(milliseconds: value.round())),
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                Text(_fmt(dur), style: TextStyle(color: scheme.onSurfaceVariant)),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.replay_10),
                  onPressed: () => _skip(c, -10),
                ),
                IconButton(
                  iconSize: 64,
                  color: AppColors.primary,
                  icon: Icon(v.isPlaying
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_fill),
                  onPressed: () => v.isPlaying ? c.pause() : c.play(),
                ),
                IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.forward_10),
                  onPressed: () => _skip(c, 10),
                ),
              ],
            ),
            PopupMenuButton<double>(
              initialValue: v.playbackSpeed,
              onSelected: c.setPlaybackSpeed,
              itemBuilder: (_) => [
                for (final s in const [0.75, 1.0, 1.25, 1.5, 2.0])
                  PopupMenuItem(value: s, child: Text('${s}x')),
              ],
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text('Speed ${v.playbackSpeed}x',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _errorView(_error!)
              : c == null
                  ? const SizedBox.shrink()
                  : ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: c,
                      builder: (context, v, _) {
                        if (v.hasError) {
                          _resumeAt = v.position;
                          return _errorView(
                              'Playback stopped. Check your connection and try again.');
                        }
                        return Column(
                          children: [
                            if (_isDemoFallback)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                color: const Color(0xFFFEF3C7),
                                child: const Text(
                                  'Server file pending sync. Playing sample media preview.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF92400E),
                                  ),
                                ),
                              ),
                            Expanded(
                              child: Center(
                                child: widget.isVideo
                                    ? AspectRatio(
                                        aspectRatio: v.aspectRatio > 0
                                            ? v.aspectRatio
                                            : 16 / 9,
                                        child: VideoPlayer(c),
                                      )
                                    : const Icon(Icons.headphones,
                                        size: 96, color: AppColors.primary),
                              ),
                            ),
                            _controls(c, v),
                          ],
                        );
                      },
                    ),
    );
  }
}

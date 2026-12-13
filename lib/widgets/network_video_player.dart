import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class NetworkVideoPlayer extends StatefulWidget {
  final String url;
  final bool autoPlay;
  final bool looping;
  final BoxFit fit;

  const NetworkVideoPlayer({
    super.key,
    required this.url,
    this.autoPlay = false,
    this.looping = false,
    this.fit = BoxFit.contain,
  });

  @override
  State<NetworkVideoPlayer> createState() => _NetworkVideoPlayerState();
}

class _NetworkVideoPlayerState extends State<NetworkVideoPlayer> {
  late VideoPlayerController _controller;
  late Future<void> _initialized;

  @override
  void initState() {
    super.initState();
    _createController();
  }

  @override
  void didUpdateWidget(covariant NetworkVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _controller.dispose();
      _createController();
    } else if (oldWidget.autoPlay != widget.autoPlay) {
      _initialized = _initialized.then((_) {
        return widget.autoPlay ? _controller.play() : _controller.pause();
      });
    }
  }

  void _createController() {
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _initialized = _initializeController();
  }

  Future<void> _initializeController() async {
    await _controller.initialize();
    await _controller.setLooping(widget.looping);
    if (widget.autoPlay) await _controller.play();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    if (_controller.value.isPlaying) {
      await _controller.pause();
    } else {
      await _controller.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initialized,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Icon(Icons.video_library_outlined, color: Colors.white),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: CircularProgressIndicator(color: Colors.white),
          );
        }

        final size = _controller.value.size;
        return GestureDetector(
          onTap: _togglePlayback,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: FittedBox(
                  fit: widget.fit,
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: VideoPlayer(_controller),
                  ),
                ),
              ),
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: _controller,
                builder: (context, value, _) => value.isPlaying
                    ? const SizedBox.shrink()
                    : const CircleAvatar(
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.play_arrow, color: Colors.white),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

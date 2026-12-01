import 'ph.dart';
import 'media_visibility.dart';
import 'ui.dart' show t_;
import 'api.dart' show Session, newUploadIntent;
import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

const int maxVoiceSeconds = 120;

String _clock(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Records a voice message. Calls [onDone] with the AAC bytes, or [onCancel] when discarded.
class VoiceRecorderBar extends StatefulWidget {
  const VoiceRecorderBar({super.key, required this.onDone, required this.onCancel, required this.onError, this.recordingClock});
  /// Monotonic elapsed source for focused timing fixtures.
  final Duration Function()? recordingClock;
  final void Function(List<int> bytes) onDone;
  final VoidCallback onCancel;
  final void Function(String message) onError;
  @override
  State<VoiceRecorderBar> createState() => _VoiceRecorderBarState();
}

class _VoiceRecorderBarState extends State<VoiceRecorderBar> with MediaVisibility<VoiceRecorderBar> {
  final AudioRecorder _rec = AudioRecorder();
  late final Future<void> _starting;
  Future<void>? _ending, _closing;
  Timer? _tick;
  final Stopwatch _recordingWatch = Stopwatch();
  Duration _startedAt = Duration.zero;
  Duration _elapsed = Duration.zero;
  Duration get _now => widget.recordingClock?.call() ?? _recordingWatch.elapsed;
  void _readElapsed() {
    final current = _now - _startedAt;
    if (current > _elapsed) _elapsed = current;
  }
  String? _path, _stoppedPath;
  bool _ready = false, _finished = false, _cancelled = false;
  bool _startRequested = false, _nativeEnded = false, _notified = false;
  bool get _active => mounted && !_cancelled && mediaVisible;

  @override
  void initState() {
    super.initState();
    _starting = Future<void>.microtask(_start);
  }

  Future<void> _deleteFiles() async {
    for (final path in {_path, _stoppedPath}.whereType<String>()) {
      try { final file = File(path); if (await file.exists()) await file.delete(); } catch (_) {}
    }
  }

  Future<void> _cancelNative() async {
    if (_startRequested && !_nativeEnded) {
      try { await _rec.cancel(); _nativeEnded = true; } catch (_) {}
    }
    await _deleteFiles();
  }

  void _notifyCancel() {
    if (mounted && !_notified) { _notified = true; widget.onCancel(); }
  }

  void _error(String message) {
    if (!_active) return;
    widget.onError(t_(message));
    if (_active) _notifyCancel();
  }

  Future<void> _start() async {
    if (!_active) {
      _cancelled = true;
      _finished = true;
      _notifyCancel();
      return;
    }
    if (_finished) return;
    try {
      final allowed = await _rec.hasPermission();
      if (!_active || _finished) return;
      if (!allowed) {
        _finished = true;
        _error('Microphone permission is needed to record. Allow it in Settings.');
        return;
      }
      final dir = await getTemporaryDirectory();
      if (!_active || _finished) return;
      _path = '${dir.path}/voice-${newUploadIntent()}.m4a';
      _startRequested = true;
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 48000, sampleRate: 22050, numChannels: 1), path: _path!);
      if (!_active || _finished) return;
      _recordingWatch.start();
      _startedAt = _now;
      setState(() => _ready = true);
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!_active || _finished) return;
        setState(_readElapsed);
        if (_elapsed.inSeconds >= maxVoiceSeconds) _send();
      });
    } catch (_) {
      await _cancelNative();
      if (_active && !_finished) {
        _finished = true;
        _error('Could not start recording.');
      }
    }
  }

  Future<void> _send() async {
    if (_finished || !_ready || !_active) return;
    _readElapsed();
    _recordingWatch.stop();
    setState(() => _finished = true);
    _tick?.cancel();
    _ending = _sendAndFinish();
    await _ending;
  }

  Future<void> _sendAndFinish() async {
    try {
      await _starting;
      _stoppedPath = await _rec.stop();
      _nativeEnded = true;
      final path = _stoppedPath ?? _path;
      if (!_active) return;
      if (path == null || _elapsed.inMilliseconds < 800) {
        _error('Hold on a little longer. That was too short.');
        return;
      }
      final bytes = await File(path).readAsBytes();
      // Finish private-file cleanup before handing bytes to a callback that
      // can remove this widget or start an upload. Recheck visibility afterward.
      await _cancelNative();
      if (_active && !_notified) { _notified = true; widget.onDone(bytes); }
    } catch (_) {
      _error('Could not save the recording.');
    } finally {
      await _cancelNative();
      if (_cancelled) _notifyCancel();
    }
  }

  Future<void> _discard() async {
    if (_finished) return;
    _cancelled = true;
    _recordingWatch.stop();
    setState(() => _finished = true);
    _tick?.cancel();
    _ending = _discardAndFinish();
    await _ending;
  }

  Future<void> _discardAndFinish() async {
    await _starting;
    await _cancelNative();
    _notifyCancel();
  }

  @override
  void mediaVisibilityChanged(bool visible) {
    if (visible) return;
    _cancelled = true;
    if (!_finished) _discard();
  }

  Future<void> _shutdown() => _closing ??= () async {
    await _starting;
    await _ending;
    await _cancelNative();
    try { await _rec.dispose(); } catch (_) {}
  }();

  @override
  void dispose() {
    _cancelled = true;
    _recordingWatch.stop();
    _tick?.cancel();
    // A start/stop in flight owns the recorder until it returns. Shutdown waits
    // for both, then cancels remaining capture and deletes only our temp files.
    _shutdown();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      IconButton(onPressed: _finished ? null : _discard, icon: PhIcon('trash', color: scheme.error), tooltip: t_('Discard')),
      PhIcon('circle-fill', size: 14, color: _ready && !_finished ? scheme.error : scheme.outline),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(_finished ? t_('Finishing') : _ready ? _clock(_elapsed) : t_('Starting'), style: const TextStyle(fontWeight: FontWeight.w600)),
        if (!_finished) Text(t_('Recording'), style: TextStyle(color: scheme.onSurfaceVariant)),
      ])),
      IconButton.filled(onPressed: _ready && !_finished ? _send : null, icon: PhIcon('paper-plane-tilt-fill', color: scheme.onPrimary), tooltip: t_('Send voice message')),
    ]);
  }
}

/// Play and pause a received or sent voice message.
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({super.key, required this.url, this.session});
  final String url;

  /// When set, the file is fetched with the person's sign-in (chat voice messages need it).
  final Session? session;
  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> with MediaVisibility<VoiceBubble> {
  static _VoiceBubbleState? _playbackOwner;
  Future<void> _yieldPlayback() async {
    _commandTimer?.cancel();
    ++_generation;
    _seeking = null;
    if (mounted) setState(() { _playing = false; _busy = false; });
    await _player?.pause();
  }
  Future<void> _claimPlayback() async {
    final previous = _playbackOwner;
    _playbackOwner = this;
    if (previous != null && !identical(previous, this)) await previous._yieldPlayback();
  }
  Timer? _commandTimer;
  void _releasePlayback() {
    _commandTimer?.cancel();
    if (identical(_playbackOwner, this)) _playbackOwner = null;
  }
  AudioPlayer? _player;
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _playing = false;
  bool _busy = false;
  bool _sourceReady = false;
  int _generation = 0;
  int _completedGeneration = -1;
  Duration _pos = Duration.zero;
  Duration _total = Duration.zero;
  double? _seeking;

  AudioPlayer _ensure() {
    final existing = _player;
    if (existing != null) return existing;
    final p = AudioPlayer();
    // One event subscription owns both completion and decoder failures. Errors
    // forwarded by filtered streams otherwise become uncaught asynchronous
    // errors, leaving a failed bubble labelled as playing.
    _subs.add(p.eventStream.listen((event) {
      if (!mounted || !identical(_player, p)) return;
      if (event.eventType == AudioEventType.duration && event.duration != null) {
        setState(() => _total = event.duration!);
      } else if (event.eventType == AudioEventType.complete) {
        _completedGeneration=++_generation;
        _releasePlayback();
        // The default native release mode discards its prepared source at
        // completion. A later explicit Play must prepare it again.
        setState(() { _busy = false; _playing = false; _sourceReady = false; _seeking = null; _pos = Duration.zero; });
      }
    }, onError: (Object _, StackTrace _) {
      if (!mounted || !identical(_player, p)) return;
      _releasePlayback();
      _generation++;
      _retirePlayer();
      setState(() {
        _busy = false;
        _playing = false;
        _sourceReady = false;
        _seeking = null;
        _pos = Duration.zero;
        _total = Duration.zero;
      });
      if (mediaVisible) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t_('Could not play this voice message.'))));
      }
    }));
    _subs.add(p.onPositionChanged.listen((d) {
      if (mounted && identical(_player, p)) setState(() => _pos = d);
    }, onError: (Object _, StackTrace _) {}));
    _player = p;
    return p;
  }

  void _retirePlayer() {
    _commandTimer?.cancel();
    for (final s in _subs) { s.cancel(); }
    _subs.clear();
    final p = _player;
    _player = null;
    p?.dispose().catchError((_) {});
  }

  @override
  void mediaVisibilityChanged(bool visible) {
    if (visible) return;
    _releasePlayback();
    _generation++;
    _seeking = null;
    _player?.pause().catchError((_) {});
    if (mounted) setState(() { _playing = false; _busy = false; });
  }

  @override
  void didUpdateWidget(covariant VoiceBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.session != widget.session) {
      _releasePlayback();
      _generation++;
      _retirePlayer();
      _sourceReady = false;
      _seeking = null;
      _busy = false;
      _playing = false;
      _pos = Duration.zero;
      _total = Duration.zero;
    }
  }

  Future<void> _toggle() async {
    if (_busy || !mediaVisible) return;
    final generation = _generation;
    setState(() => _busy = true);
    final deadline = Timer(const Duration(seconds: 20), () {
      if (!mounted || generation != _generation) return;
      ++_generation;
      _releasePlayback();
      // Native commands are not cancelable. Detach this player so Retry has
      // its own decoder, and attempt cleanup without blocking the controls.
      _player?.pause().catchError((_) {});
      _retirePlayer();
      setState(() {
        _busy = false; _playing = false; _sourceReady = false;
        _seeking = null; _pos = Duration.zero; _total = Duration.zero;
      });
      if (mediaVisible) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t_('Could not play this voice message.'))));
      }
    });
    _commandTimer = deadline;
    try {
      final p = _ensure();
      if (_playing) {
        await p.pause();
        if (mounted && generation == _generation) {
          _releasePlayback();
          setState(() => _playing = false);
        }
      } else {
        await _claimPlayback();
        if (!mediaVisible || generation != _generation || !identical(_playbackOwner, this)) return;
        if (!_sourceReady) {
          final s = widget.session;
          final source = s == null ? UrlSource(widget.url) : BytesSource(await s.fetchBytes(widget.url));
          // A download or native decoder can finish after navigation/background.
          if (!mediaVisible || generation != _generation) return;
          await p.setSource(source);
          if (!mediaVisible || generation != _generation) return;
          _sourceReady = true;
        }
        await p.resume();
        // Completion is newer than this acknowledgement. Do not relabel it
        // playing or pause a fresh replay that now owns the same player.
        if(generation<_completedGeneration)return;
        if (!mediaVisible || generation != _generation) {
          await p.pause();
          return;
        }
        setState(() => _playing = true);
      }
    } catch (_) {
      if (mediaVisible && generation == _generation) {
        _releasePlayback();
        setState(() => _playing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t_('Could not play this voice message.'))));
      }
    } finally {
      deadline.cancel();
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  Future<void> _seek(double fraction) async {
    if (_busy || !mediaVisible || !_sourceReady || _total <= Duration.zero || _player == null) return;
    final generation = _generation;
    final p = _player!;
    final target = Duration(milliseconds: (_total.inMilliseconds * fraction.clamp(0.0, 1.0)).round());
    setState(() { _busy = true; _seeking = fraction.clamp(0.0, 1.0); });
    final deadline = Timer(const Duration(seconds: 35), () {
      if (!mounted || generation != _generation) return;
      ++_generation;
      _releasePlayback();
      p.pause().catchError((_) {});
      _retirePlayer();
      setState(() {
        _busy = false; _playing = false; _sourceReady = false;
        _seeking = null; _pos = Duration.zero; _total = Duration.zero;
      });
      if (mediaVisible) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t_('Could not move within this voice message.'))));
      }
    });
    _commandTimer = deadline;
    try {
      await p.seek(target);
      if (mounted && mediaVisible && generation == _generation) setState(() => _pos = target);
    } catch (_) {
      if (mounted && mediaVisible && generation == _generation) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t_('Could not move within this voice message.'))));
      }
    } finally {
      deadline.cancel();
      if (mounted && generation == _generation) setState(() { _busy = false; _seeking = null; });
    }
  }

  @override
  void dispose() {
    _releasePlayback();
    _generation++;
    _retirePlayer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = DefaultTextStyle.of(context).style.color ?? Theme.of(context).colorScheme.onSurface;
    final displayedPosition = _seeking == null ? _pos : Duration(milliseconds: (_total.inMilliseconds * _seeking!).round());
    final progress = _seeking ?? (_total.inMilliseconds == 0 ? 0.0 : (_pos.inMilliseconds / _total.inMilliseconds).clamp(0.0, 1.0));
    return SizedBox(
      width: 210,
      child: Row(children: [
        IconButton(tooltip: t_(_busy ? 'Loading voice message' : _playing ? 'Pause voice message' : 'Play voice message'), onPressed: _busy ? null : _toggle, icon: _busy ? SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2, color: ink)) : PhIcon(_playing ? Ph.pause_circle_filled : Ph.play_circle_fill, size: 36, color: ink)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SliderTheme(data: SliderTheme.of(context).copyWith(trackHeight: 4, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5), overlayShape: const RoundSliderOverlayShape(overlayRadius: 12)), child: Semantics(
              label: t_('Voice message position'),
              child: Slider(value: progress, activeColor: ink, inactiveColor: ink.withValues(alpha: .28),
                onChanged: !_busy && _sourceReady && _total > Duration.zero ? (v) => setState(() => _seeking = v) : null,
                onChangeEnd: !_busy && _sourceReady && _total > Duration.zero ? (v) => _seek(v) : null),
            )),
            const SizedBox(height: 4),
            Text(_total == Duration.zero ? t_('Voice message') : '${_clock(displayedPosition)} / ${_clock(_total)}', style: const TextStyle(fontSize: 11)),
          ]),
        ),
      ]),
    );
  }
}

import 'ph.dart';

import 'package:material_ui/material_ui.dart';

import 'ui.dart' show n_, t_, tf_;

class CallTile extends StatelessWidget {
  const CallTile({super.key, required this.name, this.video, this.muted = false});
  final String name;
  final Widget? video;
  final bool muted;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xFF141416),
      borderRadius: BorderRadius.circular(22),
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        if (video != null)
          Positioned.fill(child: video!)
        else
          const Center(
            child: PhIcon('user-fill', size: 64, color: Colors.white54),
          ),
        Positioned(
          left: 10,
          bottom: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(name, style: const TextStyle(color: Colors.white)),
          ),
        ),
        if (muted)
          Positioned(
            right: 10,
            top: 10,
            child: Semantics(
              label: t_('Microphone muted'),
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: const PhIcon('microphone-slash', size: 15, color: Colors.white),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The call screen without any LiveKit dependency, so it can be rendered offline.
class CallView extends StatelessWidget {
  const CallView({
    super.key,
    required this.title,
    required this.status,
    required this.failed,
    required this.video,
    required this.muted,
    required this.camOn,
    required this.tiles,
    required this.onMute,
    required this.onCamera,
    required this.onEnd,
    this.selfPreview,
    this.controlsBusy = false,
    this.onMinimize,
    this.elapsed = Duration.zero,
    this.speakerOn = false,
    this.canFlip = false,
    this.onFlipCamera,
    this.onSpeaker,
  });
  final String title;
  final String status;
  final bool failed;
  final bool video;
  final bool muted;
  final bool camOn;
  final List<Widget> tiles;
  final Widget? selfPreview;
  final bool controlsBusy;
  final VoidCallback onMute;
  final VoidCallback onCamera;
  final VoidCallback onEnd;
  final VoidCallback? onMinimize;
  final Duration elapsed;
  final bool speakerOn;
  final bool canFlip;
  final VoidCallback? onFlipCamera;
  final VoidCallback? onSpeaker;

  /// mm:ss, or h:mm:ss past an hour, in the reader's digits.
  String _clock(Duration value) {
    String two(int v) => v.toString().padLeft(2, '0');
    final minutes = value.inHours > 0 ? value.inMinutes.remainder(60) : value.inMinutes;
    final text = value.inHours > 0
        ? '${value.inHours}:${two(minutes)}:${two(value.inSeconds.remainder(60))}'
        : '${two(minutes)}:${two(value.inSeconds.remainder(60))}';
    return n_(text);
  }

  /// A coloured dot for the current transport state, so the state reads before
  /// the sentence does.
  Color _dot() {
    if (failed) return const Color(0xFFFF5A5F);
    final s = status.toLowerCase();
    if (s.startsWith('connected')) return const Color(0xFF3BE276);
    if (s.startsWith('reconnecting') || s.startsWith('connecting') || s.startsWith('waiting')) {
      return const Color(0xFFFFC24B);
    }
    return Colors.white54;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        leading: onMinimize != null
            ? IconButton(
                tooltip: t_('Minimize call'),
                onPressed: onMinimize,
                icon: const PhIcon('caret-down', color: Colors.white),
              )
            : (Navigator.maybeOf(context)?.canPop() == true
                  ? BackButton(
                      color: Colors.white,
                      style: IconButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      onPressed: onEnd,
                    )
                  : null),
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        iconTheme: const IconThemeData(color: Colors.white),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            // A service/permission error may be long, especially with large text.
            // Keep it fully scrollable without pushing End call off the screen.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.3),
              child: SingleChildScrollView(
                key: const ValueKey('call-status-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 8, height: 8, decoration: BoxDecoration(color: _dot(), shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                t_(status),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
                              ),
                            ),
                          ),
                        ]),
                      ),
                      if (tiles.length > 1)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const PhIcon('users-three', size: 14, color: Colors.white70),
                            const SizedBox(width: 6),
                            Text(tf_('{n} on the call', {'n': tiles.length}), style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                      if (elapsed.inSeconds > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Semantics(
                            label: t_('Call duration'),
                            child: Text(_clock(elapsed), style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  if (tiles.isEmpty)
                    Center(
                      child: Container(
                        width: 132,
                        height: 132,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                        child: const PhIcon(
                          'user-fill',
                          size: 72,
                          color: Colors.white54,
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, box) {
                        final cols = tiles.length > 1 ? 2 : 1;
                        final rows = (tiles.length / cols).ceil();
                        return GridView.count(
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: cols,
                          childAspectRatio:
                              (box.maxWidth / cols) / (box.maxHeight / rows),
                          children: tiles,
                        );
                      },
                    ),
                  if (selfPreview != null)
                    Positioned(
                      right: 14,
                      top: 14,
                      child: Semantics(
                        label: t_('Your camera preview'),
                        child: Container(
                          height: 128,
                          width: 96,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.5),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(children: [
                            Positioned.fill(child: selfPreview!),
                            Positioned(
                              left: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(t_('You'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 18),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(40),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceEvenly,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          backgroundColor: muted ? Colors.white : Colors.white.withValues(alpha: 0.18),
                          foregroundColor: muted ? Colors.black : Colors.white,
                          disabledForegroundColor: Colors.white54,
                          minimumSize: const Size(52, 52),
                        ),
                        tooltip: t_(
                          muted ? 'Unmute microphone' : 'Mute microphone',
                        ),
                        onPressed: failed || controlsBusy ? null : onMute,
                        icon: PhIcon(muted ? Ph.mic_off : Ph.mic),
                      ),
                      if (video)
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.18,
                            ),
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white54,
                            minimumSize: const Size(52, 52),
                          ),
                          tooltip: t_(
                            camOn ? 'Turn camera off' : 'Turn camera on',
                          ),
                          onPressed: failed || controlsBusy ? null : onCamera,
                          icon: PhIcon(camOn ? Ph.videocam : Ph.videocam_off),
                        ),
                      if (onSpeaker != null)
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: speakerOn ? Colors.white : Colors.white.withValues(alpha: 0.18),
                            foregroundColor: speakerOn ? Colors.black : Colors.white,
                            disabledForegroundColor: Colors.white54,
                            minimumSize: const Size(52, 52),
                          ),
                          tooltip: t_(speakerOn ? 'Use earpiece' : 'Use speaker'),
                          onPressed: failed || controlsBusy ? null : onSpeaker,
                          icon: PhIcon(speakerOn ? 'speaker-high' : 'speaker-slash'),
                        ),
                      if (video && canFlip && onFlipCamera != null)
                        IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white.withValues(alpha: 0.18),
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white54,
                            minimumSize: const Size(52, 52),
                          ),
                          tooltip: t_('Switch camera'),
                          onPressed: failed || controlsBusy ? null : onFlipCamera,
                          icon: const PhIcon('arrows-clockwise'),
                        ),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFE0243B),
                          minimumSize: const Size(56, 56),
                        ),
                        tooltip: t_('End call'),
                        onPressed: onEnd,
                        icon: const PhIcon('phone-x-fill', color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'fade_in_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'ph.dart';
import 'ui.dart' show t_;

typedef PhotoProvider = ImageProvider Function(String url);

/// One media treatment for feed, post detail and the full-screen viewer.
/// HTTP headers stay on every full-screen request, including retries.
class PhotoGallery extends StatefulWidget {
  const PhotoGallery({super.key, required this.urls, this.headers, this.provider, this.initialIndex = 0, this.fullscreen = false});
  final List<String> urls;
  final Map<String, String>? headers;
  final PhotoProvider? provider;
  final int initialIndex;
  final bool fullscreen;
  @override
  State<PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<PhotoGallery> {
  late PageController pages;
  late List<String> _urls;
  late int index;

  @override
  void initState() {
    super.initState();
    index = widget.urls.isEmpty ? 0 : widget.initialIndex.clamp(0, widget.urls.length - 1);
    _urls = List.of(widget.urls);
    pages = PageController(initialPage: index, keepPage: false);
  }

  @override
  void didUpdateWidget(covariant PhotoGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (listEquals(_urls, widget.urls)) return;
    // A refreshed post can remove or reorder photos without changing its id.
    // Follow the photo the person was reading, otherwise use the closest
    // surviving position. Never leave a counter outside the new album.
    final current = index >= 0 && index < _urls.length ? _urls[index] : null;
    final retained = current == null ? -1 : widget.urls.indexOf(current);
    index = widget.urls.isEmpty ? 0 : retained >= 0 ? retained : index.clamp(0, widget.urls.length - 1);
    _urls = List.of(widget.urls);
    final retired = pages;
    pages = PageController(initialPage: index, keepPage: false);
    // The outgoing PageView detaches during this frame's rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) => retired.dispose());
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  bool _opening = false;
  Future<void> open() async {
    if (!mounted || _opening || widget.fullscreen || widget.urls.isEmpty ||
        ModalRoute.of(context)?.isCurrent != true) { return; }
    _opening = true;
    // Full-screen reading owns a stable album snapshot, not a mutable feed list.
    final urls = List<String>.unmodifiable(widget.urls);
    final initial = index.clamp(0, urls.length - 1);
    final headers = widget.headers == null ? null : Map<String, String>.unmodifiable(widget.headers!);
    final provider = widget.provider;
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PhotoViewer(urls: urls, headers: headers, provider: provider, initialIndex: initial),
      ));
    } finally { _opening = false; }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.urls.isEmpty) return const SizedBox();
    return Stack(fit: StackFit.expand, children: [
      PageView.builder(
        key: ObjectKey(pages),
        controller: pages,
        itemCount: widget.urls.length,
        onPageChanged: (value) => setState(() => index = value),
        itemBuilder: (_, i) {
          final photo = _Photo(key: ValueKey(widget.urls[i]), url: widget.urls[i], headers: widget.headers, provider: widget.provider, contain: widget.fullscreen);
          return Semantics(
            label: '${t_('Photo')} ${i + 1} / ${widget.urls.length}',
            button: !widget.fullscreen,
            hint: widget.fullscreen ? null : t_('Open full screen'),
            child: widget.fullscreen
              ? InteractiveViewer(minScale: 1, maxScale: 4, child: Center(child: photo))
              : GestureDetector(onTap: open, child: photo),
          );
        },
      ),
      if (widget.urls.length > 1) Positioned(
        top: 12, right: 12,
        child: IgnorePointer(child: Semantics(liveRegion: true, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(12)),
          child: Text('${index + 1} / ${widget.urls.length}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ))),
      ),
    ]);
  }
}

class PhotoViewer extends StatelessWidget {
  const PhotoViewer({super.key, required this.urls, this.headers, this.provider, this.initialIndex = 0});
  final List<String> urls;
  final Map<String, String>? headers;
  final PhotoProvider? provider;
  final int initialIndex;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, leading: IconButton(tooltip: MaterialLocalizations.of(context).closeButtonTooltip, onPressed: () => Navigator.of(context).maybePop(), icon: const PhIcon('x', color: Colors.white)), title: Text(t_('Photos'), style: const TextStyle(color: Colors.white))),
    body: SafeArea(top: false, child: PhotoGallery(urls: urls, headers: headers, provider: provider, initialIndex: initialIndex, fullscreen: true)),
  );
}

class _Photo extends StatefulWidget {
  const _Photo({super.key, required this.url, this.headers, this.provider, required this.contain});
  final String url;
  final Map<String, String>? headers;
  final PhotoProvider? provider;
  final bool contain;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  int attempt = 0;
  // Inline feed photos decode at screen width, not source resolution: phone
  // photos are 3000+ px wide and full decodes make scrolling janky and memory heavy.
  // The fullscreen viewer keeps the original so pinch-zoom stays sharp.
  ImageProvider get image {
    final custom = widget.provider?.call(widget.url);
    if (custom != null) return custom;
    final net = NetworkImage(widget.url, headers: widget.headers);
    return widget.contain ? net : ResizeImage(net, width: 1080, policy: ResizeImagePolicy.fit);
  }
  Future<void> retry() async {
    await image.evict();
    if (mounted) setState(() => attempt++);
  }
  @override
  Widget build(BuildContext context) => Image(
    key: ValueKey(attempt), image: image,
    width: double.infinity, height: widget.contain ? null : double.infinity,
    fit: widget.contain ? BoxFit.contain : BoxFit.cover,
    frameBuilder: mediaFadeInBuilder(const ColoredBox(color: Color(0xFF171A20), child: SizedBox.expand())),
    loadingBuilder: (_, child, progress) => progress == null ? child : const ColoredBox(color: Color(0xFF171A20), child: Center(child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2))),
    errorBuilder: (_, error, stack) => ColoredBox(color: const Color(0xFF171A20), child: Center(child: SingleChildScrollView(child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const PhIcon('image', color: Colors.white70, size: 28),
        const SizedBox(height: 10),
        Text(t_('Photo could not load'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
        const SizedBox(height: 8),
        TextButton(onPressed: retry, child: Text(t_('Try again'), style: const TextStyle(color: Colors.white, decoration: TextDecoration.underline))),
      ]),
    )))),
  );
}

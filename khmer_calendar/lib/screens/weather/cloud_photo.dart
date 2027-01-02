import 'package:flutter/material.dart';

import '../../weather.dart';
import '../../widgets/skeleton.dart';

class CloudPhoto extends StatefulWidget {
  const CloudPhoto({super.key, required this.city, this.small = false, this.cacheWidth});
  final City city;
  final bool small;
  final int? cacheWidth;

  @override
  State<CloudPhoto> createState() => _CloudPhotoState();
}

class _CloudPhotoState extends State<CloudPhoto> {
  late Future<String?> photoUrl;
  String? _cached;
  var useFull = false;

  @override
  void initState() {
    super.initState();
    _cached = cachedCityPhotoUrl(widget.city);
    photoUrl = _cached != null ? Future<String?>.value(_cached) : cityPhotoUrl(widget.city);
  }

  @override
  void didUpdateWidget(CloudPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.city.id != widget.city.id) {
      useFull = false;
      _cached = cachedCityPhotoUrl(widget.city);
      photoUrl = _cached != null ? Future<String?>.value(_cached) : cityPhotoUrl(widget.city);
    }
  }

  Widget placeholder() => const Skeleton(
        child: ColoredBox(color: Color(0xFF4A4A52), child: SizedBox.expand()),
      );

  Widget _image(String url) {
    final thumb = widget.small && !useFull;
    return Image.network(
      thumb ? photoThumbUrl(url) : url,
      key: ValueKey('${widget.city.id}-$thumb'),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: widget.small ? 200 : (widget.cacheWidth ?? 800),
      frameBuilder: (context, child, frame, sync) {
        if (sync) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: const Duration(milliseconds: 250),
          child: child,
        );
      },
      errorBuilder: (_, _, _) {
        if (thumb) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => useFull = true);
          });
        }
        return const SizedBox.shrink();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready = _cached;
    if (ready != null && ready.isNotEmpty) {
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF4A4A52)),
          _image(ready),
        ],
      );
    }
    return FutureBuilder<String?>(
      future: photoUrl,
      builder: (context, snap) {
        final url = snap.data;
        if (url == null || url.isEmpty) return placeholder();
        return Stack(
          fit: StackFit.expand,
          children: [
            placeholder(),
            _image(url),
          ],
        );
      },
    );
  }
}

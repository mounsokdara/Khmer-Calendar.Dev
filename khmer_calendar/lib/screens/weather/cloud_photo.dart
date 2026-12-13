import 'package:flutter/material.dart';

import '../../weather.dart';

/// City photo. Set [small] for list previews: it loads a small thumbnail.
class CloudPhoto extends StatefulWidget {
  const CloudPhoto({super.key, required this.city, this.small = false});
  final City city;
  final bool small;

  @override
  State<CloudPhoto> createState() => _CloudPhotoState();
}

class _CloudPhotoState extends State<CloudPhoto> {
  late Future<String?> photoUrl;
  var useFull = false;

  @override
  void initState() {
    super.initState();
    photoUrl = cityPhotoUrl(widget.city);
  }

  @override
  void didUpdateWidget(CloudPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.city.id != widget.city.id) {
      useFull = false;
      photoUrl = cityPhotoUrl(widget.city);
    }
  }

  Widget placeholder() => Container(
        color: const Color(0xFF38618D),
        alignment: Alignment.center,
        child: Icon(Icons.location_city, color: Colors.white54, size: widget.small ? 24 : 48),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: photoUrl,
      builder: (context, snap) {
        final url = snap.data;
        if (url == null || url.isEmpty) return placeholder();
        final thumb = widget.small && !useFull;
        return Stack(
          fit: StackFit.expand,
          children: [
            placeholder(),
            Image.network(
              thumb ? photoThumbUrl(url) : url,
              key: ValueKey(thumb),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: widget.small ? 200 : null,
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
            ),
          ],
        );
      },
    );
  }
}

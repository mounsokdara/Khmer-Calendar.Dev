import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> preloadAssets(BuildContext context) async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    if (!context.mounted) return;
    await Future.wait(manifest.listAssets().map((asset) {
      final image = asset.endsWith('.png') || asset.endsWith('.jpg') || asset.endsWith('.webp');
      return image
          ? precacheImage(AssetImage(asset), context, onError: (_, _) {})
          : rootBundle.load(asset).then<void>((_) {}, onError: (_) {});
    }));
  } catch (_) {}
}

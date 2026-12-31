import 'package:flutter/material.dart';
import 'package:mmobile/Helpers/ad_inventory.dart';
import 'package:mmobile/Widgets/Shared/md3_ui.dart';

/// Opaque provider surface. Attribution and every ad asset are rendered inside
/// the registered platform NativeAdView, rather than a clipped Flutter wrapper.
class MdNativeAdSurface extends StatelessWidget {
  const MdNativeAdSurface({
    super.key,
    required this.resource,
    this.providerViewHeight,
    this.margin = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  });

  static const minimumProviderHeight = 160.0;
  final NativeAdResource resource;
  final double? providerViewHeight;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final height = (providerViewHeight ?? minimumProviderHeight).clamp(
      minimumProviderHeight,
      double.infinity,
    );
    return Padding(
      key: const Key('md-native-ad-margin'),
      padding: margin,
      child: Semantics(
        container: true,
        label: 'Sponsored advertisement',
        explicitChildNodes: true,
        child: Container(
          key: const Key('md-native-ad-card'),
          decoration: BoxDecoration(
            color: Md3Colors.surfaceMuted,
            borderRadius: BorderRadius.circular(Md3Radius.card),
            border: Border.all(color: Md3Colors.border),
            boxShadow: Md3Shadows.contentCard,
          ),
          child: SizedBox(
            key: const Key('md-native-ad-provider-view'),
            height: height,
            child: resource.buildView(),
          ),
        ),
      ),
    );
  }
}

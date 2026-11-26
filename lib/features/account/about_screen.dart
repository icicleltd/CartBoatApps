import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:cartboat/core/router/routes.dart';
import 'package:cartboat/core/theme/app_icons.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/cartboat_logo.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pressable.dart';

/// About screen: logo, tagline, legal links and version.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 64,
        leading: Center(
          child: CircleIconButton(
            tooltip: context.tr('f.back'),
            icon: PhosphorIconsBold.arrowLeft,
            size: 40,
            iconSize: 18,
            onTap: () => context.popOrHome(),
          ),
        ),
        title: Text(context.tr('f.about_cartboat')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 8, Gap.page, 40),
        children: [
          Container(
            height: 220,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: kTealBannerColors,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CartBoatWordmark(fontSize: 30, onDark: true),
                const SizedBox(height: 6),
                Text(
                  context.tr('f.every_shop_one_cart'),
                  style: context.text.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: kBannerSecondaryAlpha),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(context.tr('f.cartboat_brings_independent_shops_together_i'), style: context.text.bodyLarge),
          const SizedBox(height: 26),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              Pressable(
                minTapTarget: kMinTapTarget,
                onTap: () => context.push(Paths.legalPage('terms')),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(context.tr('legal.terms'), style: context.text.labelLarge?.copyWith(color: p.primary)),
                ),
              ),
              Pressable(
                minTapTarget: kMinTapTarget,
                onTap: () => context.push(Paths.legalPage('privacy')),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(context.tr('legal.privacy'), style: context.text.labelLarge?.copyWith(color: p.primary)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Center(child: Text(context.tr('f.version_1_0_0'), style: context.text.bodySmall)),
        ].animate(interval: 40.ms).fadeIn(duration: 320.ms).slideY(begin: 0.05, curve: Motion.emphasized),
      ),
    );
  }
}

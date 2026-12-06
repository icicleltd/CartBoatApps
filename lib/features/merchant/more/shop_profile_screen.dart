import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/models/merchant_reports.dart';
import '../../../data/repositories/merchant_reports_repository.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/image_upload_button.dart';
import '../../../shared/widgets/toast.dart';
import '../../../state/auth_controller.dart';
import '../../../state/merchant_more_providers.dart';
import '../../../state/merchant_providers.dart';
import 'banner_manager.dart';
import 'more_widgets.dart';

/// The text people see on the shop page: name, bio, address and social links.
class ShopProfileScreen extends ConsumerWidget {
  const ShopProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(shopProfileProvider);
    final user = ref.watch(currentUserProvider);
    final shop = ref.watch(myShopProvider).value;
    return Scaffold(
      appBar: moreAppBar(context, context.tr('m.more.shopProfile')),
      body: profile.when(
        loading: () => ListView(
          padding: const EdgeInsets.all(Gap.page),
          children: const [MoreSkeleton(rows: 4, height: 80)],
        ),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(shopProfileProvider)),
        data: (data) => ShopProfileForm(
          profile: data,
          logo: shop?.shop.image ?? user?.shopLogo,
        ),
      ),
    );
  }
}

/// Platform → label key.
const _platformKeys = {
  'facebook': 'm.more.sp.facebook',
  'instagram': 'm.more.sp.instagram',
  'whatsapp': 'm.more.sp.whatsapp',
  'tiktok': 'm.more.sp.tiktok',
  'youtube': 'm.more.sp.youtube',
  'website': 'm.more.sp.website',
};

class ShopProfileForm extends ConsumerStatefulWidget {
  const ShopProfileForm({super.key, required this.profile, this.logo});

  final ShopProfile profile;
  final String? logo;

  @override
  ConsumerState<ShopProfileForm> createState() => _ShopProfileFormState();
}

class _ShopProfileFormState extends ConsumerState<ShopProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.name);
  late final _description = TextEditingController(text: widget.profile.description);
  late final _address = TextEditingController(text: widget.profile.address);
  late final Map<String, TextEditingController> _socials = {
    for (final k in ShopProfile.editablePlatforms) k: TextEditingController(text: widget.profile.socials[k] ?? ''),
  };
  late String? _logo = widget.logo;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _address.dispose();
    for (final c in _socials.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      // links of platforms this form does not edit stay as they are
      final socials = {
        for (final e in widget.profile.socials.entries)
          if (!_socials.containsKey(e.key)) e.key: e.value,
        for (final e in _socials.entries) e.key: e.value.text,
      };
      await ref
          .read(merchantReportsRepositoryProvider)
          .updateProfile(
            name: _name.text,
            description: _description.text,
            address: _address.text,
            socials: socials,
            image: _logo != widget.logo ? _logo : null,
          );
      if (!mounted) return;
      ref.invalidate(shopProfileProvider);
      ref.invalidate(myShopProvider);
      await ref.read(authControllerProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.success(context, context.tr('m.more.sp.saved'));
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppToast.error(context, e);
    }
  }

  String? _link(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return null;
    final uri = Uri.tryParse(t);
    return uri != null && uri.scheme == 'https' && uri.host.contains('.') ? null : context.tr('m.more.sp.linkBad');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Form(
      key: _form,
      child: ListView(
        padding: EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, moreBottomPad(context)),
        children: [
          Text(context.tr('m.more.sp.logo'), style: context.text.titleSmall),
          const SizedBox(height: 6),
          PhotoStrip(
            urls: [?_logo],
            max: 1,
            folder: 'shops',
            onChanged: (urls) => setState(() => _logo = urls.isEmpty ? null : urls.last),
          ),
          const SizedBox(height: 4),
          Text(context.tr('m.more.sp.logoHint'), style: context.text.bodySmall),
          const SizedBox(height: 20),
          const BannerManager(),
          const SizedBox(height: 20),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: context.tr('m.more.sp.name')),
            validator: (v) {
              final n = (v ?? '').trim().length;
              return n < 3 || n > 100 ? context.tr('m.more.sp.nameBad') : null;
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _description,
            maxLines: 4,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: context.tr('m.more.sp.description'), alignLabelWithHint: true),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _address,
            maxLines: 2,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: context.tr('m.more.sp.address')),
            validator: (v) => (v ?? '').trim().length < 5 ? context.tr('m.more.sp.addressBad') : null,
          ),
          const SizedBox(height: 14),
          InputDecorator(
            decoration: InputDecoration(
              labelText: context.tr('m.more.sp.phone'),
              helperText: context.tr('m.more.sp.phoneHint'),
              helperMaxLines: 2,
            ),
            child: Text(
              widget.profile.contactPhone ?? context.tr('m.more.sp.noPhone'),
              style: context.text.bodyLarge?.copyWith(color: p.muted),
            ),
          ),
          MoreSectionTitle(context.tr('m.more.sp.links')),
          for (final k in ShopProfile.editablePlatforms) ...[
            TextFormField(
              controller: _socials[k],
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: context.tr(_platformKeys[k]!)),
              validator: _link,
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 8),
          PrimaryButton(label: context.tr('m.more.sp.save'), loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}

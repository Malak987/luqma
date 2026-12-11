import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/utils/untrusted_resource.dart';
import '../../../../core/widgets/app_network_image.dart';
import '../../domain/entities/store.dart';
import '../utils/store_location.dart';
import '../widgets/store_card.dart';

class StoreInfoPage extends StatelessWidget {
  const StoreInfoPage({required this.store, super.key});
  final Store store;

  Future<void> _open(BuildContext context, Uri uri, String failureMessage) async {
    final allowed = uri.scheme == 'tel'
        ? UntrustedResource.dialUri(uri.path) != null
        : uri.scheme == 'https' &&
            uri.host == 'www.google.com' &&
            uri.userInfo.isEmpty;
    if (!allowed) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(failureMessage),
        ));
      }
      return;
    }
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The platform may lack a handler for the selected action.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(failureMessage),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final copy = l.catalog;
    final arabic = l.locale.languageCode == 'ar';
    final name = arabic ? store.nameAr : store.nameEn;
    final description = arabic ? store.descriptionAr : store.descriptionEn;
    final map = StoreLocation.googleMapsUri(latitude: store.latitude,
        longitude: store.longitude, address: store.address);
    final phone = store.phoneNumber?.trim();
    final rating = store.averageRating;
    final count = store.ratingsCount;
    final rows = <(IconData, String, String, VoidCallback?)>[
      (Icons.star_rounded, arabic ? 'التقييم' : 'Rating',
        rating != null && rating >= 0 && rating <= 5 && count != null && count > 0
            ? copy.number(double.parse(rating.toStringAsFixed(1))) : copy.noRatingsYet, null),
      if (store.isOpenNow != null)
        (Icons.storefront, copy.openStatusLabel, store.isOpenNow! ? copy.open : copy.closed, null),
      if (copy.openingWindow(store.openTime, store.closeTime) case final hours?)
        (Icons.access_time, copy.openingHours, hours, null),
      if (map != null)
        (Icons.location_on_outlined, copy.openLocation, store.address ?? copy.openLocation,
          () => _open(context, map, copy.locationOpenFailed)),
      if (store.deliveryTimeMinutes case final minutes? when minutes > 0)
        (Icons.timer_outlined, arabic ? 'وقت التوصيل' : 'Delivery time', copy.deliveryMinutes(minutes), null),
      if (store.deliveryFee case final fee? when fee >= 0)
        (Icons.delivery_dining, l.cart.deliveryShipping, copy.deliveryFee(fee), null),
      if (phone != null && phone.isNotEmpty)
        (Icons.call_outlined, copy.phone, phone, () {
          final tel = UntrustedResource.dialUri(phone);
          if (tel == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(copy.phoneOpenFailed)),
            );
            return;
          }
          _open(context, tel, copy.phoneOpenFailed);
        }),
    ];
    return Scaffold(appBar: AppBar(title: Text(arabic ? 'معلومات المتجر' : 'Store information')),
      body: SafeArea(child: RefreshIndicator(
        onRefresh: () async {},
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
        ListTile(contentPadding: EdgeInsets.zero, title: Text(name),
          subtitle: description == null ? null : Text(description),
          leading: ClipRRect(borderRadius: BorderRadius.circular(12),
            child: SizedBox.square(dimension: 52, child: AppNetworkImage(url: store.iconUrl,
              fit: BoxFit.contain, placeholder: const StoreArtworkPlaceholder())))),
        for (final row in rows) ...[
          const Divider(height: 1),
          ListTile(contentPadding: EdgeInsets.zero, leading: Icon(row.$1),
            title: Text(row.$2), subtitle: Text(row.$3), onTap: row.$4),
        ],
      ]),
      )),
    );
  }
}

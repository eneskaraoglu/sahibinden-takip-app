import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/money.dart';
import '../data/models.dart';
import '../data/services.dart';

final _dateTime = DateFormat('d MMM yyyy HH:mm', 'tr');
final _dateOnly = DateFormat('d MMM yyyy', 'tr');
final _dayMonth = DateFormat('d MMM', 'tr');

String formatDateTime(DateTime d) => _dateTime.format(d);
String formatDate(DateTime d) => _dateOnly.format(d);

/// Dar yerler için: içinde bulunulan yılda yıl yazılmaz ("2 Oca").
String formatShortDate(DateTime d) =>
    d.year == DateTime.now().year ? _dayMonth.format(d) : _dateOnly.format(d);

/// İlanın ne olduğunu anlatan kısa satırlar. Araçta ilk satır marka ve model,
/// ikinci satır yıl ve km'dir; araç değilse (ya da ilan yalnızca arama
/// listesinden kaydedildiyse) eldeki özet tek satır olarak döner.
///
/// Emlakta ilk satır ilanın türü ("Satılık Daire"), ikinci satır oda sayısı,
/// m², bina yaşı ve kattır.
List<String> describeListing(Listing listing) {
  if (listing.isRealEstate) {
    final size = listing.squareMeters;
    final age = listing.attributes['Bina Yaşı'];
    final floor = listing.attributes['Bulunduğu Kat'];
    final second = [
      ?listing.rooms,
      if (size != null) '$size m²',
      if (age != null) 'bina yaşı $age',
      if (floor != null) int.tryParse(floor) == null ? floor : '$floor. kat',
    ].join(' · ');
    final lines = [?listing.propertyType, if (second.isNotEmpty) second];
    return lines.isEmpty ? [?listing.summary] : lines;
  }
  final name = listing.vehicleName;
  if (name == null) return [?listing.summary];
  final year = listing.attributes['Yıl'];
  final km = listing.attributes['KM'];
  final second = [?year, if (km != null) '$km km'].join(' · ');
  return [name, if (second.isNotEmpty) second];
}

/// Fiyat düşüşü alıcı için iyi haberdir: düşüş yeşil, artış kırmızı gösterilir.
Color priceChangeColor(BuildContext context, int oldValue, int newValue) {
  if (newValue == oldValue) return Theme.of(context).colorScheme.onSurfaceVariant;
  return newValue < oldValue ? Colors.green.shade700 : Theme.of(context).colorScheme.error;
}

/// Yerelde indirilmiş resmi gösterir; yoksa ağ adresine, o da yoksa simgeye düşer.
class StoredImage extends StatelessWidget {
  const StoredImage({
    super.key,
    this.localPath,
    this.networkUrl,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final String? localPath;
  final String? networkUrl;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.image_not_supported_outlined, color: Theme.of(context).colorScheme.outline),
      ),
    );
    if (localPath != null) {
      return Image.file(
        Services.instance.storage.file(localPath!),
        fit: fit,
        cacheWidth: cacheWidth,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    if (networkUrl != null) {
      return Image.network(
        networkUrl!,
        fit: fit,
        cacheWidth: cacheWidth,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    return placeholder;
  }
}

class RemovedChip extends StatelessWidget {
  const RemovedChip({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(6)),
      child: Text(
        'Kaldırıldı',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onErrorContainer),
      ),
    );
  }
}

/// Bilinen en eski fiyata göre değişim rozeti; değişim yoksa hiçbir şey göstermez.
class PriceDelta extends StatelessWidget {
  const PriceDelta({super.key, required this.listing, this.style});

  final Listing listing;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final first = listing.startPrice;
    final now = listing.price;
    if (first == null || now == null || first == now) return const SizedBox.shrink();
    final color = priceChangeColor(context, first, now);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(now < first ? Icons.arrow_downward : Icons.arrow_upward, size: 14, color: color),
        Text(
          formatPercentChange(first, now).substring(1),
          style: (style ?? Theme.of(context).textTheme.labelMedium)?.copyWith(color: color),
        ),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text(title, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

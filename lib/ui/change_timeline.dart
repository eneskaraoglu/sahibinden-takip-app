import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/money.dart';
import '../data/models.dart';
import '../parse/parsed.dart';
import 'widgets.dart';

/// Değişiklikleri kaydedildikleri ana göre gruplayıp yeni olandan eskiye listeler.
class ChangeTimeline extends StatelessWidget {
  const ChangeTimeline({super.key, required this.changes});

  final List<ChangeRecord> changes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final children = <Widget>[];
    DateTime? group;
    for (final c in changes) {
      if (group != c.at) {
        group = c.at;
        children.add(
          Padding(
            padding: EdgeInsets.fromLTRB(16, children.isEmpty ? 0 : 12, 16, 2),
            child: Text(
              formatDateTime(c.at),
              style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        );
      }
      children.add(_ChangeTile(change: c));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}

class _ChangeTile extends StatelessWidget {
  const _ChangeTile({required this.change});

  final ChangeRecord change;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = change;
    IconData icon = Icons.edit_outlined;
    Color color = scheme.onSurfaceVariant;
    String title;
    String? detail;
    VoidCallback? onTap;

    switch (c.field) {
      case ChangeField.price:
        final before = decodePrice(c.oldValue);
        final after = decodePrice(c.newValue);
        if (before != null && after != null) {
          icon = after.amount < before.amount ? Icons.trending_down : Icons.trending_up;
          color = priceChangeColor(context, before.amount, after.amount);
          title = '${formatPrice(before.amount, before.currency)} → '
              '${formatPrice(after.amount, after.currency)}';
          final diff = after.amount - before.amount;
          if (before.currency == after.currency) {
            detail = 'Fiyat ${diff < 0 ? 'düştü' : 'arttı'}: '
                '${formatPrice(diff.abs(), after.currency)} '
                '(${formatPercentChange(before.amount, after.amount)})';
          } else {
            detail = 'Fiyat ve para birimi değişti';
          }
        } else {
          title = 'Fiyat değişti';
        }
      case ChangeField.title:
        icon = Icons.title;
        title = 'Başlık değişti';
        detail = '${c.oldValue} → ${c.newValue}';
      case ChangeField.location:
        icon = Icons.place_outlined;
        title = 'Konum değişti';
        detail = '${c.oldValue} → ${c.newValue}';
      case ChangeField.description:
        icon = Icons.notes;
        title = 'Açıklama değişti';
        detail = 'Önceki ve yeni metni görmek için dokun';
        onTap = () => _showTextDiff(context, c);
      case ChangeField.photos:
        icon = Icons.photo_library_outlined;
        final added = _count(c.newValue);
        final removed = _count(c.oldValue);
        title = 'Fotoğraflar değişti';
        detail = [
          if (added > 0) '$added fotoğraf eklendi',
          if (removed > 0) '$removed fotoğraf çıkarıldı',
        ].join(', ');
      case ChangeField.status:
        if (c.newValue == ListingStatus.removed) {
          icon = Icons.remove_circle_outline;
          color = scheme.error;
          title = 'İlan yayından kalktı';
        } else {
          icon = Icons.replay_circle_filled_outlined;
          title = 'İlan yeniden yayında';
        }
      default:
        if (c.isAttribute) {
          icon = Icons.tune;
          if (c.oldValue == null) {
            title = '${c.attributeName} eklendi';
            detail = c.newValue;
          } else if (c.newValue == null) {
            title = '${c.attributeName} kaldırıldı';
            detail = 'Önceki değer: ${c.oldValue}';
          } else if (AttributeGroup.isGrouped(c.attributeName)) {
            // Liste halindeki bölümlerde tüm listeyi değil, farkı göster.
            final before = AttributeGroup.items(c.oldValue).toSet();
            final after = AttributeGroup.items(c.newValue).toSet();
            final added = after.difference(before);
            final removed = before.difference(after);
            title = '${c.attributeName} değişti';
            detail = [
              if (added.isNotEmpty) 'Eklendi: ${added.join(', ')}',
              if (removed.isNotEmpty) 'Çıkarıldı: ${removed.join(', ')}',
            ].join('\n');
          } else {
            title = '${c.attributeName} değişti';
            detail = '${c.oldValue} → ${c.newValue}';
          }
        } else {
          title = '${c.field} değişti';
          detail = '${c.oldValue} → ${c.newValue}';
        }
    }

    return ListTile(
      dense: true,
      leading: Icon(icon, color: color),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: detail == null || detail.isEmpty ? null : Text(detail),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  int _count(String? jsonList) {
    if (jsonList == null) return 0;
    final decoded = jsonDecode(jsonList);
    return decoded is List ? decoded.length : 0;
  }

  void _showTextDiff(BuildContext context, ChangeRecord c) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        Widget block(String label, String? text) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                SelectableText(text ?? '—'),
                const SizedBox(height: 20),
              ],
            );
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          builder: (context, scroll) => ListView(
            controller: scroll,
            padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              Text('Açıklama · ${formatDateTime(c.at)}', style: theme.textTheme.titleMedium),
              const SizedBox(height: 16),
              block('Yeni', c.newValue),
              block('Önceki', c.oldValue),
            ],
          ),
        );
      },
    );
  }
}

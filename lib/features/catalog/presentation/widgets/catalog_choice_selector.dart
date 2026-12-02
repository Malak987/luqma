import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_network_image.dart';

/// Presentation-only choice configuration; no API parsing or business policy.
class CatalogChoice {
  const CatalogChoice({required this.id, required this.label, this.imageUrl});
  final String id;
  final String label;
  final String? imageUrl;
}

class CatalogChoiceSelector extends StatelessWidget {
  const CatalogChoiceSelector(
      {required this.choices,
      required this.allLabel,
      required this.selectedId,
      required this.onSelected,
      super.key});
  final List<CatalogChoice> choices;
  final String allLabel;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return SizedBox(
      height: math.max(84.0, 68 + 18 * scale),
      child: ListView.separated(
        key: const PageStorageKey('catalog_choices'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        itemCount: choices.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.xs),
        itemBuilder: (context, index) {
          final choice = index == 0 ? null : choices[index - 1];
          final selected = choice == null
              ? selectedId == null
              : choice.id.toLowerCase() == selectedId?.toLowerCase();
          final label = choice?.label ?? allLabel;
          final ring = selected ? colors.primary : Colors.transparent;
          return Semantics(
            key: ValueKey(choice == null ? 'catalog_choice_all' : 'catalog_choice_${choice.id}'),
            button: true, selected: selected, label: label,
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => onSelected(choice?.id),
              child: SizedBox(width: 72, child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 54, height: 54, padding: EdgeInsets.all(selected ? 2 : 0),
                    decoration: BoxDecoration(shape: BoxShape.circle,
                        color: colors.surface, border: Border.all(color: ring, width: selected ? 2 : 1)),
                    child: ClipOval(child: ColoredBox(color: colors.iconSurface,
                      child: choice == null
                          ? Icon(Icons.grid_view_rounded, color: colors.link)
                          : AppNetworkImage(url: choice.imageUrl, fit: BoxFit.cover,
                              placeholder: Icon(Icons.restaurant_menu_rounded, color: colors.link)))),
                  ),
                  const SizedBox(height: 4),
                  Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: selected ? colors.link : colors.bodyText,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
                ],
              )),
            ),
          );
        },
      ),
    );
  }
}

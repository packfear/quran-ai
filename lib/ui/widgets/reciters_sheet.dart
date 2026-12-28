import 'package:flutter/material.dart';
import 'package:quran_ai/core/theme/app_theme.dart';
import 'package:quran_ai/state/app_state.dart';

void showRecitersBottomSheet(BuildContext context, AppState state) {
  final reciters = state.availableReciters;
  showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'اختر القارئ المفضل (${state.riwayah.label})',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          ...reciters.map((r) {
            final selected = r.id == state.selectedReciterId;
            return ListTile(
              leading: Icon(
                selected ? Icons.check_circle_rounded : Icons.headphones,
                color: selected ? AppColors.mint : AppColors.gold,
              ),
              title: Text(
                r.nameAr,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${r.nameEn} • ${r.style}',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              onTap: () {
                state.setReciter(r.id);
                Navigator.pop(ctx);
              },
            );
          }),
        ],
      );
    },
  );
}

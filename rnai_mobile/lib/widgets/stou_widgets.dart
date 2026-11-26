// lib/widgets/stou_widgets.dart
// ชิ้นส่วน UI ที่ใช้ร่วมกันทุกหน้า (โทนเขียว–ทอง มสธ.)
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// ป้ายประเภทงาน: วิทยานิพนธ์ = เขียว, IS = ทอง, ดุษฎีนิพนธ์ = เขียวเข้ม
class WorkTypeBadge extends StatelessWidget {
  final String workType;
  final bool short;
  const WorkTypeBadge({super.key, required this.workType, this.short = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    late final String label;
    late final Color bg;
    late final Color fg;
    switch (workType.toLowerCase()) {
      case 'institutional':
        label = short ? 'สถาบัน' : 'งานวิจัยสถาบัน';
        bg = isDark ? const Color(0xFF2D201A) : const Color(0xFFFDF2EC);
        fg = isDark ? const Color(0xFFE07A5F) : const Color(0xFFC2674A);
        break;
      case 'is':
        label = short ? 'IS' : 'IS · แผน ข';
        bg = isDark ? const Color(0xFF3A3115) : AppColors.tint;
        fg = isDark ? AppColors.goldDark : const Color(0xFF7A5A0C);
        break;
      case 'dissertation':
        label = short ? 'ป.เอก' : 'ดุษฎีนิพนธ์';
        bg = isDark ? const Color(0xFF0F3A24) : AppColors.green800;
        fg = isDark ? AppColors.primaryDark : Colors.white;
        break;
      default:
        label = short ? 'วพ.' : 'วิทยานิพนธ์ · แผน ก';
        bg = isDark ? const Color(0xFF16291E) : AppColors.greenTint;
        fg = isDark ? AppColors.primaryDark : AppColors.green700;
    }
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: short ? 5 : 8,
        vertical: short ? 2 : 3,
      ),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: short ? 11 : 12,
          fontWeight: FontWeight.w700,
          color: fg,
          height: 1.25,
        ),
      ),
    );
  }
}

/// แถบสรุปจำนวนผลลัพธ์ + ปุ่มด้านขวา
class ResultBar extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const ResultBar({super.key, required this.text, this.trailing});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(color: AppColors.goldBright, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// ช่องค้นหาแบบมน พร้อมปุ่มล้าง
class StouSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  const StouSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 15.5),
      decoration: InputDecoration(
        hintText: hint,
        hintMaxLines: 1,
        prefixIcon: const Icon(Icons.search_rounded, size: 22),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: onClear),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: AppColors.goldBright, width: 2),
        ),
      ),
      onChanged: onChanged,
    );
  }
}

/// แถบจับด้านบนของ bottom sheet
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 44,
        height: 5,
        margin: const EdgeInsets.only(top: 10, bottom: 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

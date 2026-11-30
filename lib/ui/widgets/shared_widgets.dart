import 'package:flutter/material.dart';

import 'package:umkm_app/domain/models.dart';
import 'package:umkm_app/ui/theme/app_theme.dart';

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(fontSize: 13, color: t.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class LiveErrorText extends StatelessWidget {
  final String? message;

  const LiveErrorText({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    if (message == null || message!.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final t = context.tokens;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: t.dangerContainer,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: t.danger),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(Icons.error_outline, size: 18, color: t.danger),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: t.danger,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;
  final IconData icon;
  final Color? borderColor;

  const StatusBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    required this.icon,
    this.borderColor,
  });

  factory StatusBadge.forCategory(BuildContext context, DrugCategory cat) {
    final t = context.tokens;
    switch (cat) {
      case DrugCategory.obatBebas:
        return StatusBadge(
          label: 'Bebas',
          background: t.accentContainer,
          foreground: t.onAccentContainer,
          borderColor: t.accent,
          icon: Icons.circle,
        );
      case DrugCategory.obatBebasTerbatas:
        return StatusBadge(
          label: 'Terbatas',
          background: t.infoContainer,
          foreground: t.info,
          borderColor: t.info,
          icon: Icons.info_outline,
        );
      case DrugCategory.obatKeras:
        return StatusBadge(
          label: 'Keras · Wajib Resep',
          background: t.dangerContainer,
          foreground: t.danger,
          borderColor: t.danger,
          icon: Icons.local_hospital,
        );
      case DrugCategory.alkesHerbal:
        return StatusBadge(
          label: 'Alkes/Herbal',
          background: t.primaryContainer,
          foreground: t.onPrimaryContainer,
          borderColor: t.primary,
          icon: Icons.medical_services_outlined,
        );
    }
  }

  factory StatusBadge.forExpiryTier(
    BuildContext context,
    ExpiryTier tier,
    int daysRemaining,
  ) {
    final t = context.tokens;
    switch (tier) {
      case ExpiryTier.expired:
        return StatusBadge(
          label: 'ED Terkunci',
          background: t.danger,
          foreground: t.onDanger,
          borderColor: t.danger,
          icon: Icons.block,
        );
      case ExpiryTier.critical7d:
        return StatusBadge(
          label: 'Kritis H-$daysRemaining',
          background: t.dangerContainer,
          foreground: t.danger,
          borderColor: t.danger,
          icon: Icons.warning_amber_rounded,
        );
      case ExpiryTier.warning30d:
        return StatusBadge(
          label: 'H-$daysRemaining',
          background: t.warningContainer,
          foreground: t.warning,
          borderColor: t.warning,
          icon: Icons.schedule,
        );
      case ExpiryTier.safe:
        return StatusBadge(
          label: 'Aman (>30H)',
          background: t.accentContainer,
          foreground: t.onAccentContainer,
          borderColor: t.accent,
          icon: Icons.verified_outlined,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor ?? foreground),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 14, color: foreground)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: t.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: t.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: valueColor ?? t.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

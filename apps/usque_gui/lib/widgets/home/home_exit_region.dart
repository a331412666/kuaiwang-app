import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/app_strings.dart';
import '../../core/usque_motion.dart';
import '../../core/usque_theme.dart';
import '../../models/app_models.dart';
import '../../state/app_controller.dart';
import '../common.dart';
import '../endpoint_fields.dart';
import '../usque_dialog.dart';

/// Home row that shows and changes the exit region preset (automatic / US /
/// Germany / Finland) for the active profile.
class ExitRegionHomeLink extends StatelessWidget {
  const ExitRegionHomeLink({
    required this.controller,
    this.compact = false,
    super.key,
  });

  final AppController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (controller.engineCapabilities?.endpointPresets != true) {
        return const SizedBox.shrink();
      }
      final strings = controller.strings;
      final theme = Theme.of(context);
      final muted = theme.colorScheme.onSurfaceVariant;
      final profile = controller.activeProfile;
      final label = strings.get('home_exit_region');
      final valueText = _regionText(profile, strings);
      final onTap = controller.busy
          ? null
          : () => _openRegionPicker(context, profile.id);
      final valueStyle = compact
          ? theme.textTheme.titleSmall
          : theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600);
      final value = Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Text(
          valueText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
          style: valueStyle,
        ),
      );
      final row = ActionRow(
        key: const ValueKey('home-exit-region'),
        padding: EdgeInsets.zero,
        minHeight: compact ? 0 : 56,
        onTap: onTap,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: compact
              ? ReadoutRow(
                  label: label,
                  icon: LucideIcons.mapPin,
                  value: value,
                )
              : Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(LucideIcons.mapPin, size: 16, color: muted),
                    ),
                    const SizedBox(width: UsqueSpace.xs - 2),
                    Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    const SizedBox(width: UsqueSpace.xs),
                    Flexible(child: value),
                  ],
                ),
        ),
      );
      return compact
          ? Padding(
              padding: const EdgeInsets.only(bottom: UsqueSpace.m),
              child: row,
            )
          : row;
    },
  );

  static String _regionText(UsqueProfile profile, AppStrings strings) {
    final region = profile.endpointPresetRegion;
    if (profile.endpointSelection == EndpointSelection.custom &&
        region != null) {
      return strings.get('endpoint_preset_${region.name}');
    }
    return strings.get('automatic');
  }

  Future<void> _openRegionPicker(BuildContext context, String profileId) async {
    final strings = controller.strings;
    final useSheet = MediaQuery.sizeOf(context).width < 600;
    final selected = useSheet
        ? await showModalBottomSheet<String>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            showDragHandle: true,
            sheetAnimationStyle: UsqueMotion.reduced(context)
                ? AnimationStyle.noAnimation
                : null,
            builder: (sheetContext) => SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        strings.get('endpoint_preset_country'),
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    _picker(sheetContext, strings),
                  ],
                ),
              ),
            ),
          )
        : await showDialog<String>(
            context: context,
            builder: (dialogContext) => UsqueDialog(
              icon: LucideIcons.mapPin,
              title: strings.get('endpoint_preset_country'),
              scrollable: false,
              content: _picker(dialogContext, strings),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(strings.get('close')),
                ),
              ],
            ),
          );
    if (!context.mounted || selected == null) return;
    // The active account may have changed while the picker was open.
    if (controller.activeProfileId != profileId) return;
    final profile = controller.activeProfile;
    if (profile.id != profileId) return;

    final UsqueProfile updated;
    final changedFields = <String>[
      'endpoint.selection',
      'endpoint.preset_region',
      'endpoint.subscription_id',
    ];
    if (selected == 'auto') {
      updated = profile.copyWith(
        endpointSelection: EndpointSelection.automatic,
        clearEndpointPresetRegion: true,
        clearEndpointSubscriptionId: true,
      );
    } else {
      final region = _regionByName(selected);
      if (region == null) return;
      var policy = profile.ipPolicy;
      final policyValid =
          policy == IpPolicy.ipv6Only || policy == IpPolicy.preferIpv6;
      if (!policyValid) {
        final chosen = await chooseEndpointPresetPolicy(context, strings);
        if (!context.mounted || chosen == null) return;
        if (controller.activeProfileId != profileId ||
            controller.activeProfile.id != profileId) {
          return;
        }
        policy = chosen;
      }
      updated = profile.copyWith(
        endpointSelection: EndpointSelection.custom,
        endpointPresetRegion: region,
        clearEndpointSubscriptionId: true,
        ipPolicy: policyValid ? null : policy,
      );
      if (policy != profile.ipPolicy) changedFields.add('ip_policy');
    }
    final saved = await controller.saveNetwork(
      updated,
      changedFields: changedFields,
    );
    if (saved || !context.mounted) return;
    final err = controller.lastError;
    final text = (err != null && err.isNotEmpty)
        ? err
        : strings.get('endpoint_preset_verify');
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  static EndpointPresetRegion? _regionByName(String name) {
    for (final region in EndpointPresetRegion.values) {
      if (region.name == name) return region;
    }
    return null;
  }

  Widget _picker(BuildContext context, AppStrings strings) {
    final active = _activeRegion;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          key: const ValueKey('home-exit-region-auto'),
          leading: const Icon(LucideIcons.globe, size: 18),
          title: Text(strings.get('automatic')),
          selected: active == null,
          trailing: active == null
              ? const Icon(LucideIcons.check, size: 18)
              : null,
          onTap: () => Navigator.of(context).pop('auto'),
        ),
        for (final region in EndpointPresetRegion.values)
          ListTile(
            key: ValueKey('home-exit-region-${region.name}'),
            leading: const Icon(LucideIcons.mapPin, size: 18),
            title: Text(strings.get('endpoint_preset_${region.name}')),
            selected: active == region,
            trailing: active == region
                ? const Icon(LucideIcons.check, size: 18)
                : null,
            onTap: () => Navigator.of(context).pop(region.name),
          ),
      ],
    );
  }

  EndpointPresetRegion? get _activeRegion {
    final profile = controller.activeProfile;
    if (profile.endpointSelection != EndpointSelection.custom) return null;
    return profile.endpointPresetRegion;
  }
}

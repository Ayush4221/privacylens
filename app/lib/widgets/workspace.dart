import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

// Use the SDK's bundled Material API for compatibility with older Flutter SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/decision.dart';

abstract final class WorkspaceStyle {
  static const teal = Color(0xff075c50);
  static const ink = Color(0xff172f32);
  static const muted = Color(0xff426063);
  static const mint = Color(0xffe4f4ed);
  static const paper = Color(0xfff8fcfa);
  static const line = Color(0xffb8ccc7);
  static const preview = Color(0xffe8efed);
  static const gap = 16.0;
  static const sectionGap = 24.0;
  static const radius = 24.0;
  static const maxWidth = 1200.0;
  static const chromeRadius = 36.0;
  static const panelTint = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xeeffffff), Color(0xddeef7f5)],
  );
  static const glassTint = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xcfffffff), Color(0x8af5fcf9), Color(0xb5eef4fa)],
    stops: [0, .56, 1],
  );

  static bool useGlass(BuildContext context) {
    final media = MediaQuery.of(context);
    return !media.highContrast && !media.disableAnimations;
  }

  static ImageFilter glassBlur(BuildContext context) {
    final sigma = MediaQuery.sizeOf(context).width < 840 ? 9.0 : 16.0;
    return ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
  }
}

class Workspace extends StatelessWidget {
  const Workspace({required this.child, this.scrollable = true, super.key});
  final Widget child;
  final bool scrollable;

  static AppBar appBar() => AppBar(
    centerTitle: true,
    toolbarHeight: 64,
    flexibleSpace: Builder(
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          MediaQuery.paddingOf(context).top + 4,
          12,
          4,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: WorkspaceStyle.maxWidth,
            ),
            child: const SizedBox.expand(
              child: GlassSurface(child: SizedBox.expand()),
            ),
          ),
        ),
      ),
    ),
    title: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: WorkspaceStyle.teal,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.privacy_tip_outlined,
            color: Colors.white,
            size: 21,
          ),
        ),
        const SizedBox(width: 10),
        const Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('PrivacyLens', maxLines: 1),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final gutter = media.size.width < 600 ? 16.0 : 32.0;
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xffd9eee7), Color(0xffe2eeec), Color(0xffbdcddd)],
            ),
          ),
        ),
        if (WorkspaceStyle.useGlass(context)) ...[
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-.88, -.72),
                radius: .95,
                colors: [Color(0xff9edac6), Color(0x009edac6)],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(.93, .45),
                radius: .86,
                colors: [Color(0xffa9c4de), Color(0x00a9c4de)],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(.32, -.50),
                radius: .62,
                colors: [Color(0xedf8fff6), Color(0x00f8fff6)],
              ),
            ),
          ),
        ],
        SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: WorkspaceStyle.maxWidth,
              ),
              child: SingleChildScrollView(
                physics: scrollable
                    ? null
                    : const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  WorkspaceStyle.sectionGap,
                  gutter,
                  32,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class WorkspaceColumns extends StatelessWidget {
  const WorkspaceColumns({
    required this.preview,
    required this.controls,
    super.key,
  });
  final Widget preview;
  final Widget controls;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 776) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            preview,
            const SizedBox(height: WorkspaceStyle.gap),
            controls,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: preview),
          const SizedBox(width: WorkspaceStyle.sectionGap),
          Expanded(flex: 5, child: controls),
        ],
      );
    },
  );
}

class Panel extends StatelessWidget {
  const Panel({
    required this.child,
    this.frosted = false,
    this.padding = const EdgeInsets.all(20),
    super.key,
  });

  final Widget child;
  final bool frosted;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tinted = frosted && WorkspaceStyle.useGlass(context);
    const radius = BorderRadius.all(Radius.circular(WorkspaceStyle.radius));
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: tinted ? WorkspaceStyle.panelTint : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x15183435),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: tinted ? Colors.transparent : WorkspaceStyle.paper,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: tinted ? Colors.white : WorkspaceStyle.line),
          borderRadius: radius,
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    required this.child,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final glass = WorkspaceStyle.useGlass(context);
    const radius = BorderRadius.all(
      Radius.circular(WorkspaceStyle.chromeRadius),
    );
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: glass ? null : WorkspaceStyle.paper,
        gradient: glass ? WorkspaceStyle.glassTint : null,
        border: Border.all(color: glass ? Colors.white : WorkspaceStyle.line),
      ),
      child: Padding(padding: padding, child: child),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(0x251a393c),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: glass
            ? BackdropFilter(
                filter: WorkspaceStyle.glassBlur(context),
                child: surface,
              )
            : surface,
      ),
    );
  }
}

class PreviewSurface extends StatelessWidget {
  const PreviewSurface({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: WorkspaceStyle.preview,
      border: Border.all(color: WorkspaceStyle.line),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}

Color actionColor(RedactionAction action) => switch (action) {
  RedactionAction.keep => const Color(0xff166542),
  RedactionAction.mask => const Color(0xff7a4900),
  RedactionAction.remove => const Color(0xffa22333),
};

Color actionSurface(RedactionAction action) => switch (action) {
  RedactionAction.keep => const Color(0xffe1f3e8),
  RedactionAction.mask => const Color(0xffffefd2),
  RedactionAction.remove => const Color(0xfffbe9ec),
};

IconData actionIcon(RedactionAction action) => switch (action) {
  RedactionAction.keep => Icons.check_circle_outline,
  RedactionAction.mask => Icons.visibility_off_outlined,
  RedactionAction.remove => Icons.remove_circle_outline,
};

class StepHeader extends StatelessWidget {
  const StepHeader({required this.current, super.key});
  final int current;

  static const _labels = ['Document', 'Review', 'Safe copy'];

  @override
  Widget build(BuildContext context) => GlassSurface(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    child: LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 6.0;
        const inset = 8.0;
        const badgeWidth = 26.0;
        const badgeGap = 8.0;
        final theme = Theme.of(context);
        final labelStyle = theme.textTheme.titleSmall;
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        );
        var widestLabel = 0.0;
        for (final label in _labels) {
          painter
            ..text = TextSpan(text: label, style: labelStyle)
            ..layout();
          widestLabel = math.max(widestLabel, painter.width);
        }
        painter.dispose();
        final labelSpace =
            (constraints.maxWidth - spacing * (_labels.length - 1)) /
                _labels.length -
            inset * 2;
        final compact = widestLabel > labelSpace;
        final showBadges =
            !compact && widestLabel + badgeWidth + badgeGap <= labelSpace;
        return Row(
          children: [
            for (var i = 0; i < _labels.length; i++)
              if (!compact || i == current)
                Expanded(
                  child: Semantics(
                    selected: i == current,
                    child: Container(
                      margin: EdgeInsetsDirectional.only(
                        end: !compact && i < _labels.length - 1 ? spacing : 0,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: inset,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: i == current ? WorkspaceStyle.paper : null,
                        borderRadius: BorderRadius.circular(
                          WorkspaceStyle.chromeRadius,
                        ),
                        boxShadow:
                            i == current && WorkspaceStyle.useGlass(context)
                            ? const [
                                BoxShadow(
                                  color: Color(0x17152f32),
                                  blurRadius: 8,
                                  offset: Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        children: [
                          if (showBadges) ...[
                            Container(
                              width: badgeWidth,
                              height: badgeWidth,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: i == current
                                    ? WorkspaceStyle.teal
                                    : WorkspaceStyle.preview,
                                shape: BoxShape.circle,
                              ),
                              child: i < current
                                  ? const Icon(
                                      Icons.check,
                                      size: 16,
                                      color: WorkspaceStyle.teal,
                                    )
                                  : Text(
                                      '${i + 1}',
                                      textScaler: TextScaler.noScaling,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: i == current
                                                ? Colors.white
                                                : WorkspaceStyle.muted,
                                          ),
                                    ),
                            ),
                            const SizedBox(width: badgeGap),
                          ],
                          Expanded(
                            child: Text(
                              compact
                                  ? '${_labels[i]} · ${i + 1} of ${_labels.length}'
                                  : _labels[i],
                              textAlign: showBadges
                                  ? TextAlign.start
                                  : TextAlign.center,
                              style: labelStyle?.copyWith(
                                color: i == current
                                    ? WorkspaceStyle.teal
                                    : WorkspaceStyle.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        );
      },
    ),
  );
}

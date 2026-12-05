import 'package:flutter/material.dart';

import '../models/decision.dart';

class Workspace extends StatelessWidget {
  const Workspace({required this.child, this.scrollable = true, super.key});
  final Widget child;
  final bool scrollable;

  static AppBar appBar() => AppBar(
    title: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.privacy_tip_outlined, color: Color(0xff096357)),
        SizedBox(width: 9),
        Text('PrivacyLens', style: TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1170),
      child: SingleChildScrollView(
        physics: scrollable ? null : const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
        child: child,
      ),
    ),
  );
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
      if (constraints.maxWidth < 790) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [preview, const SizedBox(height: 18), controls],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: preview),
          const SizedBox(width: 24),
          Expanded(flex: 4, child: controls),
        ],
      );
    },
  );
}

class Panel extends StatelessWidget {
  const Panel({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: Color(0xffd9e4df)),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(padding: const EdgeInsets.all(18), child: child),
  );
}

Color actionColor(RedactionAction action) => switch (action) {
  RedactionAction.keep => const Color(0xff18774c),
  RedactionAction.mask => const Color(0xff885100),
  RedactionAction.remove => const Color(0xffb3222d),
};

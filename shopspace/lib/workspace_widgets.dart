import 'package:flutter/material.dart';

import 'workspace_store.dart';

/// A widget type describes reusable behavior and rendering, while each saved
/// WorkspaceElement is an independent instance of that type.
class WorkspaceWidgetType {
  const WorkspaceWidgetType({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.buildBody,
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;
  final Widget Function(WorkspaceElement) buildBody;
}

class WorkspaceWidgetRegistry {
  static final types = <WorkspaceWidgetType>[
    const WorkspaceWidgetType(
      id: 'content',
      name: 'Content',
      description: 'A reusable text and notes widget.',
      icon: Icons.notes_outlined,
      buildBody: _contentBody,
    ),
  ];

  static WorkspaceWidgetType? find(String id) {
    for (final type in types) {
      if (type.id == id) return type;
    }
    return null;
  }
}

Widget _contentBody(WorkspaceElement element) => element.body.isEmpty
    ? const SizedBox.shrink()
    : SelectableText(
        element.body,
        style: const TextStyle(color: Color(0xFF6D7184), height: 1.4),
      );

class WorkspaceWidgetPicker extends StatelessWidget {
  const WorkspaceWidgetPicker({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add widget'),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final type in WorkspaceWidgetRegistry.types)
            ListTile(
              leading: Icon(type.icon, color: Theme.of(context).colorScheme.primary),
              title: Text(type.name),
              subtitle: Text(type.description),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(context, type.id),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
    ],
  );
}

/// A responsive 12-column canvas. Full/half/third widths map to 12/6/4
/// columns; narrow screens automatically stack cards without changing saved spans.
class WorkspaceWidgetCanvas extends StatelessWidget {
  const WorkspaceWidgetCanvas({
    super.key,
    required this.elements,
    required this.editable,
    required this.onEdit,
    required this.onDelete,
    required this.onResize,
    required this.onMove,
  });

  final List<WorkspaceElement> elements;
  final bool editable;
  final void Function(WorkspaceElement) onEdit;
  final void Function(WorkspaceElement) onDelete;
  final void Function(WorkspaceElement, int) onResize;
  final void Function(WorkspaceElement, int) onMove;

  static const spacing = 12.0;

  static double cardWidth(double available, int span) {
    final requested = ((available + spacing) * span / 12 - spacing).clamp(0.0, available).toDouble();
    final half = ((available - spacing) / 2).clamp(0.0, available).toDouble();
    if (requested >= 230 || span == 12) return requested;
    return half >= 230 ? half : available;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final (index, element) in elements.indexed)
            SizedBox(
              key: ValueKey('widget-${element.id}'),
              width: cardWidth(constraints.maxWidth, element.span),
              child: WorkspaceWidgetFrame(
                element: element,
                editable: editable,
                moveEarlier: index > 0,
                moveLater: index < elements.length - 1,
                onEdit: () => onEdit(element),
                onDelete: () => onDelete(element),
                onResize: (span) => onResize(element, span),
                onMove: (delta) => onMove(element, delta),
              ),
            ),
        ],
      );
    },
  );
}

class WorkspaceWidgetFrame extends StatelessWidget {
  const WorkspaceWidgetFrame({
    super.key,
    required this.element,
    required this.editable,
    required this.moveEarlier,
    required this.moveLater,
    required this.onEdit,
    required this.onDelete,
    required this.onResize,
    required this.onMove,
  });

  final WorkspaceElement element;
  final bool editable;
  final bool moveEarlier;
  final bool moveLater;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final void Function(int) onResize;
  final void Function(int) onMove;

  @override
  Widget build(BuildContext context) {
    final type = WorkspaceWidgetRegistry.find(element.kind);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE4E6EF)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(type?.icon ?? Icons.widgets_outlined, size: 17,
                  color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: SelectableText(
                  element.title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                )),
                PopupMenuButton<String>(
                  tooltip: 'Manage widget ${element.title}',
                  enabled: editable,
                  onSelected: (choice) {
                    switch (choice) {
                      case 'edit': onEdit();
                      case 'delete': onDelete();
                      case 'full': onResize(12);
                      case 'half': onResize(6);
                      case 'third': onResize(4);
                      case 'earlier': onMove(-1);
                      case 'later': onMove(1);
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit widget')),
                    const PopupMenuDivider(),
                    CheckedPopupMenuItem(value: 'full', checked: element.span == 12, child: const Text('Full width')),
                    CheckedPopupMenuItem(value: 'half', checked: element.span == 6, child: const Text('Half width')),
                    CheckedPopupMenuItem(value: 'third', checked: element.span == 4, child: const Text('One-third width')),
                    const PopupMenuDivider(),
                    PopupMenuItem(value: 'earlier', enabled: moveEarlier, child: const Text('Move earlier')),
                    PopupMenuItem(value: 'later', enabled: moveLater, child: const Text('Move later')),
                    const PopupMenuDivider(),
                    const PopupMenuItem(value: 'delete', child: Text('Delete widget')),
                  ],
                ),
              ],
            ),
            if (type != null)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: type.buildBody(element),
              )
            else
              const Text('This widget type is not available in this build.',
                style: TextStyle(color: Color(0xFF6D7184))),
          ],
        ),
      ),
    );
  }
}


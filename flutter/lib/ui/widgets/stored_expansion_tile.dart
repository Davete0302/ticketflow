import 'package:flutter/material.dart';

/// Expansion state and descendant scroll offsets must never share a storage slot.
class StoredExpansionTile extends StatefulWidget {
  const StoredExpansionTile({
    super.key,
    required this.storageId,
    required this.title,
    this.subtitle,
    this.children = const [],
    this.maintainState = false,
    this.initiallyExpanded = false,
    this.tilePadding,
  });
  final String storageId;
  final Widget title;
  final Widget? subtitle;
  final List<Widget> children;
  final bool maintainState, initiallyExpanded;
  final EdgeInsetsGeometry? tilePadding;
  @override
  State<StoredExpansionTile> createState() => _StoredExpansionTileState();
}

class _StoredExpansionTileState extends State<StoredExpansionTile> {
  final _childStorage = PageStorageBucket();
  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey('expansion:${widget.storageId}'),
    title: widget.title,
    subtitle: widget.subtitle,
    maintainState: widget.maintainState,
    initiallyExpanded: widget.initiallyExpanded,
    tilePadding: widget.tilePadding,
    children: [
      PageStorage(
        bucket: _childStorage,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: widget.children,
        ),
      ),
    ],
  );
}

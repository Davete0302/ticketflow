import 'package:flutter/material.dart';

class AdminTableSurface extends StatelessWidget {
  const AdminTableSurface({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
    child: LayoutBuilder(
      builder: (context, bounds) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: bounds.maxWidth),
          child: child,
        ),
      ),
    ),
  );
}

class AdminPager extends StatelessWidget {
  const AdminPager({
    super.key,
    required this.total,
    required this.page,
    required this.onPage,
    this.size = 25,
  });
  final int total, page, size;
  final ValueChanged<int> onPage;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${total == 0 ? 0 : page * size + 1}–${(page + 1) * size > total ? total : (page + 1) * size} of $total',
        ),
        OutlinedButton(
          onPressed: page > 0 ? () => onPage(page - 1) : null,
          child: const Text('Previous'),
        ),
        Text('Page ${page + 1}'),
        OutlinedButton(
          onPressed: (page + 1) * size < total ? () => onPage(page + 1) : null,
          child: const Text('Next'),
        ),
      ],
    ),
  );
}

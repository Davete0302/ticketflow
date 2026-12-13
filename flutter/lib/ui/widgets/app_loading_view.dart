import 'package:flutter/material.dart';
import '../../core/constants/app_labels.dart';
import 'brand_mark.dart';

class AppLoadingView extends StatelessWidget {
  const AppLoadingView({super.key});
  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TicketFlowMark(size: 56),
        SizedBox(height: 24),
        SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        SizedBox(height: 20),
        Text(AppLabels.loading),
      ],
    ),
  );
}

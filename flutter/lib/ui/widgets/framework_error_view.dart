import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/logging/diagnostics.dart';
import 'app_error_view.dart';

Widget buildFrameworkError(FlutterErrorDetails details) =>
    FrameworkErrorView(details: details);

/// A build-error replacement may be mounted in a Column or scroll viewport.
/// It must not create a Navigator/Scaffold or require application ancestors.
class FrameworkErrorView extends StatelessWidget {
  const FrameworkErrorView({super.key, required this.details});
  final FlutterErrorDetails details;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.hasBoundedWidth
          ? math.min(480.0, constraints.maxWidth)
          : 480.0;
      final height = constraints.hasBoundedHeight
          ? math.min(420.0, constraints.maxHeight)
          : 420.0;
      return SizedBox(
        width: width,
        height: height,
        child: MediaQuery(
          data: MediaQueryData(size: Size(width, height)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Localizations(
              locale: const Locale('en'),
              delegates: const [
                DefaultWidgetsLocalizations.delegate,
                DefaultMaterialLocalizations.delegate,
              ],
              child: Theme(
                data: ThemeData(useMaterial3: true),
                child: Material(
                  color: Colors.white,
                  child: AppErrorView(
                    title: 'This Section Could Not Open',
                    message:
                        'A display error occurred. Return to the previous screen or restart TicketFlow. Existing data has been preserved.',
                    selectableDiagnostics: false,
                    diagnostics: Diagnostics.sanitize(
                      '${details.exception}\n${details.stack}',
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

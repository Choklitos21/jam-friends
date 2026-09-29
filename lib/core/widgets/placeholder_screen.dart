import 'package:flutter/material.dart';

/// Temporary screen used by routes whose feature is not built yet.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.title,
    this.links = const {},
  });

  final String title;

  /// Button label -> action, rendered as navigation buttons.
  final Map<String, VoidCallback> links;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final link in links.entries)
              FilledButton.tonal(
                onPressed: link.value,
                child: Text(link.key),
              ),
          ],
        ),
      ),
    );
  }
}

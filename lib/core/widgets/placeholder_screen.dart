import 'package:material_ui/material_ui.dart';

/// Temporary screen used by routes whose feature is not built yet.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.title,
    this.links = const {},
    this.footer,
  });

  final String title;

  /// Button label -> action, rendered as navigation buttons.
  final Map<String, VoidCallback> links;

  final Widget? footer;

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
              FilledButton.tonal(onPressed: link.value, child: Text(link.key)),
          ],
        ),
      ),
      bottomNavigationBar: footer == null
          ? null
          : SafeArea(
              child: Padding(padding: const EdgeInsets.all(16), child: footer),
            ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../core/widgets/common.dart';

class ExtensionsScreen extends StatelessWidget {
  const ExtensionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Extensions',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: const SizedBox(
        height: 520,
        child: EmptyState(
          icon: Icons.extension_outlined,
          title: 'Extensions',
          message:
              'Extensions will live here. The space is intentionally quiet for now.',
        ),
      ),
    );
  }
}

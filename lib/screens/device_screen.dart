import 'package:material_ui/material_ui.dart';

import 'package:voyager/core/widgets/common.dart';

class DeviceScreen extends StatelessWidget {
  const DeviceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Device',
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.of(context).pop(),
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      child: const SizedBox(
        height: 520,
        child: EmptyState(
          icon: Icons.phone_iphone_rounded,
          title: 'Device',
          message:
              'Signal, storage, and sensor details will appear here in a later build.',
        ),
      ),
    );
  }
}

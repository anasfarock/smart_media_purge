import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_services.dart';
import '../../core/settings/app_settings.dart';

/// Reached only through the biometric / passcode gate (see HomeScreen).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppServices>().settings;
    return ChangeNotifierProvider<AppSettings>.value(
      value: s,
      child: Consumer<AppSettings>(
        builder: (context, s, _) => Scaffold(
          appBar: AppBar(title: const Text('Protected settings')),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const Text(
                'The passcode hash is stored in the Android Keystore (hardware-backed where available). Biometrics are checked by the system prompt.'),
            const SizedBox(height: 16),
            _slider(context, 'Blur threshold: ${s.blurThreshold.round()}',
                s.blurThreshold, 20, 300, (v) => s.update(blurThreshold: v)),
            _slider(context, 'Throttle below battery: ${s.minBatteryPercent}%',
                s.minBatteryPercent.toDouble(), 10, 50, (v) => s.update(minBatteryPercent: v.round())),
            _slider(context, 'Big screen recording: ${s.junkVideoMinMb} MB',
                s.junkVideoMinMb.toDouble(), 20, 500, (v) => s.update(junkVideoMinMb: v.round())),
            _slider(context, 'Memory budget: ${s.memoryBudgetMb} MB',
                s.memoryBudgetMb.toDouble(), 100, 1000, (v) => s.update(memoryBudgetMb: v.round())),
          ]),
        ),
      ),
    );
  }

  Widget _slider(BuildContext context, String label, double value, double min,
          double max, void Function(double) onChanged) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label),
        Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
      ]);
}

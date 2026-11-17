import 'package:flutter_test/flutter_test.dart';
import 'package:kira/ui/keep_running_screen.dart';

void main() {
  test('Honor and Huawei phones get the App launch steps', () {
    for (final brand in ['HONOR', 'Huawei']) {
      final steps = keepRunningSteps(brand).join(' ');
      expect(steps, contains('App launch'), reason: brand);
      expect(steps, contains('Run in background'), reason: brand);
    }
  });

  test('Xiaomi, Oppo, Vivo and Samsung get their own steps', () {
    expect(keepRunningSteps('Xiaomi').join(' '), contains('Autostart'));
    expect(keepRunningSteps('POCO').join(' '), contains('Autostart'));
    expect(keepRunningSteps('OPPO').join(' '), contains('auto launch'));
    expect(keepRunningSteps('realme').join(' '), contains('auto launch'));
    expect(keepRunningSteps('vivo').join(' '), contains('Background power'));
    expect(keepRunningSteps('samsung').join(' '), contains('Sleeping apps'));
  });

  test('other phones get the battery step', () {
    expect(keepRunningSteps('Google').join(' '), contains('Unrestricted'));
    expect(keepRunningSteps('').join(' '), contains('Unrestricted'));
  });
}

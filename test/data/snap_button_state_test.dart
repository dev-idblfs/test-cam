import 'package:flutter_test/flutter_test.dart';
import 'package:scalp_scope/data/snap_button_state.dart';

void main() {
  test('one capture per Snap press, ignoring hold and release events', () {
    final button = SnapButtonState();
    expect(button.update(button: 1, state: 1), isTrue);
    expect(button.update(button: 1, state: 1), isFalse);
    expect(button.update(button: 1, state: 0), isFalse);
    expect(button.update(button: 1, state: 1), isTrue);
  });

  test('other buttons and invalid states cannot trigger captures', () {
    final button = SnapButtonState();
    expect(button.update(button: 2, state: 1), isFalse);
    expect(button.update(button: 1, state: 99), isFalse);
    expect(button.update(button: 1, state: 1), isTrue);
  });

  test('reconnection clears held state from an unplugged device', () {
    final button = SnapButtonState();
    expect(button.update(button: 1, state: 1), isTrue);
    button.reset();
    expect(button.update(button: 1, state: 1), isTrue);
  });
}

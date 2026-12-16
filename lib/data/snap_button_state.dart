/// UVC reports a press (1) and release (0). Ignore repeats while held down.
class SnapButtonState {
  bool _pressed = false;

  bool update({required int button, required int state}) {
    // ST301's streaming interface / snapshot button has identifier 1.
    if (button != 1) return false;
    if (state == 0) {
      _pressed = false;
      return false;
    }
    if (state != 1 || _pressed) return false;
    _pressed = true;
    return true;
  }

  void reset() => _pressed = false;
}

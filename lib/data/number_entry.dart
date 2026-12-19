/// Typing a channel number on the remote, like a TV: digits collect into a
/// number, which is tuned as soon as no longer number could still be meant.
abstract final class NumberEntry {
  /// Channel numbers have at most this many digits (the 101/201/301 blocks).
  static const maxDigits = 3;

  /// Whether typing another digit after [typed] could still reach a channel,
  /// so tuning should wait for it. Leading zeros don't count: "0" and "05"
  /// can still become 5 or 50.
  static bool canExtend(String typed, Iterable<int> numbers) {
    if (typed.isEmpty) return true;
    if (typed.length >= maxDigits) return false;
    final value = int.parse(typed);
    final prefix = value == 0 ? '' : value.toString();
    final remaining = maxDigits - typed.length;
    return numbers.any((n) {
      final s = n.toString();
      return n != value && s.startsWith(prefix) && s.length - prefix.length <= remaining;
    });
  }
}

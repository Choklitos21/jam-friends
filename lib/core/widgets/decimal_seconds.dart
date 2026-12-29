double? parseDecimalSeconds(String input) {
  final seconds = double.tryParse(input.trim().replaceFirst(',', '.'));
  return seconds != null && seconds.isFinite ? seconds : null;
}

import 'dart:math';

List<Map<String, dynamic>> records(dynamic data) => (data as List? ?? const [])
    .map((item) => Map<String, dynamic>.from(item as Map))
    .toList();

double amount(dynamic value) =>
    double.tryParse('$value'.replaceAll(',', '.')) ?? 0;

String formatAmount(dynamic value) {
  final number = amount(value);
  return number.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

String? parseQuantity(String input) {
  final value = input.trim().replaceAll(',', '.');
  if (!RegExp(r'^(?:0|[1-9]\d{0,9})(?:\.\d{1,2})?$').hasMatch(value) ||
      amount(value) <= 0) {
    return null;
  }
  return value;
}

String newOperationKey() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

String displayError(Object error) =>
    error.toString().replaceFirst('Exception: ', '');

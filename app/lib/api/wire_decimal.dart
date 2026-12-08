import 'package:decimal/decimal.dart';

/// A money value as the Gateway sends it: a JSON string such as `"67412.50"`,
/// never a JSON number (VBE `docs/api/frontend-api-contract.md`).
/// The exact text is kept, and [value] is it as a Decimal: money maths runs
/// on that, and a figure crosses to a double only to be drawn (`toPixels`,
/// #4).
class WireDecimal {
  WireDecimal._(this.text) : value = Decimal.parse(text);

  /// The wire text, exactly as received.
  final String text;

  /// The value, exactly.
  final Decimal value;

  /// The contract's pattern for every financial value.
  static final _pattern = RegExp(r'^-?[0-9]+(\.[0-9]+)?$');

  /// Parses a wire value. Throws [FormatException] on anything the contract
  /// does not allow (a number, an exponent, a stray sign), so a bad field
  /// fails where it arrives rather than as a wrong figure on screen.
  factory WireDecimal.parse(Object? value) {
    if (value is! String || !_pattern.hasMatch(value)) {
      throw FormatException('Not a wire decimal', value);
    }
    return WireDecimal._(value);
  }

  /// [parse] for nullable fields: `null` stays `null`.
  static WireDecimal? parseOrNull(Object? value) =>
      value == null ? null : WireDecimal.parse(value);

  @override
  bool operator ==(Object other) => other is WireDecimal && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => text;
}

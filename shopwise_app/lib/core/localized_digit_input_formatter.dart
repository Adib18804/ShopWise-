import 'package:flutter/services.dart';

/// Converts Bengali, Arabic-Indic and Persian digits to ASCII digits so numeric
/// fields validate and store values consistently across keyboard layouts.
class LocalizedDigitInputFormatter extends TextInputFormatter {
  const LocalizedDigitInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final converted = String.fromCharCodes(newValue.text.runes.map((rune) {
      if (rune >= 0x09E6 && rune <= 0x09EF) return rune - 0x09E6 + 0x30;
      if (rune >= 0x0660 && rune <= 0x0669) return rune - 0x0660 + 0x30;
      if (rune >= 0x06F0 && rune <= 0x06F9) return rune - 0x06F0 + 0x30;
      return rune;
    }));
    if (converted == newValue.text) return newValue;
    return newValue.copyWith(
      text: converted,
      selection: newValue.selection.copyWith(
        baseOffset:
            newValue.selection.baseOffset.clamp(0, converted.length).toInt(),
        extentOffset:
            newValue.selection.extentOffset.clamp(0, converted.length).toInt(),
      ),
    );
  }
}

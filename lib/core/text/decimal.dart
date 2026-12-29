/// Numbers typed by the user.
library;

/// [text] as a decimal number, with comma or point; null if empty or unreadable.
double? parseDecimal(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

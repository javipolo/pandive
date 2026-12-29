/// The app's date formats, with the month and digits of [locale] (the language
/// in use, never a fixed one).
library;

import 'package:intl/intl.dart';

DateFormat dayFormat(String locale) => DateFormat('dd/MM/yyyy', locale);

DateFormat dayTimeFormat(String locale) =>
    DateFormat('dd/MM/yyyy HH:mm', locale);

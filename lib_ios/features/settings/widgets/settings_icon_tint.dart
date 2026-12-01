import 'package:flutter/material.dart';

/// Жөндөөлөрдөгү иконкалар (ак-боз PNG) үчүн түс:
///  • түнкү режим — өзүнүн агыш түсү (өзгөрүүсүз),
///  • күндүзгү режим — караңгы боз, ак фондо жакшы көрүнүшү үчүн.
Color? settingsIconTint(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? null
        : const Color(0xFF374151);

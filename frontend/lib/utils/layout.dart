import 'package:flutter/widgets.dart';

/// True when vertical space is scarce, e.g. a phone held in landscape.
/// Uses the screen size, so opening the keyboard does not change the result.
bool isShortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 500;

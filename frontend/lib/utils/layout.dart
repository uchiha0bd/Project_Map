import 'package:flutter/widgets.dart';

/// True when there is little vertical room, e.g. a phone held in landscape.
/// Tablets and desktop windows are taller, so they keep the regular layout.
bool isShortScreen(BuildContext context) =>
    MediaQuery.sizeOf(context).height < 500;

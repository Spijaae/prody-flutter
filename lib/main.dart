import 'package:flutter/material.dart';

import 'app/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // M0/M2: open the database, init notifications, set the Windows window size (420×880),
  // then wrap in ProviderScope.
  runApp(const ProdyApp());
}

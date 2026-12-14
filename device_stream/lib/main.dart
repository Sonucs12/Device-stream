import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:media_kit/media_kit.dart';

import 'app.dart';
import 'services/velopack_update.dart';

void main() {
  initializeVelopackApp();
  WidgetsFlutterBinding.ensureInitialized();
  LucideIcons.forceCompileTimeTreeShaking();
  MediaKit.ensureInitialized();
  runApp(const DeviceStreamApp());
}

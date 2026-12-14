import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

import '../../firebase_options.dart';

/// Android reads the resources generated from the matching google-services.json client.
Future<FirebaseApp> initializeFirebase() => Firebase.initializeApp(
  options: Platform.isAndroid ? null : DefaultFirebaseOptions.currentPlatform,
);

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// WhatsApp finds the sticker pack by names written outside Dart; a wrong one fails only on a
/// phone that has WhatsApp.
void main() {
  test('Android lets WhatsApp, and only WhatsApp, read the pack', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final provider = RegExp(r'<provider\s+android:name="\.StickerContentProvider"[^>]*/>')
        .firstMatch(manifest)
        ?.group(0);
    expect(provider, isNotNull);
    expect(provider, contains(r'android:authorities="${applicationId}.stickercontentprovider"'));
    expect(provider, contains('android:exported="true"'));
    expect(provider, contains('android:readPermission="com.whatsapp.sticker.READ"'));
    expect(manifest, contains('<package android:name="com.whatsapp"/>'));
    expect(manifest, contains('<package android:name="com.whatsapp.w4b"/>'));
    final kotlin = File('android/app/src/main/kotlin/app/lamma/lamma/WhatsAppStickers.kt')
        .readAsStringSync();
    expect(kotlin, contains(r'"${activity.packageName}.stickercontentprovider"'));
  });

  test('iPhone may ask whether WhatsApp is there', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(
      plist,
      matches(
        RegExp(r'<key>LSApplicationQueriesSchemes</key>\s*<array>\s*<string>whatsapp</string>'),
      ),
    );
  });
}

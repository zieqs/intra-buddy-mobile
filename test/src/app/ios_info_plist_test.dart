import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String plist;

  setUpAll(() {
    plist = File('ios/Runner/Info.plist').readAsStringSync();
  });

  test('declares photo library and camera usage descriptions', () {
    expect(plist, contains('<key>NSPhotoLibraryUsageDescription</key>'));
    expect(plist, contains('<key>NSCameraUsageDescription</key>'));
  });

  test('declares mailto as a queryable URL scheme', () {
    final start = plist.indexOf('<key>LSApplicationQueriesSchemes</key>');
    expect(start, greaterThan(-1));
    final end = plist.indexOf('</array>', start);
    expect(end, greaterThan(start));
    final schemes = plist.substring(start, end);
    expect(schemes, contains('<string>mailto</string>'));
  });

  test('locks iPhone orientation to portrait', () {
    final start = plist.indexOf('<key>UISupportedInterfaceOrientations</key>');
    final end = plist.indexOf(
      '<key>UISupportedInterfaceOrientations~ipad</key>',
    );
    expect(start, greaterThan(-1));
    expect(end, greaterThan(start));
    final iphone = plist.substring(start, end);
    expect(iphone, contains('UIInterfaceOrientationPortrait'));
    expect(iphone, isNot(contains('Landscape')));
  });
}

// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:hooks/hooks.dart';
import 'package:test/test.dart';
import 'package:web_assets/web_assets.dart';

void main() async {
  test('WebAsset toJson', () {
    expect(
      WebUriAsset(
        package: 'my_package',
        name: 'name',
        file: Uri.file('not there'),
      ).encode().toJson(),
      {
        'type': 'web_assets/web_uri',
        'encoding': {
          'file': 'not there',
          'name': 'name',
          'package': 'my_package',
        },
      },
    );
  });

  test('WebAsset fromJson', () {
    final encodedAsset = EncodedAsset.fromJson({
      'type': 'web_assets/web_uri',
      'encoding': {
        'file': 'not there',
        'name': 'name',
        'package': 'my_package',
      },
    });
    expect(encodedAsset.isWebAsset, isTrue);
    expect(
      WebUriAsset.fromEncoded(encodedAsset),
      WebUriAsset(
        package: 'my_package',
        name: 'name',
        file: Uri.file('not there'),
      ),
    );
  });

  test('WebAsset with preload hints round-trips', () {
    final asset = WebUriAsset(
      package: 'my_package',
      name: 'font.woff2',
      file: Uri.file('not there'),
      preload: [
        PreloadHint(
          type: .font,
          mimeType: 'font/woff2',
          mediaQuery: '(min-width: 600px)',
          priority: .high,
        ),
        PreloadHint(type: .fetch),
      ],
    );
    final json = asset.encode().toJson();
    expect(json['encoding'], {
      'file': 'not there',
      'name': 'font.woff2',
      'package': 'my_package',
      'preloadHints': [
        {
          'as': 'font',
          'media': '(min-width: 600px)',
          'mimeType': 'font/woff2',
          'priority': 'high',
        },
        {'as': 'fetch'},
      ],
    });
    expect(WebUriAsset.fromEncoded(EncodedAsset.fromJson(json)), asset);
  });

  test('WebAsset with module preload hint round-trips', () {
    final asset = WebUriAsset(
      package: 'my_package',
      name: 'worker.js',
      file: Uri.file('not there'),
      modulePreload: ModulePreloadHint(type: .worker, priority: .low),
    );
    final json = asset.encode().toJson();
    expect(json['encoding'], {
      'file': 'not there',
      'modulePreloadHint': {'as': 'worker', 'priority': 'low'},
      'name': 'worker.js',
      'package': 'my_package',
    });
    final decoded = WebUriAsset.fromEncoded(EncodedAsset.fromJson(json));
    expect(decoded, asset);
    expect(
      decoded,
      isNot(
        WebUriAsset(
          package: 'my_package',
          name: 'worker.js',
          file: Uri.file('not there'),
        ),
      ),
    );
  });
}

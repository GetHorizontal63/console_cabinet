import 'dart:convert';
import 'dart:io';

import 'package:console_cabinet/models/catalog.dart';
import 'package:console_cabinet/romm/game_keys.dart';
import 'package:console_cabinet/romm/romm_models.dart';
import 'package:console_cabinet/romm/romm_store.dart';
import 'package:console_cabinet/services/app_updater.dart';
import 'package:console_cabinet/services/file_validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Catalog catalog;

  setUpAll(() {
    final text = File('catalog/catalog.json').readAsStringSync();
    catalog = Catalog.fromJson(jsonDecode(text) as Map<String, dynamic>);
  });

  group('catalog', () {
    test('parses with the supported schema', () {
      expect(catalog.schema, Catalog.supportedSchema);
      expect(catalog.consoles, isNotEmpty);
    });

    test('every console reference resolves', () {
      for (final c in catalog.consoles) {
        for (final id in c.emulatorIds) {
          expect(catalog.emulators.containsKey(id), isTrue, reason: '${c.id} -> $id');
        }
        expect(catalog.firmwareFor(c).length, c.firmwareIds.length, reason: c.id);
        expect(catalog.userFilesFor(c).length, c.userFileIds.length, reason: c.id);
      }
    });

    test('asset and exe patterns compile', () {
      for (final e in catalog.emulators.values) {
        for (final b in e.builds.values) {
          if (b.source.asset != null) RegExp(b.source.asset!);
          if (b.exe != null) RegExp(b.exe!);
        }
      }
    });

    test('known release asset names match their patterns', () {
      final samples = {
        'azahar': {
          HostOs.android: 'azahar-android-vanilla-2127.1.1.apk',
          HostOs.windows: 'azahar-windows-msvc-2127.1.1.zip',
        },
        'eden': {
          HostOs.android: 'Eden-Android-v0.2.1-standard.apk',
          HostOs.windows: 'Eden-Windows-v0.2.1-amd64-msvc-standard.zip',
        },
        'pcsx2': {HostOs.windows: 'pcsx2-v2.8.2-windows-x64-Qt.7z'},
        'xemu': {HostOs.windows: 'xemu-0.8.141-windows-x86_64.zip'},
        'melonds': {
          HostOs.android: 'app-gitHub-prod-release.apk',
          HostOs.windows: 'melonDS-1.1-windows-x86_64.zip',
        },
      };
      samples.forEach((id, byOs) {
        byOs.forEach((os, name) {
          final asset = catalog.emulators[id]!.buildFor(os)!.source.asset!;
          expect(RegExp(asset).hasMatch(name), isTrue, reason: '$id/$os: $name');
        });
      });
      // Installers and debug builds must not be picked by mistake.
      expect(RegExp(catalog.emulators['azahar']!.buildFor(HostOs.windows)!.source.asset!)
          .hasMatch('azahar-windows-msvc-2127.1.1-installer.exe'), isFalse);
      expect(RegExp(catalog.emulators['xemu']!.buildFor(HostOs.windows)!.source.asset!)
          .hasMatch('xemu-0.8.141-dbg-windows-x86_64.zip'), isFalse);
    });

    test('user files carry no links', () {
      final raw = File('catalog/catalog.json').readAsStringSync();
      final j = jsonDecode(raw) as Map<String, dynamic>;
      expect(jsonEncode(j['user_files']).contains('http'), isFalse);
    });
  });

  group('validators', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('cc_test'));
    tearDown(() => tmp.deleteSync(recursive: true));

    File write(String name, Object content) {
      final f = File('${tmp.path}/$name');
      if (content is String) {
        f.writeAsStringSync(content);
      } else {
        f.writeAsBytesSync(content as List<int>);
      }
      return f;
    }

    test('prod.keys shape', () async {
      final ok = write('prod.keys', 'header_key = 00112233\nkey_area_key_application_00 = aabbcc\n');
      expect((await FileValidators.validate('switch_prod_keys', ok.path)).verdict, Verdict.ok);
      final bad = write('bad.keys', 'hello world');
      expect((await FileValidators.validate('switch_prod_keys', bad.path)).verdict, Verdict.invalid);
    });

    test('BIOS sizes', () async {
      final ps1 = write('ps1.bin', List.filled(512 * 1024, 0));
      expect((await FileValidators.validate('ps1_bios', ps1.path)).verdict, Verdict.ok);
      final wrong = write('wrong.bin', List.filled(1000, 0));
      expect((await FileValidators.validate('ps1_bios', wrong.path)).verdict, Verdict.invalid);
    });
  });

  group('romm', () {
    test('normalizes server addresses', () {
      expect(RommConfig.normalizeUrl('192.168.1.5:8080'), 'http://192.168.1.5:8080');
      expect(RommConfig.normalizeUrl('https://romm.lan/api/'), 'https://romm.lan');
      expect(RommConfig.normalizeUrl('  romm.lan/  '), 'http://romm.lan');
    });

    test('parses paginated and legacy rom lists', () {
      final paged = parseRomPage({
        'items': [
          {'id': 1, 'name': 'Game', 'fs_name': 'Game (USA).zip', 'fs_size_bytes': 2048}
        ],
        'total': 10,
      }, 0);
      expect(paged.total, 10);
      expect(paged.items.single.fsNameNoExt, 'Game (USA)');
      final legacy = parseRomPage([
        {'id': 2, 'fs_name': 'Other.iso'}
      ], 0);
      expect(legacy.items.single.name, 'Other.iso');
    });

    test('multi-file paths are relative to the rom folder', () {
      final rom = Rom.parse({
        'id': 3,
        'fs_name': 'Disc Game',
        'fs_path': 'roms/psx',
        'has_multiple_files': true,
        'files': [
          {'id': 9, 'file_name': 'disc1.bin', 'full_path': 'roms/psx/Disc Game/sub/disc1.bin'}
        ],
      });
      expect(rom.multiFile, isTrue);
      expect(rom.files.single.relPath, 'sub/disc1.bin');
    });

    test('titles normalise across regions, tags and punctuation', () {
      expect(GameKeys.key('Test Drive Unlimited (USA) (Rev 1).iso', stripExtension: true), 'testdriveunlimited');
      expect(GameKeys.key('Test Drive: Unlimited [EU]'), 'testdriveunlimited');
      expect(GameKeys.key('Legend of Zelda, The'), 'legendofzelda');
      expect(GameKeys.key('Final Fantasy VII (Disc 1)'), 'finalfantasyvii');
      expect(GameKeys.key('Ratchet & Clank'), 'ratchetandclank');
    });

    test('versions group per console, preferred region first', () {
      Rom rom(int id, String fs, {int platform = 1}) =>
          Rom.parse({'id': id, 'name': 'Some Game', 'fs_name': fs, 'platform_id': platform});
      final groups = groupRoms([
        rom(1, 'Some Game (Japan).iso'),
        rom(2, 'Some Game (USA).iso'),
        rom(3, 'Some Game (Europe).iso'),
        rom(4, 'Some Game (USA).iso', platform: 2),
      ]);
      expect(groups.length, 2);
      final ps = groups.firstWhere((g) => g.primary.platformId == 1);
      expect(ps.versions.map((r) => r.id), [2, 3, 1]);
      expect(ps.subtitle(null), '3 versions');
    });

    test('every catalog console with a romm block has a folder', () {
      final text = File('catalog/catalog.json').readAsStringSync();
      final c = Catalog.fromJson(jsonDecode(text) as Map<String, dynamic>);
      for (final con in c.consoles.where((x) => x.romm != null)) {
        expect(con.romm!.folder, isNotEmpty, reason: con.id);
        expect(con.romm!.slugs, isNotEmpty, reason: con.id);
      }
    });
  });

  group('app updates', () {
    test('compares versions numerically', () {
      expect(AppUpdater.isNewer('1.10.0', '1.9.2'), isTrue);
      expect(AppUpdater.isNewer('1.2', '1.2.0'), isFalse);
      expect(AppUpdater.isNewer('0.2.0', '0.1.9+5'), isTrue);
      expect(AppUpdater.isNewer('0.1.0', '0.1.0'), isFalse);
      expect(AppUpdater.isNewer('0.1.0-beta', '0.1.1'), isFalse);
    });
  });

  test('every console has a short name', () {
    for (final c in catalog.consoles) {
      expect(c.shortName, isNotEmpty, reason: c.id);
    }
  });
}

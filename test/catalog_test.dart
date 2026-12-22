import 'dart:convert';
import 'dart:io';

import 'package:console_cabinet/models/catalog.dart';
import 'package:console_cabinet/romm/device_library.dart';
import 'package:console_cabinet/romm/game_keys.dart';
import 'package:console_cabinet/romm/romm_models.dart';
import 'package:console_cabinet/romm/romm_store.dart';
import 'package:console_cabinet/services/app_updater.dart';
import 'package:console_cabinet/services/file_validators.dart';
import 'package:console_cabinet/services/readiness.dart';
import 'package:console_cabinet/ui/console_art.dart';
import 'package:console_cabinet/ui/svg_css.dart';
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

    test('consoles sort by name or launch year', () {
      final byName = sortConsoles(catalog.consoles, ConsoleSort.name).map((c) => c.name.toLowerCase()).toList();
      expect(byName, [...byName]..sort());
      final byYear = sortConsoles(catalog.consoles, ConsoleSort.year);
      expect(byYear.first.id, 'atari2600');
      for (var i = 1; i < byYear.length; i++) {
        expect(byYear[i].year! >= byYear[i - 1].year!, isTrue, reason: byYear[i].id);
      }
      expect(catalog.consoles.every((c) => c.year != null), isTrue);
    });

    test('user-added emulators join the console and launch', () {
      final wiiu = catalog.consoles.firstWhere((c) => c.id == 'wiiu');
      final switch2 = catalog.consoles.firstWhere((c) => c.id == 'switch2');
      final mine = UserEmulator(
        id: 'user:test',
        name: 'Future Emu',
        os: HostOs.windows,
        consoleIds: ['switch2'],
        exe: r'C:\Emu\future.exe',
        args: ['-f', '{rom}'],
      );
      catalog.userEmulators = [mine];
      expect(catalog.emulatorsFor(switch2, HostOs.windows).map((e) => e.id), contains('user:test'));
      expect(catalog.catalogEmulatorsFor(switch2, HostOs.windows).map((e) => e.id), isNot(contains('user:test')));
      expect(catalog.launchFor('user:test', HostOs.windows)!.args, ['-f', '{rom}']);
      expect(catalog.launchFor('user:test', HostOs.android), isNull);
      expect(UserEmulator.fromJson(mine.toJson()).args, ['-f', '{rom}']);
      // Wii U has an Android launch recipe now (ES-DE's Cemu rule).
      expect(catalog.emulatorsFor(wiiu, HostOs.android), isNotEmpty);
      expect(catalog.launchFor('cemu', HostOs.android), isNotNull);
      catalog.userEmulators = const [];
    });

    test('two-screen consoles are flagged', () {
      final dual = catalog.consoles.where((c) => c.dualScreen).map((c) => c.id).toSet();
      expect(dual, {'ds', '3ds', 'wiiu'});
    });

    test('user files carry no links', () {
      final raw = File('catalog/catalog.json').readAsStringSync();
      final j = jsonDecode(raw) as Map<String, dynamic>;
      expect(jsonEncode(j['user_files']).contains('http'), isFalse);
    });
  });

  group('svg', () {
    test('CSS classes become inline styles', () {
      const svg = '<svg xmlns="http://www.w3.org/2000/svg"><defs><style>.a{fill:#f00}.a,.b{stroke:#0f0}'
          '#x{fill:#00f}</style></defs><path class="a" d="M0 0"/><path class="b" d="M1 1"/>'
          '<path id="x" class="a" style="opacity:0.5" d="M2 2"/></svg>';
      final out = inlineSvgCss(svg);
      expect(out.contains('<style'), isFalse);
      expect(out, contains('class="a" d="M0 0" style="fill:#f00;stroke:#0f0"'));
      expect(out, contains('class="b" d="M1 1" style="stroke:#0f0"'));
      // id beats class, the element's own style wins over both.
      expect(out, contains('style="fill:#00f;stroke:#0f0;opacity:0.5"'));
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
      // No metadata name: the title comes from the file name, not the file name itself.
      expect(legacy.items.single.name, 'Other');
    });

    test('game titles, not file names', () {
      expect(cleanGameTitle('Legend of Zelda, The - A Link to the Past (USA) [!].sfc', extension: 'sfc'),
          'The Legend of Zelda - A Link to the Past');
      expect(cleanGameTitle('Super_Mario_World (USA).sfc', extension: 'sfc'), 'Super Mario World');
      expect(cleanGameTitle('Dr. Mario (World)'), 'Dr. Mario');
      final unidentified = Rom.parse({
        'id': 5,
        'name': 'Pokemon - Emerald Version (USA, Europe).gba',
        'fs_name': 'Pokemon - Emerald Version (USA, Europe).gba',
        'is_unidentified': true,
      });
      expect(unidentified.name, 'Pokemon - Emerald Version');
      final identified = Rom.parse({'id': 6, 'name': 'Metroid Prime', 'fs_name': 'GM8E01.rvz'});
      expect(identified.name, 'Metroid Prime');
    });

    test('download history round-trips', () {
      final rom = Rom.parse({'id': 7, 'name': 'Game', 'fs_name': 'Game (USA).zip', 'fs_size_bytes': 4096});
      final back = Rom.fromHistoryJson(rom.toHistoryJson());
      expect(back.id, 7);
      expect(back.name, 'Game');
      expect(back.fsNameNoExt, 'Game (USA)');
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

  group('readiness', () {
    Console con(String id) => catalog.consoles.firstWhere((c) => c.id == id);

    test('no emulator found leaves the console not ready', () {
      final r = checkConsole(con('ps2'), catalog, HostOs.windows,
          hasEmulator: (_) => false, hasFirmware: (_) => true, hasFile: (_, _) => true);
      expect(r.state, Readiness.none);
    });

    test('emulator plus every required file is ready', () {
      final r = checkConsole(con('ps2'), catalog, HostOs.windows,
          hasEmulator: (e) => e.id == 'pcsx2', hasFirmware: (_) => true, hasFile: (_, _) => true);
      expect(r.state, Readiness.ready);
      expect(r.found, ['PCSX2']);
    });

    test('a missing BIOS is partial and named in the summary', () {
      final r = checkConsole(con('ps2'), catalog, HostOs.windows,
          hasEmulator: (e) => e.id == 'pcsx2', hasFirmware: (_) => true, hasFile: (_, _) => false);
      expect(r.state, Readiness.partial);
      expect(r.missing, [catalog.userFiles['ps2_bios']!.name]);
      expect(r.summary, contains(catalog.userFiles['ps2_bios']!.name));
    });

    test('optional files never hold a console back', () {
      // 3DS AES keys are optional.
      final r = checkConsole(con('3ds'), catalog, HostOs.windows,
          hasEmulator: (_) => true, hasFirmware: (_) => true, hasFile: (_, _) => false);
      expect(r.state, Readiness.ready);
    });

    test('missing official firmware is partial', () {
      final r = checkConsole(con('vita'), catalog, HostOs.windows,
          hasEmulator: (_) => true, hasFirmware: (fw) => fw.id != 'vita_fw', hasFile: (_, _) => true);
      expect(r.state, Readiness.partial);
      expect(r.missing.single, contains('PSVUPDAT.PUP'));
    });

    test('an emulator the user added counts', () {
      final cat = Catalog.fromJson(jsonDecode(File('catalog/catalog.json').readAsStringSync()) as Map<String, dynamic>)
        ..userEmulators = [
          UserEmulator(id: 'user:x', name: 'Mine', os: HostOs.android, consoleIds: const ['switch2'], package: 'a.b'),
        ];
      final r = checkConsole(cat.consoles.firstWhere((c) => c.id == 'switch2'), cat, HostOs.android,
          hasEmulator: (e) => e.id == 'user:x', hasFirmware: (_) => true, hasFile: (_, _) => true);
      expect(r.state, Readiness.ready);
      expect(r.found, ['Mine']);
    });
  });

  test('every console photo the wheel uses is bundled', () {
    var withArt = 0;
    for (final c in catalog.consoles) {
      final art = consoleArt(c.id);
      if (art == null) continue;
      withArt++;
      expect(File(art).existsSync(), isTrue, reason: art);
    }
    expect(withArt, greaterThanOrEqualTo(24));
  });

  group('device library', () {
    Rom rom(int id, String name, String file) => Rom.fromHistoryJson({'id': id, 'name': name, 'fs_name': file});
    final candidates = [
      rom(1, 'Desert Strike: Return to the Gulf', 'Desert Strike - Return to the Gulf (Europe).gb'),
      rom(2, 'Desert Strike: Return to the Gulf', 'Desert Strike - Return to the Gulf (USA).gb'),
      rom(3, 'Super Mario Land', 'Super Mario Land (World).gb'),
    ];

    test('the same file name wins', () {
      expect(matchDeviceFile(const DeviceFile('Desert Strike - Return to the Gulf (Europe).gb'), candidates)?.id, 1);
    });

    test('otherwise the same title, preferring the USA version', () {
      expect(matchDeviceFile(const DeviceFile('desert_strike_return_to_the_gulf.gb'), candidates)?.id, 2);
      expect(matchDeviceFile(const DeviceFile('Desert Strike - Return to the Gulf [!].gb'), candidates)?.id, 2);
      expect(matchDeviceFile(const DeviceFile('Super Mario Land', isDir: true), candidates)?.id, 3);
    });

    test('nothing close is no match', () {
      expect(matchDeviceFile(const DeviceFile('Tetris (World).gb'), candidates), isNull);
    });

    test('notes, art and saves are not games', () {
      expect(isGameFile(const DeviceFile('systeminfo.txt')), isFalse);
      expect(isGameFile(const DeviceFile('Pokemon Red.sav')), isFalse);
      expect(isGameFile(const DeviceFile('media', isDir: true)), isFalse);
      expect(isGameFile(const DeviceFile('game.iso.part')), isFalse);
      expect(isGameFile(const DeviceFile('Pokemon Red (USA).gb')), isTrue);
      expect(isGameFile(const DeviceFile('Final Fantasy VII', isDir: true)), isTrue);
    });

    test('an unmatched file is shown under a clean title', () {
      final c = catalog.consoles.first;
      expect(DeviceGame(c, const DeviceFile('Tetris (World) (Rev 1).gb'), null).title, 'Tetris');
    });
  });

  test('cover shapes round-trip and default to 3:4', () {
    expect(CoverShape.byName(null), CoverShape.portrait);
    expect(CoverShape.byName('square').ratio, 1);
    final cfg = ConsoleConfig('gb')..coverShape = CoverShape.square;
    expect(ConsoleConfig.fromJson('gb', cfg.toJson()).coverShape, CoverShape.square);
    expect(ConsoleConfig('nes').toJson().containsKey('cover_shape'), isFalse);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kira/data/capture_channel.dart';
import 'package:kira/data/db.dart';
import 'package:kira/parsing/notification_parser.dart';
import 'package:kira/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Stands in for the Android notification listener.
class FakeCapture extends CaptureChannel {
  bool enabled;
  /// Whether Android has the listener running. Phones can drop it while access stays on.
  bool connected;
  /// Whether asking Android to reconnect the listener succeeds.
  bool reconnectWorks;
  String brand;
  final List<RawNotification> queue = [];
  int settingsOpened = 0;
  int reconnects = 0;
  int backgroundSettingsOpened = 0;
  FakeCapture({this.enabled = true, this.connected = true, this.reconnectWorks = true, this.brand = 'Google'});

  @override
  Future<bool> isConnected() async => connected;
  @override
  Future<bool> reconnect() async {
    reconnects++;
    if (reconnectWorks) connected = true;
    return connected;
  }

  @override
  Future<String> manufacturer() async => brand;
  @override
  Future<void> openBackgroundSettings() async => backgroundSettingsOpened++;

  /// [late]: the listener missed it and read it later from the notifications still on the phone.
  void post(String package, String title, String text,
          {DateTime? at, String app = '', String key = '', bool late = false}) =>
      queue.add(RawNotification(
        package: package,
        key: key,
        app: app,
        title: title,
        text: text,
        postedAt: (at ?? DateTime.now()).millisecondsSinceEpoch,
        late: late,
      ));

  @override
  void onNewCapture(void Function() handler) {}
  @override
  Future<bool> isEnabled() async => enabled;
  @override
  Future<void> openSettings() async => settingsOpened++;
  @override
  Future<List<RawNotification>> drain() async {
    final out = List.of(queue);
    queue.clear();
    return out;
  }
}

/// Fake Claude API: records requests and answers with [reply].
class FakeAi extends http.BaseClient {
  final List<String> sent = [];
  int status;
  String reply;
  FakeAi({this.status = 200, this.reply = '[]'});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().bytesToString();
    sent.add((jsonDecode(body)['messages'][0]['content']) as String);
    final res = jsonEncode({
      'stop_reason': 'end_turn',
      'content': [
        {'type': 'text', 'text': reply},
      ],
    });
    return http.StreamedResponse(Stream.value(utf8.encode(res)), status);
  }
}

var _dbCount = 0;
Directory? _dbDir;

void setUpTestEnv() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

/// A fresh app with an empty database file of its own.
Future<AppState> freshState({
  FakeCapture? capture,
  FakeAi? ai,
  Map<String, Object> prefs = const {'onboarded': true},
  String? apiKey,
}) async {
  SharedPreferences.setMockInitialValues(Map.of(prefs));
  FlutterSecureStorage.setMockInitialValues(apiKey == null ? {} : {'anthropic_api_key': apiKey});
  _dbDir ??= Directory.systemTemp.createTempSync('kira_test');
  final db = await AppDb.open(path: '${_dbDir!.path}/t${_dbCount++}.db');
  return AppState.load(db: db, capture: capture ?? FakeCapture(), aiClient: ai);
}

/// Reopens the same database, as when the app is closed and opened again.
Future<AppState> reopen(AppState s, {FakeCapture? capture}) =>
    AppState.load(db: s.db, capture: capture ?? FakeCapture());

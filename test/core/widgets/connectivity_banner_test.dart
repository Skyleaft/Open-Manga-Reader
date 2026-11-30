import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_manga_reader/core/network/sync_service.dart';
import 'package:my_manga_reader/core/services/network_status_service.dart';
import 'package:my_manga_reader/core/widgets/connectivity_banner.dart';

class FakeHiveBox implements Box<dynamic> {
  final Map<dynamic, dynamic> _data = {};

  @override
  bool get isEmpty => _data.isEmpty;

  @override
  int get length => _data.length;

  @override
  Iterable<dynamic> get values => _data.values;

  @override
  Map<dynamic, dynamic> toMap() => Map<dynamic, dynamic>.from(_data);

  @override
  Future<void> put(dynamic key, dynamic value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(dynamic key) async {
    _data.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class MockConnectivity implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      const [ConnectivityResult.wifi];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ConnectivityBanner Widget Tests', () {
    testWidgets('transitions seamlessly from hidden -> offline -> back online -> hidden', (tester) async {
      final box = FakeHiveBox();
      final network = NetworkStatusService(
        connectivity: MockConnectivity(),
        reachabilityProbe: () async => true,
      );
      final sync = SyncService(
        syncBox: box,
        networkStatusService: network,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConnectivityBanner(
              networkService: network,
              syncService: sync,
            ),
          ),
        ),
      );

      // Initially online and hidden
      expect(find.text('No internet connection'), findsNothing);
      expect(find.text('Back online'), findsNothing);

      // Drop offline with a pending action
      await sync.enqueueAction('library_add', {'mangaId': 'm1'});
      network.reportNetworkError();
      await tester.pumpAndSettle();

      expect(find.text('No internet • 1 pending'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Restore online
      network.reportNetworkSuccess();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Back online'), findsOneWidget);

      // Auto-hides after 2.6s
      await tester.pump(const Duration(milliseconds: 2800));
      await tester.pumpAndSettle();

      expect(find.text('Back online'), findsNothing);

      sync.dispose();
      network.dispose();
    });
  });
}

import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:my_manga_reader/core/services/network_status_service.dart';

class MockConnectivity implements Connectivity {
  final Stream<List<ConnectivityResult>> _stream;
  List<ConnectivityResult> currentResults;

  MockConnectivity({
    required Stream<List<ConnectivityResult>> stream,
    List<ConnectivityResult> initial = const [ConnectivityResult.wifi],
  })  : _stream = stream,
        currentResults = initial;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => _stream;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => currentResults;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('NetworkStatusService Tests', () {
    test('reportNetworkError and reportNetworkSuccess update isOnlineNotifier', () {
      final service = NetworkStatusService(
        connectivity: MockConnectivity(stream: const Stream.empty()),
        reachabilityProbe: () async => true,
      );

      expect(service.isOnline, isTrue);

      service.reportNetworkError();
      expect(service.isOnline, isFalse);

      service.reportNetworkSuccess();
      expect(service.isOnline, isTrue);

      service.dispose();
    });

    test('onStatusChange emits boolean values on status change', () async {
      final service = NetworkStatusService(
        connectivity: MockConnectivity(stream: const Stream.empty()),
        reachabilityProbe: () async => true,
      );

      final transitions = <bool>[];
      service.onStatusChange.listen((status) => transitions.add(status));

      service.reportNetworkError();
      service.reportNetworkSuccess();
      service.reportNetworkError();

      await Future.delayed(const Duration(milliseconds: 20));

      expect(transitions, [false, true, false]);
      service.dispose();
    });

    test('debounces transient hardware drop during wifi-to-cellular handoff', () async {
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      final mockConn = MockConnectivity(
        stream: controller.stream,
        initial: const [ConnectivityResult.wifi],
      );

      final service = NetworkStatusService(
        connectivity: mockConn,
        reachabilityProbe: () async => true,
        offlineDebounce: const Duration(milliseconds: 80),
      );
      await service.init();

      final transitions = <bool>[];
      service.onStatusChange.listen(transitions.add);

      // Simulate brief drop then immediate cellular reconnect within debounce window
      mockConn.currentResults = [ConnectivityResult.none];
      controller.add([ConnectivityResult.none]);
      await Future.delayed(const Duration(milliseconds: 25));

      mockConn.currentResults = [ConnectivityResult.mobile];
      controller.add([ConnectivityResult.mobile]);
      await Future.delayed(const Duration(milliseconds: 100));

      expect(service.isOnline, isTrue);
      expect(transitions, isEmpty);

      await controller.close();
      service.dispose();
    });

    test('transitions offline after sustained drop and recovers on transport restore', () async {
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      final mockConn = MockConnectivity(
        stream: controller.stream,
        initial: const [ConnectivityResult.wifi],
      );

      bool reachable = true;
      final service = NetworkStatusService(
        connectivity: mockConn,
        reachabilityProbe: () async => reachable,
        offlineDebounce: const Duration(milliseconds: 40),
      );
      await service.init();

      final transitions = <bool>[];
      service.onStatusChange.listen(transitions.add);

      // Sustained offline
      mockConn.currentResults = [ConnectivityResult.none];
      reachable = false;
      controller.add([ConnectivityResult.none]);
      await Future.delayed(const Duration(milliseconds: 80));

      expect(service.isOnline, isFalse);

      // Restore wifi + reachability
      mockConn.currentResults = [ConnectivityResult.wifi];
      reachable = true;
      controller.add([ConnectivityResult.wifi]);
      await Future.delayed(const Duration(milliseconds: 30));

      expect(service.isOnline, isTrue);
      expect(transitions, [false, true]);

      await controller.close();
      service.dispose();
    });
  });
}

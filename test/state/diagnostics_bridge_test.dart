import 'package:flutter_test/flutter_test.dart';
import 'package:jadewell_flutter_app/state/diagnostics_bridge.dart';

void main() {
  test('analytics buckets', () {
    expect([0, 1, 2, 3, 6, 7, 29, 30, 400].map(streakBucket), ['0', '1-2', '1-2', '3-6', '3-6', '7-29', '7-29', '30+', '30+']);
    expect([0, 1, 4, 5, 19, 20, 99, 100].map(clearsBucket), ['0', '1-4', '1-4', '5-19', '5-19', '20-99', '20-99', '100+']);
  });
}

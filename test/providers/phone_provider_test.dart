import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/models/phone_order.dart';
import 'package:ghosthub/providers/phone_provider.dart';
import 'package:ghosthub/services/api_exception.dart';
import 'package:ghosthub/services/phone_client.dart';

PhoneOrder _number(
  String id, [
  PhoneOrderStatus status = PhoneOrderStatus.waiting,
  String? code,
]) =>
    PhoneOrder(id: id, number: '+1$id', status: status, code: code);

class _FakeClient implements PhoneClient {
  List<PhoneOffer> offers = const [
    PhoneOffer(productId: 'cheap', maxCents: 2),
    PhoneOffer(productId: 'dear', maxCents: 90),
  ];
  List<PhoneOrder> orders = [];
  final ordered = <(String product, String key)>[];
  final cancelled = <String>[];
  Object? orderError;
  Object? cancelError;
  int checks = 0;

  @override
  Future<List<PhoneOffer>> getOffers() async => offers;

  @override
  Future<List<PhoneOrder>> getOrders() async {
    checks++;
    return orders;
  }

  @override
  Future<PhoneOrder> order(PhoneOffer offer, String idempotencyKey) async {
    ordered.add((offer.productId, idempotencyKey));
    if (orderError != null) throw orderError!;
    final order = _number('${ordered.length}');
    orders = [order, ...orders];
    return order;
  }

  @override
  Future<void> cancel(PhoneOrder order) async {
    if (cancelError != null) throw cancelError!;
    cancelled.add(order.id);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeClient first;
  late _FakeClient second;
  late PhoneNotifier notifier;

  PhoneNotifier create() => PhoneNotifier({'one': first, 'two': second});
  List<String> shown() => [
        for (final order in notifier.state.orders) order.number,
      ];

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    first = _FakeClient();
    second = _FakeClient();
    notifier = create();
  });
  tearDown(() => notifier.dispose());

  test('orders one cheap number at the first service', () async {
    expect((await notifier.generate())!.number, '+11');
    expect(first.ordered.single.$1, 'cheap');
    expect(second.ordered, isEmpty);
    expect(shown(), ['+11']);
  });

  test('never pays more than the limit', () async {
    first.offers = second.offers = const [
      PhoneOffer(productId: 'dear', maxCents: 11),
    ];
    expect(await notifier.generate(), isNull);
    expect(notifier.state.error, contains('No number is available'));
    expect([...first.ordered, ...second.ordered], isEmpty);
  });

  test('tries other countries, then the other service', () async {
    first.offers = [
      for (var i = 0; i < 9; i++) PhoneOffer(productId: '$i', maxCents: 1),
    ];
    first.orderError = const NoNumberException();
    expect(await notifier.generate(), isNotNull);
    expect(first.ordered.map((order) => order.$1).toSet(), hasLength(3));
    expect(second.ordered, hasLength(1));
  });

  test('explains when neither service has money left', () async {
    first.orderError = second.orderError = const ApiException('No money left');
    expect(await notifier.generate(), isNull);
    expect(first.ordered, hasLength(1));
    expect(notifier.state.error, 'No money left');
    expect(notifier.state.isOrdering, isFalse);
  });

  test('repeats an unconfirmed order before it makes another', () async {
    first.orderError = const OrderUncertainException();
    expect(await notifier.generate(), isNull);
    expect(notifier.state.error, contains('did not confirm'));
    expect(second.ordered, isEmpty);

    first.orderError = null;
    expect(await notifier.generate(), isNotNull);
    expect(first.ordered, hasLength(2));
    expect(first.ordered[1], first.ordered[0]);

    await notifier.generate();
    expect(first.ordered[2].$2, isNot(first.ordered[0].$2));
  });

  test('shows only numbers of this device, also after a restart', () async {
    first.orders = [_number('9', PhoneOrderStatus.received, '1111')];
    await notifier.refresh();
    expect(first.checks, 0);
    await notifier.generate();
    await notifier.refresh();
    expect(shown(), ['+11']);

    notifier.dispose();
    notifier = create();
    await notifier.refresh();
    expect(shown(), ['+11']);
  });

  test('keeps the numbers ordered with version 1.8.0', () async {
    FlutterSecureStorage.setMockInitialValues({
      'phone_titles': '{"one/9":"Acme, United Kingdom"}',
    });
    first.orders = [_number('9', PhoneOrderStatus.received, '1111')];
    await notifier.refresh();
    expect(shown(), ['+19']);
  });

  test('gives a waiting number back when a new one replaces it', () async {
    await notifier.generate();
    await notifier.generate();
    await pumpEventQueue();
    expect(first.cancelled, ['1']);
    expect(shown(), ['+12']);

    // One that cannot be given back yet may still receive its message.
    first.cancelError = const ApiException('Too early');
    await notifier.generate();
    await pumpEventQueue();
    expect(shown(), ['+13', '+12']);
  });

  testWidgets('checks for messages only while a number waits', (tester) async {
    await notifier.generate();
    first.orders = [_number('1', PhoneOrderStatus.received, '4821')];
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(notifier.state.orders.single.code, '4821');
    final checks = first.checks;
    await tester.pump(const Duration(minutes: 1));
    expect(first.checks, checks);
  });

  testWidgets('pauses while the app is hidden', (tester) async {
    await notifier.generate();
    notifier.setForeground(false);
    final checks = first.checks;
    await tester.pump(const Duration(minutes: 1));
    expect(first.checks, checks);
    notifier.setForeground(true);
    await tester.pump();
    expect(first.checks, greaterThan(checks));
    notifier.setForeground(false);
  });
}

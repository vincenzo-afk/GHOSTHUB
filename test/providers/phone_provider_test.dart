import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghosthub/config/app_config.dart';
import 'package:ghosthub/models/phone_order.dart';
import 'package:ghosthub/providers/api_key_provider.dart';
import 'package:ghosthub/providers/phone_provider.dart';
import 'package:ghosthub/services/api_exception.dart';
import 'package:ghosthub/services/phone_client.dart';

const _country = PhoneOption(id: '1', name: 'United States');
const _acme = PhoneOption(id: '9', name: 'Acme');
const _quote =
    PhoneQuote(productId: '9', country: _country, service: _acme, maxCents: 24);

class _FakeClient implements PhoneClient {
  List<PhoneOrder> orders = [];
  final keys = <String>[];
  Object? orderError;
  int checks = 0;

  @override
  Future<String> getBalance() async => '5.00';

  @override
  Future<List<PhoneOrder>> getOrders() async {
    checks++;
    return orders;
  }

  @override
  Future<PhoneOrder> order(PhoneQuote quote, String idempotencyKey) async {
    keys.add(idempotencyKey);
    if (orderError != null) throw orderError!;
    final order = PhoneOrder(
      id: 'A',
      number: '+1415',
      title: quote.title,
      status: PhoneOrderStatus.waiting,
    );
    // Some services do not say later what a number was ordered for.
    orders = [order.withTitle('')];
    return order;
  }

  @override
  Future<void> cancel(PhoneOrder order) async => orders = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeClient client;
  late PhoneNotifier notifier;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    client = _FakeClient();
    notifier = PhoneNotifier(client, KeyedService.smsCode);
  });

  testWidgets('checks for messages only while a number waits', (tester) async {
    await notifier.order(_quote);
    await tester.pump();
    expect(notifier.state.balance, '5.00');
    expect(notifier.state.orders.single.title, 'Acme, United States');

    client.orders = [
      const PhoneOrder(
        id: 'A',
        number: '+1415',
        title: '',
        status: PhoneOrderStatus.received,
        code: '4821',
      ),
    ];
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(notifier.state.orders.single.code, '4821');
    expect(notifier.state.orders.single.title, 'Acme, United States');

    final checks = client.checks;
    await tester.pump(const Duration(minutes: 1));
    expect(client.checks, checks);
    notifier.dispose();
  });

  testWidgets('pauses while the app is hidden', (tester) async {
    await notifier.order(_quote);
    await tester.pump();
    notifier.setForeground(false);
    final checks = client.checks;
    await tester.pump(const Duration(minutes: 1));
    expect(client.checks, checks);
    notifier.setForeground(true);
    await tester.pump();
    expect(client.checks, greaterThan(checks));
    notifier.dispose();
  });

  test('uses a new key unless the last outcome is unknown', () async {
    client.orderError = const OrderUncertainException();
    expect(await notifier.order(_quote), isNull);
    expect(notifier.state.error, contains('did not confirm'));
    expect(notifier.state.isOrdering, isFalse);

    client.orderError = const ApiException('Out of stock');
    expect(await notifier.order(_quote), isNull);
    expect(client.keys[1], client.keys[0]);

    client.orderError = null;
    expect(await notifier.order(_quote), isNotNull);
    expect(client.keys[2], isNot(client.keys[0]));
    notifier.dispose();
  });

  test('hides the numbers of others on a shared account', () async {
    final none = AppConfig.builtInKeys;
    AppConfig.builtInKeys = const {AppConfig.smsCodeKeyKey: 'shared'};
    addTearDown(() => AppConfig.builtInKeys = none);
    const other = PhoneOrder(
      id: 'B',
      number: '+1999',
      title: '',
      status: PhoneOrderStatus.received,
      code: '1111',
    );

    client.orders = [other];
    await notifier.refresh();
    expect(notifier.state.orders, isEmpty);

    await notifier.order(_quote);
    await pumpEventQueue();
    client.orders = [...client.orders, other];
    await notifier.refresh();
    expect(notifier.state.orders.single.id, 'A');
    notifier.dispose();

    // It is still known after a restart.
    final restarted = PhoneNotifier(client, KeyedService.smsCode);
    await restarted.refresh();
    expect(restarted.state.orders.single.id, 'A');
    restarted.dispose();
  });

  test('removes a cancelled number', () async {
    final order = await notifier.order(_quote);
    await pumpEventQueue();
    expect(await notifier.cancel(order!), isTrue);
    expect(notifier.state.orders, isEmpty);
    notifier.dispose();
  });
}

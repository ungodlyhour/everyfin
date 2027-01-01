import 'package:core/core.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fakes.dart';

const _kim = Account(serverId: 's1', serverName: 'Home', userId: 'kim', userName: 'Kim', token: null, imageTag: 'old');

void main() {
  SignInOffer newSut(Map<String, Object?> answers, {Account? person}) => SignInOffer(
    ServerInfo(id: 's1', name: 'Home', version: '12.4.0', baseUrl: Uri.parse('http://server')),
    client: FakeServer(answers).client(token: null),
    accounts: AccountStore(MemoryStore()),
    logger: MemoryLogger(),
    person: person,
  );

  Future<List<String?>?> namesOf(SignInOffer sut) async =>
      (await sut.getPeople())?.map((person) => person.name).toList();

  const people = [
    {'Id': 'amy', 'Name': 'Amy'},
    {'Id': 'kim', 'Name': 'Kim Lee'},
  ];

  test('has whoever was here before first, as the server knows them by now', () async {
    expect(await namesOf(newSut({'GET /Users/Public': people}, person: _kim)), ['Kim Lee', 'Amy']);
  });

  test('has them also where the server shows nobody', () async {
    final sut = newSut({'GET /Users/Public': const <Object>[]}, person: _kim);

    expect(await namesOf(sut), ['Kim']);
    expect(sut.returning?.primaryImageTag, 'old');
  });

  test('says nothing of people while the server does not', () async {
    expect(await newSut({'GET /Users/Public': 500}).getPeople(), isNull);
  });

  test('has a code until the server says that it has none, and no notice without an answer', () async {
    expect(await newSut({'GET /QuickConnect/Enabled': 500}).hasCode(), isTrue);
    expect(await newSut({'GET /QuickConnect/Enabled': false}).hasCode(), isFalse);
    expect(await newSut({'GET /Branding/Configuration': 500}).getNotice(), '');
  });

  test('reads a number in two groups', () => expect(groupCode('482913'), '482 913'));
}

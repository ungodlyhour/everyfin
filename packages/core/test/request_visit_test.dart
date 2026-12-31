import 'package:core/core.dart';
import 'package:test/test.dart';

import 'requests_test.dart';

void main() {
  const page = 'GET /api/v1/movie/9';

  Future<({RequestVisit sut, Requests requests, Map<String, Object?> answers})> open() async {
    final (:server, sut: requests, connection: _, logger: _) = newContext({
      page: newTitle(9, status: 2, requests: [newRequest(1)]),
    }, permissions: 2);
    final facts = await requests.getFacts(newOutside(9));
    final RequestEntry entry = (request: facts.title.normal.requests.single, report: facts.title.normal);
    return (sut: RequestVisit(newOutside(9), entry, requests), requests: requests, answers: server.answers);
  }

  test('what waits can be decided, with the name that its page has', () async {
    final (:sut, requests: _, answers: _) = await open();
    expect(sut.isOver, isFalse);
    await sut.load();
    expect((sut.isOver, sut.item.name), (false, 'Title 9'));
  });

  test('it is over once somebody else has decided it', () async {
    final (:sut, :requests, :answers) = await open();
    final opened = sut.entry.request;
    answers[page] = newTitle(9, status: 3, requests: [newRequest(1, status: 2)]);
    await sut.load();
    expect((sut.isOver, sut.entry.request.status), (true, RequestStatus.approved));
    expect(requests.isSettled(opened), isTrue);
  });

  test('it is over once the service does not have it any more', () async {
    final (:sut, requests: _, :answers) = await open();
    answers[page] = newTitle(9);
    await sut.load();
    expect(sut.isOver, isTrue);
  });
}

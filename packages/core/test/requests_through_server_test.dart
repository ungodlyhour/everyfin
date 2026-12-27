import 'package:test/test.dart';

import 'requests_test.dart' as requests;

/// All that holds for somebody who is signed in to the service has to hold for whoever our server asks it for.
void main() {
  // A browser runs all tests as one program, and the others are not to find it like this.
  setUp(() => requests.isUpToServer = true);
  tearDown(() => requests.isUpToServer = false);
  requests.main();
}

import 'requests_test.dart' as requests;

/// All that holds for somebody who is signed in to the service has to hold for whoever our server asks it for.
void main() {
  requests.isUpToServer = true;
  requests.main();
}

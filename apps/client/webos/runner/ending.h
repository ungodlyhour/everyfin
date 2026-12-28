#pragma once

/// From now on the TV can end the app by a signal, which is all that it does when somebody closes the app in the middle
/// of a film. The main thread wakes up from `WaitForWork` then. A second signal ends the app at once, so that one that
/// hangs can still be ended.
void FollowEnd();

bool IsToldToEnd();

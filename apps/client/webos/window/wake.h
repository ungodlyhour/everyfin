#pragma once

namespace flutter {

/// Ends the waiting of the main thread, which has nothing to do between two events. Any thread may ring.
class Wake {
 public:
  static Wake& Get();

  void Ring();
  void Clear();
  /// Can be read from `Ring` to `Clear`.
  int file() const { return file_; }

 private:
  Wake();

  const int file_;
};

}  // namespace flutter

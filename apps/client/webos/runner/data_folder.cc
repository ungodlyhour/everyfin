#include "data_folder.h"

#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstdio>
#include <cstdlib>

namespace {

/// With everything above it. Whoever else is on the TV has no business in there.
void Make(const std::string& folder) {
  for (size_t end = folder.find('/', 1); end != std::string::npos; end = folder.find('/', end + 1)) {
    mkdir(folder.substr(0, end).c_str(), S_IRWXU | S_IRGRP | S_IXGRP | S_IROTH | S_IXOTH);
  }
  mkdir(folder.c_str(), S_IRWXU);
}

bool HasSomething(const std::string& folder) {
  DIR* open = opendir(folder.c_str());
  if (!open) {
    return false;
  }

  int count = 0;
  // Every folder has itself and the one above in it.
  while (count <= 2 && readdir(open)) {
    count++;
  }
  closedir(open);
  return count > 2;
}

/// By trying it: some places say yes and are full or only for reading.
bool TakesFiles(const std::string& folder) {
  std::string name = folder + "/try.XXXXXX";
  const int file = mkstemp(name.data());
  if (file < 0) {
    return false;
  }

  const bool is_written = write(file, "x", 1) == 1;
  close(file);
  unlink(name.c_str());
  return is_written;
}

}  // namespace

std::string FindDataFolder(const std::vector<std::string>& places) {
  for (const auto& place : places) {
    if (HasSomething(place) && TakesFiles(place)) {
      return place;
    }
  }
  for (const auto& place : places) {
    Make(place);
    if (TakesFiles(place)) {
      return place;
    }

    // Nothing stays behind of the ones that are of no use.
    rmdir(place.c_str());
    fprintf(stderr, "No data can be kept in %s\n", place.c_str());
  }
  return places.front();
}

std::vector<std::string> GetDataPlaces(const std::string& folder, const std::string& id) {
  return {
      // Where LG's own engine has it, so what was there before this one is found.
      folder + "/appdata/.data",
      // Outside of developer mode an app may only write to the first of these, and in it only to the second.
      "/media/internal/." + id,
      "/media/developer/." + id,
      // Gone once the TV is really off, and still better than an app that does not start.
      "/tmp/." + id,
  };
}

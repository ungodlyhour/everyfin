// Runs from a private folder beside the download. Outlives Dart and the last open DLL of the old copy.
#include <windows.h>

#include <bcrypt.h>
#include <winver.h>

#include <cstdlib>
#include <filesystem>
#include <string>
#include <vector>

namespace {

using std::filesystem::path;

bool tell(const std::string& text) {
  DWORD sent = 0;
  return WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), text.data(), static_cast<DWORD>(text.size()), &sent, nullptr) &&
         sent == text.size();
}

// Read through the handle that keeps everybody else from changing or replacing the file.
std::string checksum(HANDLE file) {
  BCRYPT_HASH_HANDLE hash;
  if (BCryptCreateHash(BCRYPT_SHA256_ALG_HANDLE, &hash, nullptr, 0, nullptr, 0, 0) != 0) {
    return {};
  }
  BYTE buffer[65536];
  DWORD read = 0;
  while (ReadFile(file, buffer, sizeof(buffer), &read, nullptr)) {
    if (read == 0) {
      BYTE digest[32];
      if (BCryptFinishHash(hash, digest, sizeof(digest), 0) != 0) {
        break;
      }
      constexpr char digits[] = "0123456789abcdef";
      std::string sum;
      for (BYTE byte : digest) {
        sum += digits[byte >> 4];
        sum += digits[byte & 15];
      }
      BCryptDestroyHash(hash);
      return sum;
    }
    if (BCryptHashData(hash, buffer, read, 0) != 0) {
      break;
    }
  }
  BCryptDestroyHash(hash);
  return {};
}

// The binary version and the name that installer.iss gives only to Setup, even when the download was renamed.
std::string identity(const path& setup) {
  DWORD ignored;
  const DWORD size = GetFileVersionInfoSize(setup.c_str(), &ignored);
  std::vector<BYTE> info(size);
  void* value;
  UINT length;
  if (!size || !GetFileVersionInfo(setup.c_str(), 0, size, info.data()) ||
      !VerQueryValue(info.data(), L"\\", &value, &length) || length < sizeof(VS_FIXEDFILEINFO)) {
    return {};
  }
  const auto& version = *static_cast<VS_FIXEDFILEINFO*>(value);
  if (LOWORD(version.dwFileVersionLS) != 0 ||
      !VerQueryValue(info.data(), L"\\VarFileInfo\\Translation", &value, &length) || length < 4) {
    return {};
  }
  const auto language = static_cast<WORD*>(value);
  wchar_t key[80];
  swprintf_s(key, L"\\StringFileInfo\\%04x%04x\\OriginalFilename", language[0], language[1]);
  if (!VerQueryValue(info.data(), key, &value, &length) || !length) {
    return {};
  }
  std::wstring name(static_cast<wchar_t*>(value), length);
  while (!name.empty() && (name.back() == L'\0' || name.back() == L' ')) {
    name.pop_back();
  }
  return std::to_string(HIWORD(version.dwFileVersionMS)) + "." + std::to_string(LOWORD(version.dwFileVersionMS)) + "." +
         std::to_string(HIWORD(version.dwFileVersionLS)) + " " + path(name).u8string();
}

HANDLE start(const path& program, const std::wstring& arguments, HANDLE job = nullptr) {
  STARTUPINFO wish = {sizeof(wish)};
  PROCESS_INFORMATION made;
  std::wstring line = L"\"" + program.wstring() + L"\" " + arguments;
  if (!CreateProcess(program.c_str(), line.data(), nullptr, nullptr, FALSE, job ? CREATE_SUSPENDED : 0, nullptr,
                     program.parent_path().c_str(), &wish, &made)) {
    return nullptr;
  }
  // The loader must belong to the job before it can start the process that actually installs the files.
  if (job && (!AssignProcessToJobObject(job, made.hProcess) || ResumeThread(made.hThread) == MAXDWORD)) {
    TerminateProcess(made.hProcess, EXIT_FAILURE);
    WaitForSingleObject(made.hProcess, INFINITE);
    CloseHandle(made.hProcess);
    made.hProcess = nullptr;
  }
  CloseHandle(made.hThread);
  return made.hProcess;
}

bool install(const path& folder) {
  HANDLE job = CreateJobObject(nullptr, nullptr);
  if (!job) {
    return false;
  }
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {};
  limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  if (!SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, sizeof(limits))) {
    CloseHandle(job);
    return false;
  }
  const auto loader = start(folder / L"setup.exe",
                            L"/SP- /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /NOCLOSEAPPLICATIONS "
                            L"/NORESTARTAPPLICATIONS /DIR=\"" +
                                folder.parent_path().wstring() + L"\" /UPDATE=" + folder.filename().wstring(),
                            job);
  if (!loader) {
    CloseHandle(job);
    return false;
  }
  WaitForSingleObject(loader, INFINITE);
  // Even a dead loader can leave Setup unpacking. A job handle itself is not signalled on ordinary exit.
  for (;;) {
    JOBOBJECT_BASIC_ACCOUNTING_INFORMATION counts;
    if (!QueryInformationJobObject(job, JobObjectBasicAccountingInformation, &counts, sizeof(counts), nullptr)) {
      // Leave repair to sign-in if we cannot prove that all writes have stopped.
      ExitProcess(EXIT_FAILURE);
    }
    if (counts.ActiveProcesses == 0) {
      break;
    }
    Sleep(50);
  }
  DWORD code;
  const bool installed = GetExitCodeProcess(loader, &code) && code == EXIT_SUCCESS;
  CloseHandle(loader);
  CloseHandle(job);
  return installed;
}

// Windows removes a RunOnce value beginning with ! after running it. A second interruption can leave it
// in place for another sign-in. The command has to fit even on a PC that allows longer file names.
constexpr wchar_t kRunOnce[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\RunOnce";
constexpr wchar_t kPrefix[] = L".everyfin-update-";

bool arrange_repair(const path& folder, const std::wstring& name) {
  const std::wstring command = L"\"" + (folder / L"everyfin-update.exe").wstring() + L"\" --repair";
  HKEY key;
  if (command.size() >= MAX_PATH ||
      RegCreateKeyEx(HKEY_CURRENT_USER, kRunOnce, 0, nullptr, 0, KEY_SET_VALUE | KEY_QUERY_VALUE, nullptr, &key,
                     nullptr) != ERROR_SUCCESS) {
    return false;
  }
  const DWORD bytes = static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t));
  bool saved = RegSetValueEx(key, name.c_str(), 0, REG_SZ, reinterpret_cast<const BYTE*>(command.c_str()), bytes) ==
               ERROR_SUCCESS;
  if (saved && RegFlushKey(key) != ERROR_SUCCESS) {
    RegDeleteValue(key, name.c_str());
    saved = false;
  }
  RegCloseKey(key);
  return saved;
}

bool move_entry(const path& from, const path& to, bool optional = false) {
  return MoveFileEx(from.c_str(), to.c_str(), MOVEFILE_WRITE_THROUGH) ||
         (optional && GetLastError() == ERROR_FILE_NOT_FOUND);
}

// The same entries as InstallDelete, plus the program. Either side may be only partly there.
// Take the executable away first, and put it back last, so a shortcut cannot open half a copy.
bool move_program(const path& from, const path& to, bool restoring) {
  std::vector<path> names = {L"data", L"licences"};
  WIN32_FIND_DATA entry;
  HANDLE search = FindFirstFile((from / L"*.dll").c_str(), &entry);
  if (search == INVALID_HANDLE_VALUE) {
    if (GetLastError() != ERROR_FILE_NOT_FOUND) {
      return false;
    }
  } else {
    do {
      if (!(entry.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)) {
        names.emplace_back(entry.cFileName);
      }
    } while (FindNextFile(search, &entry));
    const bool complete = GetLastError() == ERROR_NO_MORE_FILES;
    FindClose(search);
    if (!complete) {
      return false;
    }
  }

  names.insert(restoring ? names.end() : names.begin(), L"everyfin.exe");
  for (const auto& name : names) {
    if (!move_entry(from / name, to / name, true)) {
      return false;
    }
  }
  return true;
}

bool repair(const path& folder) {
  const path marker = folder / L"restoring";
  if (GetFileAttributes(marker.c_str()) == INVALID_FILE_ATTRIBUTES) {
    return GetLastError() == ERROR_FILE_NOT_FOUND;
  }

  const path app = folder.parent_path();
  const path previous = folder / L"previous";
  const path installing = folder / L"installing";
  // Only this name means that *all* old files have gone aside. Until it changes back, anything in the
  // installation is new. Afterwards, move only what is still in the backup, never overwriting a file.
  if (GetFileAttributes(installing.c_str()) != INVALID_FILE_ATTRIBUTES) {
    if (!move_program(app, folder / L"failed", false) || !move_entry(installing, previous)) {
      return false;
    }
  } else if (GetLastError() != ERROR_FILE_NOT_FOUND) {
    return false;
  }
  return move_program(previous, app, true) && DeleteFile(marker.c_str());
}

bool replace(const path& folder) {
  const path app = folder.parent_path();
  const path previous = folder / L"previous";
  const path marker = folder / L"restoring";
  const auto name = L"!" APPLICATION_ID L".repair." + folder.filename().wstring().substr(wcslen(kPrefix));
  if (!CreateDirectory(previous.c_str(), nullptr) || !CreateDirectory((folder / L"failed").c_str(), nullptr) ||
      !arrange_repair(folder, name)) {
    return true;  // Nothing has moved. Reopen the earlier version.
  }
  HANDLE flag = CreateFile(marker.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_FLAG_WRITE_THROUGH, nullptr);
  if (flag != INVALID_HANDLE_VALUE) {
    CloseHandle(flag);
    const bool installed = move_program(app, previous, false) && move_entry(previous, folder / L"installing") &&
                           install(folder) && DeleteFile(marker.c_str());
    if (!installed && !repair(folder)) {
      return false;  // Keep both the files and RunOnce.
    }
  }
  RegDeleteKeyValue(HKEY_CURRENT_USER, kRunOnce, name.c_str());
  return true;
}

bool take_turn(HANDLE turn, DWORD wait) {
  const DWORD result = WaitForSingleObject(turn, wait);
  return result == WAIT_OBJECT_0 || result == WAIT_ABANDONED;
}

}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, wchar_t*, int) {
  SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_APPLICATION_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (__argc != 2) {
    return EXIT_FAILURE;
  }
  wchar_t* program = nullptr;
  _get_wpgmptr(&program);
  const path folder = path(program).parent_path();
  if (folder.filename().wstring().rfind(kPrefix, 0) != 0) {
    return EXIT_FAILURE;
  }
  const auto turn = CreateMutex(nullptr, FALSE, APPLICATION_ID);
  if (wcscmp(__wargv[1], L"--repair") == 0) {
    return take_turn(turn, INFINITE) && repair(folder) ? EXIT_SUCCESS : EXIT_FAILURE;
  }
  const auto parent = OpenProcess(SYNCHRONIZE, FALSE, wcstoul(__wargv[1], nullptr, 10));
  if (!parent || !turn) {
    return EXIT_FAILURE;
  }

  const path setup = folder / L"setup.exe";
  HANDLE file = CreateFile(setup.c_str(), GENERIC_READ, FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                           FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
  BY_HANDLE_FILE_INFORMATION info;
  if (!GetFileInformationByHandle(file, &info) || (info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
    return EXIT_FAILURE;
  }
  const auto sum = checksum(file);
  const auto who = identity(setup);
  char command = 0;
  DWORD read = 0;
  if (sum.empty() || who.empty() || !tell(sum + " " + who + "\n") ||
      !ReadFile(GetStdHandle(STD_INPUT_HANDLE), &command, 1, &read, nullptr) || !read || command != '1' ||
      !tell("ready\n")) {
    return EXIT_FAILURE;
  }

  // Queue for the mutex as the old copy closes. Even after its window thread ends, wait for all its DLLs.
  if (!take_turn(turn, INFINITE) || WaitForSingleObject(parent, INFINITE) != WAIT_OBJECT_0) {
    return EXIT_FAILURE;
  }
  const bool can_open = replace(folder);
  CloseHandle(file);
  ReleaseMutex(turn);
  return can_open && start(folder.parent_path() / L"everyfin.exe", L"") ? EXIT_SUCCESS : EXIT_FAILURE;
}

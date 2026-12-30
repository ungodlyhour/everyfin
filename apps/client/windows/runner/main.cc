#include <shobjidl_core.h>
#include <windows.h>

#include <cstdlib>
#include <cstring>
#include <string>

#include "device.h"
#include "links.h"
#include "window.h"

namespace {

// Longer than a copy that is just closing may take.
constexpr DWORD kPatience = 10'000;
constexpr DWORD kStep = 50;
constexpr UINT kAnswerLimit = 1'000;

// Has the copy that runs open what this one was started with, if it was with an address.
void pass_on_address(HWND other) {
  std::string address = Links::FindAddress();
  if (address.empty()) {
    return;
  }

  COPYDATASTRUCT parcel = {0, static_cast<DWORD>(address.size()), address.data()};
  SendMessageTimeout(other, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&parcel), SMTO_ABORTIFHUNG, kAnswerLimit, nullptr);
}

// Has the copy that runs come to the front. Returns false when there is none yet, or it is about to go.
bool bring_other_forward() {
  HWND other = FindWindow(APPLICATION_ID, nullptr);
  if (other == nullptr) {
    return false;
  }

  // Only what someone just started may put a window in front of theirs, and may pass that on.
  DWORD process = 0;
  GetWindowThreadProcessId(other, &process);
  AllowSetForegroundWindow(process);
  DWORD_PTR is_shown = FALSE;
  SendMessageTimeout(other, Window::ShowMessage(), 0, 0, SMTO_ABORTIFHUNG, kAnswerLimit, &is_shown);
  if (is_shown) {
    pass_on_address(other);
  }
  return is_shown;
}

// Setup can replace the program between the loader mapping it and our very first instruction.
bool program_changed(const wchar_t* program) {
  HANDLE file = CreateFile(program, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
                           OPEN_EXISTING, 0, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return false;
  }
  BYTE page[4096];
  DWORD read;
  const bool found = ReadFile(file, page, sizeof(page), &read, nullptr) != FALSE;
  CloseHandle(file);
  IMAGE_DOS_HEADER dos;
  IMAGE_NT_HEADERS disk;
  if (!found || read < sizeof(dos) + sizeof(disk)) {
    return false;
  }
  std::memcpy(&dos, page, sizeof(dos));
  if (dos.e_magic != IMAGE_DOS_SIGNATURE || dos.e_lfanew < 0 ||
      static_cast<DWORD>(dos.e_lfanew) > read - sizeof(disk)) {
    return false;
  }
  std::memcpy(&disk, page + dos.e_lfanew, sizeof(disk));
  if (disk.Signature != IMAGE_NT_SIGNATURE || disk.OptionalHeader.Magic != IMAGE_NT_OPTIONAL_HDR_MAGIC) {
    return false;
  }

  const auto image = reinterpret_cast<const BYTE*>(GetModuleHandle(nullptr));
  const auto offset = reinterpret_cast<const IMAGE_DOS_HEADER*>(image)->e_lfanew;
  const auto loaded = reinterpret_cast<const IMAGE_NT_HEADERS*>(image + offset);
  return loaded->FileHeader.TimeDateStamp != disk.FileHeader.TimeDateStamp ||
         loaded->OptionalHeader.SizeOfImage != disk.OptionalHeader.SizeOfImage;
}

void start_current(const wchar_t* program) {
  std::wstring line = GetCommandLine();
  STARTUPINFO wish = {sizeof(wish)};
  PROCESS_INFORMATION made;
  if (CreateProcess(program, line.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &wish, &made)) {
    AllowSetForegroundWindow(made.dwProcessId);
    CloseHandle(made.hThread);
    CloseHandle(made.hProcess);
  }
}

// Whoever has this is the only copy of the app that this person runs. The system takes it back however that one ends.
bool become_only_copy() {
  HANDLE turn = CreateMutex(nullptr, FALSE, APPLICATION_ID);
  for (DWORD waited = 0; waited < kPatience; waited += kStep) {
    const DWORD result = WaitForSingleObject(turn, waited == 0 ? 0 : kStep);
    if (result == WAIT_OBJECT_0 || result == WAIT_ABANDONED) {
      wchar_t* program = nullptr;
      _get_wpgmptr(&program);
      if (!program_changed(program)) {
        return true;
      }
      ReleaseMutex(turn);
      start_current(program);
      return false;
    }
    if (result != WAIT_TIMEOUT || bring_other_forward()) {
      return false;
    }
  }
  return false;
}

}  // namespace

int WINAPI wWinMain(HINSTANCE, HINSTANCE, wchar_t*, int show) {
  // Libraries come from the folder of the app or from Windows, and never from wherever someone started it.
  SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_APPLICATION_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (!become_only_copy()) {
    return EXIT_SUCCESS;
  }

  // A package already has its own ID for the taskbar and media controls. Only the installer's shortcut needs ours.
  if (!is_packaged()) {
    SetCurrentProcessExplicitAppUserModelID(APPLICATION_ID);
  }
  // A browser is opened through this.
  if (FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE))) {
    return EXIT_FAILURE;
  }

  Window window(show);
  MSG message;
  while (GetMessage(&message, nullptr, 0, 0) > 0) {
    TranslateMessage(&message);
    DispatchMessage(&message);
  }
  window.End();
  return EXIT_SUCCESS;
}

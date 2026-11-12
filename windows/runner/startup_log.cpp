#include "startup_log.h"

#include <windows.h>

#include <cstdio>
#include <cstring>
#include <string>

namespace {

std::wstring GetLogPath() {
  wchar_t buffer[MAX_PATH] = {0};
  DWORD length = GetEnvironmentVariableW(L"LOCALAPPDATA", buffer, MAX_PATH);
  std::wstring base;
  if (length > 0 && length < MAX_PATH) {
    base.assign(buffer, length);
  } else {
    wchar_t temp[MAX_PATH] = {0};
    DWORD temp_length = GetTempPathW(MAX_PATH, temp);
    if (temp_length > 0) {
      base.assign(temp, temp_length);
    } else {
      base = L".";
    }
  }

  std::wstring directory = base + L"\\Movva";
  CreateDirectoryW(directory.c_str(), nullptr);
  return directory + L"\\startup_native.log";
}

}  // namespace

void LogStartup(const char* message) {
  SYSTEMTIME st;
  GetLocalTime(&st);

  char timestamp[40];
  sprintf_s(timestamp, sizeof(timestamp),
            "%04d-%02d-%02d %02d:%02d:%02d.%03d", st.wYear, st.wMonth, st.wDay,
            st.wHour, st.wMinute, st.wSecond, st.wMilliseconds);

  std::string line;
  line.reserve(64 + (message ? strlen(message) : 0));
  line += "[";
  line += timestamp;
  line += "] ";
  line += message ? message : "";
  line += "\r\n";

  OutputDebugStringA(line.c_str());

  std::wstring path = GetLogPath();
  HANDLE file = CreateFileW(path.c_str(), FILE_APPEND_DATA,
                            FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                            OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return;
  }

  DWORD written = 0;
  WriteFile(file, line.data(), static_cast<DWORD>(line.size()), &written,
            nullptr);
  CloseHandle(file);
}

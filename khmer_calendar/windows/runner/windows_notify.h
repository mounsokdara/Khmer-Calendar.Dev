#ifndef RUNNER_WINDOWS_NOTIFY_H_
#define RUNNER_WINDOWS_NOTIFY_H_

#include <string>

bool KhmerRegisterNotificationApp(
    const std::wstring& app_name,
    const std::wstring& aumid,
    const std::wstring& icon_path);

bool KhmerRunPowerShell(const std::wstring& script, std::wstring* error_out);

bool KhmerRegisterNotificationAppUtf8(const std::string& app_name,
                                      const std::string& aumid,
                                      const std::string& icon_path);
bool KhmerRunPowerShellUtf8(const std::string& script, std::string* error_out);

#endif

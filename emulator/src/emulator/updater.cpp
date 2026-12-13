// ------------------------------------------------------------------------------
//          updater.cpp - Emulator auto-update (issue #28)
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------
//
//  How it works:
//   1. Read IST_VERSION from emulator/src/include/emulator.hpp on main.
//   2. Compare it with the running build (semver precedence).
//   3. Download emulator/dist/emulator.exe into emulator.update.exe.
//   4. Rename the running exe to emulator.old.exe, move the new file in place
//      and start it. Windows allows renaming a running image, so no helper
//      executable or batch file is needed.
//
//  Only emulator.exe is replaced. SDL2.dll / discord_partner_sdk.dll change
//  very rarely and are loaded by the running process, so they are left alone.
// ------------------------------------------------------------------------------

#include "updater.hpp"
#include "emulator.hpp"
#include "semver.hpp"

#include <windows.h>
#include <winhttp.h>

#include <atomic>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <string>
#include <string_view>
#include <thread>

namespace {

const wchar_t* const kRepoHost    = L"raw.githubusercontent.com";
const wchar_t* const kVersionPath =
    L"/TheCawa/IST/main/emulator/src/include/emulator.hpp";
const wchar_t* const kExePath =
    L"/TheCawa/IST/main/emulator/dist/emulator.exe";

std::thread g_worker;
std::atomic<bool> g_worker_done{true};
std::atomic<bool> g_new_result{false};
std::atomic<int> g_status{static_cast<int>(UpdateStatus::Idle)};
std::mutex g_mutex;
std::string g_latest_version;
std::string g_detail;

UpdateStatus status_value(void) {
    return static_cast<UpdateStatus>(g_status.load());
}

void set_status(UpdateStatus status, const std::string& detail = std::string()) {
    std::lock_guard<std::mutex> lock(g_mutex);
    g_detail = detail;
    g_status.store(static_cast<int>(status));
}

void set_latest_version(const std::string& version) {
    std::lock_guard<std::mutex> lock(g_mutex);
    g_latest_version = version;
}

std::string executable_path(void) {
    char buf[MAX_PATH];
    DWORD len = GetModuleFileNameA(nullptr, buf, MAX_PATH);
    if (len == 0 || len >= MAX_PATH) return std::string();
    return std::string(buf, len);
}

std::string executable_dir(void) {
    std::string path = executable_path();
    size_t slash = path.find_last_of("\\/");
    if (slash == std::string::npos) return std::string(".");
    return path.substr(0, slash);
}

void finish_worker(void) {
    g_new_result.store(true);
    g_worker_done.store(true);
}

// -----------------------------------------------------------------------------
//  WinHTTP helpers
// -----------------------------------------------------------------------------
bool http_get(const std::wstring& host, const wchar_t* path,
              std::string& body, std::string& error) {
    body.clear();
    error.clear();

    HINTERNET session = WinHttpOpen(L"IST-Emulator-Updater/1.0",
                                    WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                                    WINHTTP_NO_PROXY_NAME,
                                    WINHTTP_NO_PROXY_BYPASS, 0);
    if (!session) {
        error = "WinHttpOpen failed";
        return false;
    }
    WinHttpSetTimeouts(session, 5000, 5000, 5000, 10000);

    HINTERNET connect = WinHttpConnect(session, host.c_str(),
                                       INTERNET_DEFAULT_HTTPS_PORT, 0);
    if (!connect) {
        WinHttpCloseHandle(session);
        error = "WinHttpConnect failed";
        return false;
    }

    HINTERNET request = WinHttpOpenRequest(connect, L"GET", path, nullptr,
                                           WINHTTP_NO_REFERER,
                                           WINHTTP_DEFAULT_ACCEPT_TYPES,
                                           WINHTTP_FLAG_SECURE);
    if (!request) {
        WinHttpCloseHandle(connect);
        WinHttpCloseHandle(session);
        error = "WinHttpOpenRequest failed";
        return false;
    }

    bool ok = false;
    do {
        if (!WinHttpSendRequest(request, WINHTTP_NO_ADDITIONAL_HEADERS, 0,
                                WINHTTP_NO_REQUEST_DATA, 0, 0, 0)) {
            error = "WinHttpSendRequest failed";
            break;
        }
        if (!WinHttpReceiveResponse(request, nullptr)) {
            error = "WinHttpReceiveResponse failed";
            break;
        }

        DWORD status = 0;
        DWORD status_size = sizeof(status);
        if (!WinHttpQueryHeaders(request,
                                 WINHTTP_QUERY_STATUS_CODE |
                                     WINHTTP_QUERY_FLAG_NUMBER,
                                 WINHTTP_HEADER_NAME_BY_INDEX, &status,
                                 &status_size, WINHTTP_NO_HEADER_INDEX)) {
            error = "WinHttpQueryHeaders failed";
            break;
        }
        if (status != 200) {
            error = "HTTP status " + std::to_string((unsigned long)status);
            break;
        }

        bool read_ok = true;
        for (;;) {
            DWORD available = 0;
            if (!WinHttpQueryDataAvailable(request, &available)) {
                error = "WinHttpQueryDataAvailable failed";
                read_ok = false;
                break;
            }
            if (available == 0) break;
            if (body.size() + available > 64u * 1024u * 1024u) {
                error = "response is too large";
                read_ok = false;
                break;
            }

            std::string chunk;
            chunk.resize(available);
            DWORD read = 0;
            if (!WinHttpReadData(request, &chunk[0], available, &read)) {
                error = "WinHttpReadData failed";
                read_ok = false;
                break;
            }
            if (read == 0) break;
            body.append(chunk.data(), read);
        }
        if (!read_ok) break;
        ok = true;
    } while (false);

    WinHttpCloseHandle(request);
    WinHttpCloseHandle(connect);
    WinHttpCloseHandle(session);
    return ok;
}

// -----------------------------------------------------------------------------
//  Version handling
// -----------------------------------------------------------------------------
std::string parse_version_from_header(const std::string& header) {
    // #define IST_VERSION "1.0.0-dev.5"
    size_t key = header.find("IST_VERSION");
    if (key == std::string::npos) return std::string();
    size_t quote = header.find('"', key);
    if (quote == std::string::npos) return std::string();
    size_t end = header.find('"', quote + 1);
    if (end == std::string::npos) return std::string();
    return header.substr(quote + 1, end - quote - 1);
}

bool version_is_newer(const std::string& remote, const std::string& local) {
    semver::version<> remote_version;
    semver::version<> local_version;

    bool remote_ok = static_cast<bool>(
        semver::parse(std::string_view(remote), remote_version));
    bool local_ok = static_cast<bool>(
        semver::parse(std::string_view(local), local_version));

    if (remote_ok && local_ok) return remote_version > local_version;
    return !remote.empty() && remote != local;
}

// -----------------------------------------------------------------------------
//  Workers
// -----------------------------------------------------------------------------
void check_worker(void) {
    std::string header;
    std::string error;
    if (!http_get(kRepoHost, kVersionPath, header, error)) {
        set_status(UpdateStatus::Error, error);
        finish_worker();
        return;
    }

    std::string latest = parse_version_from_header(header);
    if (latest.empty()) {
        set_status(UpdateStatus::Error, "version not found in repository");
        finish_worker();
        return;
    }

    set_latest_version(latest);
    if (version_is_newer(latest, IST_VERSION)) {
        set_status(UpdateStatus::Available);
    } else {
        set_status(UpdateStatus::UpToDate);
    }
    finish_worker();
}

void download_worker(void) {
    std::string data;
    std::string error;
    if (!http_get(kRepoHost, kExePath, data, error)) {
        set_status(UpdateStatus::Error, error);
        finish_worker();
        return;
    }

    // Sanity check: a Windows executable starts with "MZ".
    if (data.size() < 64u * 1024u || data[0] != 'M' || data[1] != 'Z') {
        set_status(UpdateStatus::Error, "downloaded file is not a valid executable");
        finish_worker();
        return;
    }

    std::string path = executable_dir() + "\\emulator.update.exe";
    FILE* f = fopen(path.c_str(), "wb");
    if (!f) {
        set_status(UpdateStatus::Error, "cannot create " + path);
        finish_worker();
        return;
    }
    size_t written = fwrite(data.data(), 1, data.size(), f);
    fclose(f);

    if (written != data.size()) {
        DeleteFileA(path.c_str());
        set_status(UpdateStatus::Error, "failed to write " + path);
        finish_worker();
        return;
    }

    set_status(UpdateStatus::Ready);
    finish_worker();
}

bool start_worker(void (*fn)(void)) {
    if (g_worker.joinable()) {
        if (!g_worker_done.load()) return false;
        g_worker.join();
    }
    g_worker_done.store(false);
    g_new_result.store(false);
    g_worker = std::thread(fn);
    return true;
}

} // namespace

void updater_cleanup_old_version(void) {
    std::string old_path = executable_dir() + "\\emulator.old.exe";
    DeleteFileA(old_path.c_str());
}

void updater_check_async(void) {
    if (updater_is_busy()) return;
    // Set the state before spawning: the worker may finish very quickly and
    // would otherwise be overwritten by a late "Checking" state.
    set_status(UpdateStatus::Checking);
    if (!start_worker(check_worker)) {
        set_status(UpdateStatus::Idle);
    }
}

void updater_download_async(void) {
    if (updater_is_busy()) return;
    if (status_value() != UpdateStatus::Available) return;
    set_status(UpdateStatus::Downloading);
    if (!start_worker(download_worker)) {
        set_status(UpdateStatus::Available);
    }
}

void updater_poll(void) {
    if (g_worker.joinable() && g_worker_done.load()) {
        g_worker.join();
    }
}

void updater_shutdown(void) {
    if (g_worker.joinable()) {
        g_worker.join();
    }
}

bool updater_consume_new_result(void) {
    return g_new_result.exchange(false);
}

UpdateStatus updater_status(void) {
    return status_value();
}

bool updater_is_busy(void) {
    UpdateStatus status = status_value();
    return status == UpdateStatus::Checking || status == UpdateStatus::Downloading;
}

const char* updater_latest_version(void) {
    static char buffer[64];
    std::lock_guard<std::mutex> lock(g_mutex);
    snprintf(buffer, sizeof(buffer), "%s", g_latest_version.c_str());
    return buffer;
}

const char* updater_status_detail(void) {
    static char buffer[512];
    std::lock_guard<std::mutex> lock(g_mutex);
    snprintf(buffer, sizeof(buffer), "%s", g_detail.c_str());
    return buffer;
}

bool updater_apply_and_restart(void) {
    if (status_value() != UpdateStatus::Ready) return false;

    std::string current = executable_path();
    std::string dir = executable_dir();
    if (current.empty()) return false;

    std::string download = dir + "\\emulator.update.exe";
    std::string backup = dir + "\\emulator.old.exe";

    // The previous image may still exist from an interrupted update.
    DeleteFileA(backup.c_str());

    if (!MoveFileA(current.c_str(), backup.c_str())) {
        set_status(UpdateStatus::Error, "cannot rename the running emulator.exe");
        return false;
    }
    if (!MoveFileA(download.c_str(), current.c_str())) {
        MoveFileA(backup.c_str(), current.c_str());
        set_status(UpdateStatus::Error, "cannot move the update into place");
        return false;
    }

    std::string command = "\"" + current + "\"";
    std::string workdir = dir;

    STARTUPINFOA startup;
    memset(&startup, 0, sizeof(startup));
    startup.cb = sizeof(startup);
    PROCESS_INFORMATION process;
    memset(&process, 0, sizeof(process));

    std::string mutable_command = command;
    BOOL started = CreateProcessA(current.c_str(), &mutable_command[0],
                                  nullptr, nullptr, FALSE, 0, nullptr,
                                  workdir.c_str(), &startup, &process);
    if (!started) {
        // Roll back so the user still has a working emulator.
        MoveFileA(current.c_str(), download.c_str());
        MoveFileA(backup.c_str(), current.c_str());
        set_status(UpdateStatus::Error, "cannot start the updated emulator");
        return false;
    }

    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
    return true;
}

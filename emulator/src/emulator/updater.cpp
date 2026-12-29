// ------------------------------------------------------------------------------
//          updater.cpp - Emulator auto-update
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
#include <bcrypt.h>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <string>
#include <string_view>
#include <thread>
#include <vector>

namespace {

const wchar_t* kRepoHost     = L"raw.githubusercontent.com";
const wchar_t* kManifestPath = L"/TheCawa/IST/main/emulator/dist/update.txt";
const wchar_t* kFileBase     = L"/TheCawa/IST/main/emulator/dist/";

struct ManifestFile { std::string path; unsigned long long size; std::string sha; };

std::thread g_worker;
std::atomic<bool> g_done_flag{true};
std::atomic<bool> g_new_result{false};
std::atomic<int>  g_status{static_cast<int>(UpdateStatus::Idle)};
std::atomic<int>  g_prog_done{0};
std::atomic<int>  g_prog_total{0};
std::mutex g_mutex;
std::string g_version, g_detail;
std::vector<ManifestFile> g_files;
std::vector<std::string>  g_staged;

UpdateStatus status_value() { return static_cast<UpdateStatus>(g_status.load()); }
void set_status(UpdateStatus s, const std::string& d = std::string()) {
    std::lock_guard<std::mutex> l(g_mutex); g_detail = d; g_status.store((int)s);
}
void set_version(const std::string& v) { std::lock_guard<std::mutex> l(g_mutex); g_version = v; }

std::string exe_path() {
    char b[MAX_PATH]; DWORD n = GetModuleFileNameA(nullptr, b, MAX_PATH);
    return (n == 0 || n >= MAX_PATH) ? std::string() : std::string(b, n);
}
std::string exe_dir() {
    std::string p = exe_path(); size_t s = p.find_last_of("\\/");
    return s == std::string::npos ? "." : p.substr(0, s);
}
std::string win_path(const std::string& rel) {
    std::string r = rel; for (char& c : r) if (c == '/') c = '\\';
    return exe_dir() + "\\" + r;
}
void finish() { g_new_result.store(true); g_done_flag.store(true); }

bool http_get(const std::wstring& host, const std::wstring& path, std::string& body, std::string& err) {
    body.clear(); err.clear();
    HINTERNET s = WinHttpOpen(L"IST-Updater/2.0", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
                              WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!s) { err = "WinHttpOpen failed"; return false; }
    WinHttpSetTimeouts(s, 5000, 5000, 5000, 30000);
    HINTERNET c = WinHttpConnect(s, host.c_str(), INTERNET_DEFAULT_HTTPS_PORT, 0);
    if (!c) { WinHttpCloseHandle(s); err = "WinHttpConnect failed"; return false; }
    HINTERNET r = WinHttpOpenRequest(c, L"GET", path.c_str(), nullptr, WINHTTP_NO_REFERER,
                                     WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE);
    if (!r) { WinHttpCloseHandle(c); WinHttpCloseHandle(s); err = "WinHttpOpenRequest failed"; return false; }
    bool ok = false;
    do {
        if (!WinHttpSendRequest(r, WINHTTP_NO_ADDITIONAL_HEADERS, 0, WINHTTP_NO_REQUEST_DATA, 0, 0, 0)) { err = "SendRequest failed"; break; }
        if (!WinHttpReceiveResponse(r, nullptr)) { err = "ReceiveResponse failed"; break; }
        DWORD st = 0, sz = sizeof(st);
        if (!WinHttpQueryHeaders(r, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                                 WINHTTP_HEADER_NAME_BY_INDEX, &st, &sz, WINHTTP_NO_HEADER_INDEX)) { err = "QueryHeaders failed"; break; }
        if (st != 200) { err = "HTTP " + std::to_string((unsigned long)st); break; }
        bool rok = true;
        for (;;) {
            DWORD av = 0;
            if (!WinHttpQueryDataAvailable(r, &av)) { err = "QueryDataAvailable failed"; rok = false; break; }
            if (av == 0) break;
            if (body.size() + av > 128u * 1024u * 1024u) { err = "response too large"; rok = false; break; }
            std::string ch; ch.resize(av); DWORD rd = 0;
            if (!WinHttpReadData(r, &ch[0], av, &rd)) { err = "ReadData failed"; rok = false; break; }
            if (rd == 0) break;
            body.append(ch.data(), rd);
        }
        if (!rok) break;
        ok = true;
    } while (false);
    WinHttpCloseHandle(r); WinHttpCloseHandle(c); WinHttpCloseHandle(s);
    return ok;
}

bool sha256(const unsigned char* data, size_t n, std::string& hex) {
    BCRYPT_ALG_HANDLE a = nullptr; BCRYPT_HASH_HANDLE h = nullptr;
    unsigned char out[32]; bool ok = false;
    if (BCryptOpenAlgorithmProvider(&a, BCRYPT_SHA256_ALGORITHM, nullptr, 0) == 0 &&
        BCryptCreateHash(a, &h, nullptr, 0, nullptr, 0, 0) == 0) {
        ok = BCryptHashData(h, (PUCHAR)data, (ULONG)n, 0) == 0 &&
             BCryptFinishHash(h, out, 32, 0) == 0;
    }
    if (h) BCryptDestroyHash(h);
    if (a) BCryptCloseAlgorithmProvider(a, 0);
    if (!ok) return false;
    static const char* d = "0123456789abcdef";
    hex.clear(); hex.reserve(64);
    for (int i = 0; i < 32; i++) { hex += d[out[i] >> 4]; hex += d[out[i] & 15]; }
    return true;
}
bool read_file(const std::string& p, std::string& out) {
    FILE* f = fopen(p.c_str(), "rb"); if (!f) return false;
    out.clear(); char b[65536]; size_t n;
    while ((n = fread(b, 1, sizeof(b), f)) > 0) out.append(b, n);
    fclose(f); return true;
}
bool local_matches(const std::string& rel, const std::string& sha) {
    std::string data, hex;
    return read_file(win_path(rel), data) &&
           sha256((const unsigned char*)data.data(), data.size(), hex) && hex == sha;
}

bool parse_manifest(const std::string& t, std::string& ver, std::vector<ManifestFile>& out) {
    out.clear(); ver.clear(); size_t pos = 0;
    while (pos < t.size()) {
        size_t eol = t.find('\n', pos);
        std::string line = t.substr(pos, eol == std::string::npos ? std::string::npos : eol - pos);
        pos = eol == std::string::npos ? t.size() : eol + 1;
        while (!line.empty() && (line.back() == '\r' || line.back() == ' ')) line.pop_back();
        if (line.rfind("version=", 0) == 0) { ver = line.substr(8); continue; }
        size_t a = line.find('|'), b = line.find('|', a + 1);
        if (a == std::string::npos || b == std::string::npos) continue;
        ManifestFile f;
        f.path = line.substr(0, a);
        f.size = strtoull(line.substr(a + 1, b - a - 1).c_str(), nullptr, 10);
        f.sha  = line.substr(b + 1);
        out.push_back(f);
    }
    return !ver.empty() && !out.empty();
}
bool newer(const std::string& r, const std::string& l) {
    semver::version<> rv, lv;
    bool ro = (bool)semver::parse(std::string_view(r), rv);
    bool lo = (bool)semver::parse(std::string_view(l), lv);
    if (ro && lo) return rv > lv;
    return !r.empty() && r != l;
}
void ensure_parent_dirs(const std::string& path) {
    size_t s = path.find_last_of("\\/"); if (s == std::string::npos) return;
    std::string dir = path.substr(0, s);
    for (size_t i = 0; i < dir.size(); i++)
        if (dir[i] == '/' || dir[i] == '\\') CreateDirectoryA(dir.substr(0, i).c_str(), nullptr);
    CreateDirectoryA(dir.c_str(), nullptr);
}

void check_worker() {
    std::string body, err;
    if (!http_get(kRepoHost, kManifestPath, body, err)) { set_status(UpdateStatus::Error, err); finish(); return; }
    std::string ver; std::vector<ManifestFile> files;
    if (!parse_manifest(body, ver, files)) { set_status(UpdateStatus::Error, "bad manifest"); finish(); return; }
    { std::lock_guard<std::mutex> l(g_mutex); g_files = files; }
    set_version(ver);
    set_status(newer(ver, IST_VERSION) ? UpdateStatus::Available : UpdateStatus::UpToDate);
    finish();
}
void download_worker() {
    std::vector<ManifestFile> files;
    { std::lock_guard<std::mutex> l(g_mutex); files = g_files; }
    g_staged.clear();
    g_prog_total.store((int)files.size()); g_prog_done.store(0);
    for (size_t i = 0; i < files.size(); i++) {
        const ManifestFile& f = files[i];
        g_prog_done.store((int)i);
        if (local_matches(f.path, f.sha)) continue;      // unchanged -> skip
        std::string data, err, hex;
        if (!http_get(kRepoHost, std::wstring(kFileBase) + std::wstring(f.path.begin(), f.path.end()), data, err)) {
            set_status(UpdateStatus::Error, err + " (" + f.path + ")"); finish(); return;
        }
        if (data.size() != f.size || !sha256((const unsigned char*)data.data(), data.size(), hex) || hex != f.sha) {
            set_status(UpdateStatus::Error, "checksum mismatch: " + f.path); finish(); return;
        }
        std::string target = win_path(f.path), staged = target + ".update";
        ensure_parent_dirs(target);
        FILE* fp = fopen(staged.c_str(), "wb");
        if (!fp || fwrite(data.data(), 1, data.size(), fp) != data.size()) {
            if (fp) fclose(fp);
            DeleteFileA(staged.c_str());
            set_status(UpdateStatus::Error, "cannot write " + staged);
            finish();
            return;
        }
        fclose(fp);
        g_staged.push_back(f.path);
    }
    g_prog_done.store((int)files.size());
    set_status(UpdateStatus::Ready);
    finish();
}
bool start_worker(void (*fn)()) {
    if (g_worker.joinable()) { if (!g_done_flag.load()) return false; g_worker.join(); }
    g_done_flag.store(false); g_new_result.store(false);
    g_worker = std::thread(fn); return true;
}

struct Applied { std::string target, backup; };
bool replace_one(const std::string& staged, const std::string& target, std::string& backup) {
    backup.clear();
    if (MoveFileExA(staged.c_str(), target.c_str(), MOVEFILE_REPLACE_EXISTING)) return true;
    std::string old = target + ".old"; DeleteFileA(old.c_str());
    if (!MoveFileA(target.c_str(), old.c_str())) return false;
    if (!MoveFileA(staged.c_str(), target.c_str())) { MoveFileA(old.c_str(), target.c_str()); return false; }
    backup = old; return true;
}
void rollback(std::vector<Applied>& j) {
    for (auto it = j.rbegin(); it != j.rend(); ++it) {
        DeleteFileA(it->target.c_str());
        if (!it->backup.empty()) MoveFileA(it->backup.c_str(), it->target.c_str());
    }
}
void cleanup_recursive(const std::string& dir) {
    WIN32_FIND_DATAA fd; HANDLE h = FindFirstFileA((dir + "\\*").c_str(), &fd);
    if (h == INVALID_HANDLE_VALUE) return;
    do {
        std::string n = fd.cFileName;
        if (n == "." || n == "..") continue;
        std::string full = dir + "\\" + n;
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) cleanup_recursive(full);
        else if (n.size() > 4 && (n.compare(n.size() - 4, 4, ".old") == 0 ||
                 n.compare(n.size() - 7, 7, ".update") == 0)) DeleteFileA(full.c_str());
    } while (FindNextFileA(h, &fd));
    FindClose(h);
}

} // namespace

void updater_cleanup_old_version() { cleanup_recursive(exe_dir()); }
void updater_check_async() {
    if (updater_is_busy()) return;
    set_status(UpdateStatus::Checking);
    if (!start_worker(check_worker)) set_status(UpdateStatus::Idle);
}
void updater_download_async() {
    if (updater_is_busy() || status_value() != UpdateStatus::Available) return;
    set_status(UpdateStatus::Downloading);
    if (!start_worker(download_worker)) set_status(UpdateStatus::Available);
}
void updater_poll() { if (g_worker.joinable() && g_done_flag.load()) g_worker.join(); }
void updater_shutdown() { if (g_worker.joinable()) g_worker.join(); }
bool updater_consume_new_result() { return g_new_result.exchange(false); }
UpdateStatus updater_status() { return status_value(); }
bool updater_is_busy() { auto s = status_value(); return s == UpdateStatus::Checking || s == UpdateStatus::Downloading; }
const char* updater_latest_version() { static char b[64]; std::lock_guard<std::mutex> l(g_mutex); snprintf(b, sizeof b, "%s", g_version.c_str()); return b; }
const char* updater_status_detail() { static char b[512]; std::lock_guard<std::mutex> l(g_mutex); snprintf(b, sizeof b, "%s", g_detail.c_str()); return b; }
void updater_progress(int* d, int* t) { if (d) *d = g_prog_done.load(); if (t) *t = g_prog_total.load(); }

bool updater_apply_and_restart() {
    if (status_value() != UpdateStatus::Ready) return false;
    std::string current = exe_path(), dir = exe_dir();
    if (current.empty()) return false;

    std::vector<Applied> journal;
    for (const std::string& rel : g_staged) {
        std::string target = win_path(rel), staged = target + ".update", backup;
        if (!replace_one(staged, target, backup)) {
            rollback(journal);
            set_status(UpdateStatus::Error, "cannot replace " + rel);
            return false;
        }
        journal.push_back({target, backup});
    }

    STARTUPINFOA si; memset(&si, 0, sizeof si); si.cb = sizeof si;
    PROCESS_INFORMATION pi; memset(&pi, 0, sizeof pi);
    std::string cmd = "\"" + current + "\"";
    if (!CreateProcessA(current.c_str(), &cmd[0], nullptr, nullptr, FALSE, 0, nullptr, dir.c_str(), &si, &pi)) {
        rollback(journal);
        set_status(UpdateStatus::Error, "cannot start updated emulator");
        return false;
    }
    CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
    return true;
}
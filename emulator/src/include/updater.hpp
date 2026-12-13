// ------------------------------------------------------------------------------
//          updater.hpp - Emulator auto-update (issue #28)
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------
//
//  Updates only the emulator itself (emulator.exe), not the whole repository.
//  The version is read from emulator/src/include/emulator.hpp on the main
//  branch, and the new executable from emulator/dist. Network work happens on
//  a background thread; call updater_poll() once per frame on the GUI thread.
// ------------------------------------------------------------------------------

#pragma once

enum class UpdateStatus {
    Idle,
    Checking,
    UpToDate,
    Available,
    Downloading,
    Ready,      // new executable downloaded, restart to apply
    Error
};

// Delete the backup file left by a previous self-update.
void updater_cleanup_old_version(void);

// Start a background version check (no-op while a check/download is running).
void updater_check_async(void);

// Start downloading the available update (requires status Available).
void updater_download_async(void);

// Join a finished worker thread. Call once per frame from the GUI thread.
void updater_poll(void);

// Wait for a running worker before shutting down (avoids std::terminate).
void updater_shutdown(void);

// True on the frame a background check finished with a new result.
bool updater_consume_new_result(void);

UpdateStatus updater_status(void);
bool updater_is_busy(void);

// Latest version found in the repository ("" when unknown).
const char* updater_latest_version(void);

// Error text for UpdateStatus::Error ("" otherwise).
const char* updater_status_detail(void);

// Replace emulator.exe with the downloaded file and launch it. On success the
// caller must shut down the current instance and exit.
bool updater_apply_and_restart(void);

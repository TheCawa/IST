// ------------------------------------------------------------------------------
//          updater.hpp - Emulator auto-update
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

void updater_check_async(void);
void updater_download_async(void);
void updater_poll(void);
void updater_shutdown(void);
bool updater_consume_new_result(void);
UpdateStatus updater_status(void);
bool updater_is_busy(void);
const char* updater_latest_version(void);
const char* updater_status_detail(void);
bool updater_apply_and_restart(void);
void updater_cleanup_old_version(void);
void updater_progress(int* done, int* total); 

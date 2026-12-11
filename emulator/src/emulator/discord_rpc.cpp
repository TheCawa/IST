// ------------------------------------------------------------------------------
//          discord_rpc.cpp - Discord Rich Presence integration
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  This program is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program. If not, see <https://gnu.org>.
// ------------------------------------------------------------------------------
//  Uses the Discord Social SDK C ABI (discord_partner_sdk.dll) that ships in
//  emulator/dll. The DLL is loaded at runtime so the emulator still builds and
//  runs when Discord support is not installed.
//
//  Rich Presence without OAuth:
//    1. Discord_Client_SetApplicationId()
//    2. Discord_Client_UpdateRichPresence()
//  The Discord desktop client has to be running; no Client::Connect() is needed
//  for a plain "Playing ..." activity.
// ------------------------------------------------------------------------------

#include "discord_rpc.h"

#include <windows.h>
#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <string>

namespace {

// ------------------------------------------------------------------------------
//  Minimal declarations from the Discord Social SDK C header (cdiscord.h).
//  Only the structures and entry points needed for Rich Presence are listed.
// ------------------------------------------------------------------------------

struct Discord_String {
    uint8_t* ptr;
    size_t   size;
};

struct Discord_Client {
    void* opaque;
};

struct Discord_Activity {
    void* opaque;
};

struct Discord_ActivityTimestamps {
    void* opaque;
};

struct Discord_ClientResult {
    void* opaque;
};

enum Discord_ActivityTypes {
    DISCORD_ACTIVITY_PLAYING = 0
};

typedef void (*Discord_Client_UpdateRichPresenceCallback)(
    Discord_ClientResult* result, void* userData);

// ------------------------------------------------------------------------------
//  Resolved DLL entry points.
// ------------------------------------------------------------------------------

typedef void (*Fn_Client_Init)(Discord_Client*);
typedef void (*Fn_Client_Drop)(Discord_Client*);
typedef void (*Fn_Client_SetApplicationId)(Discord_Client*, uint64_t);
typedef void (*Fn_Client_UpdateRichPresence)(
    Discord_Client*, Discord_Activity*,
    Discord_Client_UpdateRichPresenceCallback, void*, void*);
typedef void (*Fn_Client_ClearRichPresence)(Discord_Client*);
typedef bool (*Fn_ClientResult_Successful)(Discord_ClientResult*);
typedef void (*Fn_ClientResult_Error)(Discord_ClientResult*, Discord_String*);
typedef void (*Fn_RunCallbacks)(void);

typedef void (*Fn_Activity_Init)(Discord_Activity*);
typedef void (*Fn_Activity_Drop)(Discord_Activity*);
typedef void (*Fn_Activity_SetName)(Discord_Activity*, Discord_String);
typedef void (*Fn_Activity_SetType)(Discord_Activity*, int);
typedef void (*Fn_Activity_SetDetails)(Discord_Activity*, Discord_String*);
typedef void (*Fn_Activity_SetState)(Discord_Activity*, Discord_String*);
typedef void (*Fn_Activity_SetTimestamps)(Discord_Activity*, Discord_ActivityTimestamps*);

typedef void (*Fn_Timestamps_Init)(Discord_ActivityTimestamps*);
typedef void (*Fn_Timestamps_Drop)(Discord_ActivityTimestamps*);
typedef void (*Fn_Timestamps_SetStart)(Discord_ActivityTimestamps*, uint64_t);

struct DiscordApi {
    Fn_Client_Init                    Client_Init;
    Fn_Client_Drop                    Client_Drop;
    Fn_Client_SetApplicationId        Client_SetApplicationId;
    Fn_Client_UpdateRichPresence      Client_UpdateRichPresence;
    Fn_Client_ClearRichPresence       Client_ClearRichPresence;
    Fn_ClientResult_Successful        ClientResult_Successful;
    Fn_ClientResult_Error             ClientResult_Error;
    Fn_RunCallbacks                   RunCallbacks;

    Fn_Activity_Init                  Activity_Init;
    Fn_Activity_Drop                  Activity_Drop;
    Fn_Activity_SetName               Activity_SetName;
    Fn_Activity_SetType               Activity_SetType;
    Fn_Activity_SetDetails            Activity_SetDetails;
    Fn_Activity_SetState              Activity_SetState;
    Fn_Activity_SetTimestamps         Activity_SetTimestamps;

    Fn_Timestamps_Init                ActivityTimestamps_Init;
    Fn_Timestamps_Drop                ActivityTimestamps_Drop;
    Fn_Timestamps_SetStart            ActivityTimestamps_SetStart;
};

// ------------------------------------------------------------------------------
//  Module state.
// ------------------------------------------------------------------------------

HMODULE     g_dll = nullptr;
DiscordApi  g_api = {};

Discord_Client g_client = {};
bool           g_client_ready = false;

bool             g_enabled = false;
unsigned long long g_app_id = 0;
std::string      g_details;
std::string      g_state;
std::string      g_status = "Disabled";
uint64_t         g_start_ms = 0;
bool             g_dirty = false;
ULONGLONG        g_last_refresh_tick = 0;

// Current Unix time in milliseconds (Discord expects millisecond timestamps).
uint64_t now_ms() {
    return (uint64_t)time(nullptr) * 1000ULL;
}

Discord_String make_string(const std::string& value) {
    Discord_String out;
    out.ptr = reinterpret_cast<uint8_t*>(const_cast<char*>(value.data()));
    out.size = value.size();
    return out;
}

void set_status(const std::string& status) {
    g_status = status;
}

void unload_dll() {
    if (g_dll) {
        FreeLibrary(g_dll);
        g_dll = nullptr;
    }
    g_api = {};
}

#define LOAD_DISCORD_PROC(field)                                             \
    do {                                                                     \
        if (!load_proc("Discord_" #field, g_api.field)) {                    \
            fprintf(stderr, "[Discord] Missing export: Discord_%s\n",        \
                    #field);                                                 \
            unload_dll();                                                    \
            return false;                                                    \
        }                                                                    \
    } while (0)

// Copy the address through a function pointer of the right shape. A plain
// reinterpret_cast would trigger -Wcast-function-type on every entry point.
template <typename T>
bool load_proc(const char* name, T& out) {
    FARPROC proc = GetProcAddress(g_dll, name);
    if (!proc) return false;
    static_assert(sizeof(T) == sizeof(proc), "unexpected function pointer size");
    memcpy(&out, &proc, sizeof(out));
    return true;
}

bool load_dll() {
    if (g_dll) return true;

    g_dll = LoadLibraryA("discord_partner_sdk.dll");
    if (!g_dll) {
        set_status("discord_partner_sdk.dll not found");
        return false;
    }

    LOAD_DISCORD_PROC(Client_Init);
    LOAD_DISCORD_PROC(Client_Drop);
    LOAD_DISCORD_PROC(Client_SetApplicationId);
    LOAD_DISCORD_PROC(Client_UpdateRichPresence);
    LOAD_DISCORD_PROC(Client_ClearRichPresence);
    LOAD_DISCORD_PROC(ClientResult_Successful);
    LOAD_DISCORD_PROC(ClientResult_Error);
    LOAD_DISCORD_PROC(RunCallbacks);

    LOAD_DISCORD_PROC(Activity_Init);
    LOAD_DISCORD_PROC(Activity_Drop);
    LOAD_DISCORD_PROC(Activity_SetName);
    LOAD_DISCORD_PROC(Activity_SetType);
    LOAD_DISCORD_PROC(Activity_SetDetails);
    LOAD_DISCORD_PROC(Activity_SetState);
    LOAD_DISCORD_PROC(Activity_SetTimestamps);

    LOAD_DISCORD_PROC(ActivityTimestamps_Init);
    LOAD_DISCORD_PROC(ActivityTimestamps_Drop);
    LOAD_DISCORD_PROC(ActivityTimestamps_SetStart);

    return true;
}

#undef LOAD_DISCORD_PROC

void presence_updated(Discord_ClientResult* result, void* /*user_data*/) {
    if (!result) return;

    if (g_api.ClientResult_Successful && g_api.ClientResult_Successful(result)) {
        set_status("Active");
        return;
    }

    std::string message = "Discord is not running or the Application ID is invalid";
    Discord_String error = {};
    if (g_api.ClientResult_Error) {
        g_api.ClientResult_Error(result, &error);
        if (error.ptr && error.size > 0) {
            message.assign(reinterpret_cast<const char*>(error.ptr), error.size);
        }
    }
    // Most common cause: the Discord desktop client is not running.
    set_status(message);
    fprintf(stderr, "[Discord] Rich Presence update failed: %s\n", message.c_str());
}

void destroy_client() {
    if (g_client_ready && g_api.Client_Drop) {
        g_api.Client_Drop(&g_client);
    }
    g_client = {};
    g_client_ready = false;
    g_dirty = false;
}

bool create_client() {
    if (g_client_ready) return true;
    if (!g_enabled) {
        set_status("Disabled");
        return false;
    }
    if (g_app_id == 0) {
        set_status("Not configured - set an Application ID");
        return false;
    }
    if (!load_dll()) return false;

    g_api.Client_Init(&g_client);
    g_api.Client_SetApplicationId(&g_client, (uint64_t)g_app_id);
    g_client_ready = true;
    g_dirty = true;
    set_status("Waiting for Discord...");
    return true;
}

void push_presence() {
    if (!g_client_ready || !g_enabled) return;

    Discord_Activity activity = {};
    g_api.Activity_Init(&activity);

    const std::string name = IST_DISCORD_APP_NAME;
    Discord_String name_string = make_string(name);
    g_api.Activity_SetName(&activity, name_string);
    g_api.Activity_SetType(&activity, DISCORD_ACTIVITY_PLAYING);

    std::string details = g_details.empty() ? "Emulating IST hardware" : g_details;
    std::string state = g_state.empty() ? "Running" : g_state;

    Discord_String details_string = make_string(details);
    Discord_String state_string = make_string(state);
    g_api.Activity_SetDetails(&activity, &details_string);
    g_api.Activity_SetState(&activity, &state_string);

    Discord_ActivityTimestamps timestamps = {};
    g_api.ActivityTimestamps_Init(&timestamps);
    g_api.ActivityTimestamps_SetStart(&timestamps, g_start_ms);
    g_api.Activity_SetTimestamps(&activity, &timestamps);

    g_api.Client_UpdateRichPresence(&g_client, &activity, presence_updated, nullptr, nullptr);

    g_api.ActivityTimestamps_Drop(&timestamps);
    g_api.Activity_Drop(&activity);
    g_dirty = false;
    g_last_refresh_tick = GetTickCount64();
}

void refresh_status() {
    if (!g_enabled) {
        set_status("Disabled");
    } else if (g_app_id == 0) {
        set_status("Not configured - set an Application ID");
    } else if (!g_dll) {
        set_status("discord_partner_sdk.dll not found");
    } else if (g_client_ready) {
        // Keep a previously reported callback result; otherwise show a hint.
        if (g_status == "Disabled" || g_status == "discord_partner_sdk.dll not found" ||
            g_status == "Not configured - set an Application ID") {
            set_status("Connecting to Discord...");
        }
    }
}

} // namespace

extern "C" {

void discord_rpc_init(unsigned long long app_id, bool enabled) {
    g_app_id = app_id;
    g_enabled = enabled;
    if (g_start_ms == 0) g_start_ms = now_ms();

    if (!enabled) {
        set_status("Disabled");
        return;
    }
    if (app_id == 0) {
        set_status("Not configured - set an Application ID");
        return;
    }
    if (!load_dll()) return;

    create_client();
}

void discord_rpc_shutdown(void) {
    if (g_client_ready && g_api.Client_ClearRichPresence) {
        g_api.Client_ClearRichPresence(&g_client);
    }
    destroy_client();
    unload_dll();
    g_enabled = false;
    set_status("Stopped");
}

void discord_rpc_set_enabled(bool enabled) {
    if (g_enabled == enabled) return;
    g_enabled = enabled;

    if (enabled) {
        create_client();
    } else {
        if (g_client_ready && g_api.Client_ClearRichPresence) {
            g_api.Client_ClearRichPresence(&g_client);
        }
        destroy_client();
        set_status("Disabled");
    }
}

bool discord_rpc_is_enabled(void) {
    return g_enabled;
}

void discord_rpc_set_application_id(unsigned long long app_id) {
    if (g_app_id == app_id) return;
    g_app_id = app_id;
    destroy_client();
    if (g_enabled) create_client();
    else refresh_status();
}

void discord_rpc_set_details(const char* details) {
    std::string value = details ? details : "";
    if (value == g_details) return;
    g_details = value;
    g_dirty = true;
}

void discord_rpc_set_state(const char* state) {
    std::string value = state ? state : "";
    if (value == g_state) return;
    g_state = value;
    g_dirty = true;
}

void discord_rpc_refresh(void) {
    g_dirty = true;
}

void discord_rpc_tick(void) {
    if (!g_dll) return;
    g_api.RunCallbacks();
    if (!g_client_ready || !g_enabled) return;

    // Re-send periodically: this recovers when Discord was started after the
    // emulator, or when the desktop client reconnects.
    ULONGLONG now = GetTickCount64();
    if (g_dirty || g_last_refresh_tick == 0 || now - g_last_refresh_tick >= 30000ULL) {
        push_presence();
    }
}

bool discord_rpc_is_available(void) {
    return g_dll != nullptr;
}

const char* discord_rpc_status(void) {
    return g_status.c_str();
}

} // extern "C"

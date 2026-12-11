// ------------------------------------------------------------------------------
//          discord_rpc.h - Discord Rich Presence integration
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

#ifndef DISCORD_RPC_H
#define DISCORD_RPC_H

#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

// Discord application ID used for Rich Presence. Rich Presence needs an
// application registered in the Discord Developer Portal:
// https://discord.com/developers/applications
//
// The project application ID is built in, so Rich Presence works out of the
// box. It can still be overridden at build time (-DIST_DISCORD_APP_ID=...) or
// per installation in emulator.cfg:
//
//     discord_app_id=123456789012345678
//
// A value of 0 means "not configured": Discord Rich Presence stays dormant and
// the emulator does not talk to the Discord client.
#ifndef IST_DISCORD_APP_ID
#define IST_DISCORD_APP_ID 1580753391171150057ULL
#endif

// Text shown on the first line of the Discord activity card.
#define IST_DISCORD_APP_NAME "IST Emulator"

// Load discord_partner_sdk.dll (next to the executable) and prepare the client.
// Nothing happens if app_id is 0 or enabled is false; the module keeps the
// requested state so it can be activated later from the settings window.
void discord_rpc_init(unsigned long long app_id, bool enabled);

// Drop the Discord client and free the SDK library.
void discord_rpc_shutdown(void);

// Enable/disable Rich Presence at runtime (settings window checkbox).
void discord_rpc_set_enabled(bool enabled);
bool discord_rpc_is_enabled(void);

// Change the application ID at runtime. Recreates the client if needed.
void discord_rpc_set_application_id(unsigned long long app_id);

// Activity fields. "details" is normally the active CPU description, "state"
// is a short human readable status line.
void discord_rpc_set_details(const char* details);
void discord_rpc_set_state(const char* state);

// Send the presence again (also called automatically when fields change).
void discord_rpc_refresh(void);

// Pump Discord callbacks. Must be called from the main thread every frame.
void discord_rpc_tick(void);

// Diagnostics for the settings window.
bool discord_rpc_is_available(void);   // discord_partner_sdk.dll loaded
const char* discord_rpc_status(void);  // short human readable status

#ifdef __cplusplus
}
#endif

#endif // DISCORD_RPC_H

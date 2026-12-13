// ------------------------------------------------------------------------------
//          i18n.hpp - Emulator UI localization (issue #24)
//
//  Copyright (C) 2026  TheCawa <vos80584@gmail.com>
// ------------------------------------------------------------------------------
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
// ------------------------------------------------------------------------------

#pragma once

// Supported UI languages. The numeric values are stored in emulator.cfg, so
// append new languages instead of reordering existing ones.
enum EmuLanguage {
    EMU_LANG_ENGLISH   = 0,
    EMU_LANG_RUSSIAN   = 1,
    EMU_LANG_UKRAINIAN = 2,
    EMU_LANG_SPANISH   = 3,
    EMU_LANG_COUNT
};

// Load the translation files from the `localization` folder next to emulator.exe.
// Call once at startup, before the first i18n_set_language().
void i18n_init(void);

// Select the active language (out-of-range values fall back to English).
void i18n_set_language(int language);

// Active language (EMU_LANG_*).
int i18n_language(void);

int i18n_language_count(void);

// Native name of a language ("English", "Русский", ...), for the combo box.
const char* i18n_language_name(int language);

// Translate an English UI string. Unknown strings are returned unchanged, so
// untranslated labels always stay readable.
const char* tr(const char* english);

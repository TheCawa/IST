SHELL := cmd.exe

# ==================== CONFIGURATION ====================
SDL_INC_PATH = C:/SDL2/include
SDL_LIB_PATH = C:/SDL2/lib

SRC_DIR         = ..
SRC_DIR_CPU     = $(SRC_DIR)/cpu
SRC_DIR_SYSTEM  = $(SRC_DIR)/system
SRC_DIR_VC      = $(SRC_DIR)/videocards
SRC_DIR_EMU     = $(SRC_DIR)/emulator
BUILD_DIR       = ../../build
DIST_DIR        = ../../dist
DLL_DIR         = ../../dll

CC      = gcc
CXX     = g++
CFLAGS  = -Wall -Wextra -std=c11 -I$(SRC_DIR)/include -I"$(SDL_INC_PATH)" -O2
CXXFLAGS= -Wall -Wextra -std=c++17 -I$(SRC_DIR)/include -I"$(SDL_INC_PATH)" -O2
LDFLAGS = -L"$(SDL_LIB_PATH)" -static -static-libgcc -static-libstdc++ -lmingw32 -lSDL2main -Wl,-Bdynamic -lSDL2 -lcomdlg32 -Wl,-Bstatic -lwinhttp -lbcrypt

TARGET_NAME = emulator.exe
TARGET      = $(DIST_DIR)/$(TARGET_NAME)

# ==================== SOURCES ====================
C_SOURCES   = $(wildcard $(SRC_DIR_SYSTEM)/*.c)
C_SOURCES  += $(wildcard $(SRC_DIR_VC)/*.c)
C_SOURCES  += $(wildcard $(SRC_DIR_CPU)/*/*.c)

CPU_GUI_CPP_SOURCES = $(wildcard $(SRC_DIR_CPU)/*/*.cpp)
GUI_CPP_SOURCES = $(SRC_DIR_EMU)/gui_main.cpp \
                  $(SRC_DIR_EMU)/gui_emulator.cpp \
                  $(SRC_DIR_EMU)/gui_state.cpp \
                  $(SRC_DIR_EMU)/gui_theme.cpp \
                  $(SRC_DIR_EMU)/gui_config.cpp \
                  $(SRC_DIR_EMU)/gui_bios.cpp \
                  $(SRC_DIR_EMU)/gui_window.cpp \
                  $(SRC_DIR_EMU)/discord_rpc.cpp \
                  $(SRC_DIR_EMU)/i18n.cpp \
                  $(SRC_DIR_EMU)/updater.cpp \
                  $(SRC_DIR_EMU)/screenshot.cpp \
                  $(wildcard $(SRC_DIR_EMU)/imgui*.cpp) \
                  $(CPU_GUI_CPP_SOURCES)

C_OBJECTS       = $(patsubst $(SRC_DIR)/%.c,   $(BUILD_DIR)/%.o, $(C_SOURCES))
GUI_OBJECTS     = $(patsubst $(SRC_DIR)/%.cpp, $(BUILD_DIR)/%.o, $(GUI_CPP_SOURCES))
CONSOLE_OBJECTS = $(BUILD_DIR)/console_main.o \
                  $(BUILD_DIR)/cpu_i80148_gui_console.o

SDL_DLL_SRC = $(DLL_DIR)/SDL2.dll
SDL_DLL_DST = $(DIST_DIR)/SDL2.dll

DISCORD_DLL_SRC = $(DLL_DIR)/discord_partner_sdk.dll
DISCORD_DLL_DST = $(DIST_DIR)/discord_partner_sdk.dll

WINDRES  = windres
ICO_FILE = $(SRC_DIR)/assets/ico/logo.ico
RC_OBJ   = $(BUILD_DIR)/app.res.o

BIOS_SRC = $(SRC_DIR)/assets/bios
BIOS_DST = $(DIST_DIR)/bios

LOCALIZATION_SRC = $(SRC_DIR)/assets/localization
LOCALIZATION_DST = $(DIST_DIR)/localization

FONTS_SRC = $(SRC_DIR)/assets/fonts
FONTS_DST = $(DIST_DIR)/fonts

PYTHON          ?= python
MANIFEST_SCRIPT  = $(SRC_DIR)/script/gen_manifest.py

# ==================== OUTPUT MODE ====================
# Default: one line per file. `make V=1` shows full command lines.
ifeq ($(V),1)
Q :=
else
Q := @
endif

# ==================== DIRECTORY PREPARATION ====================
# Pre-create every directory needed by any build (GUI or console).
# Done once at parse time → `make -j` is safe (no mkdir races).
OBJ_DIRS := $(sort $(patsubst %/,%,$(dir $(C_OBJECTS) $(GUI_OBJECTS) \
                                                    $(RC_OBJ) $(CONSOLE_OBJECTS))))

ifneq ($(filter clean,$(MAKECMDGOALS)),)
# `make clean` must not create anything.
else
_UNUSED := $(foreach d,$(OBJ_DIRS) $(DIST_DIR),\
    $(shell if not exist "$(subst /,\,$(d))" mkdir "$(subst /,\,$(d))" >nul 2>&1))
endif

# ==================== RULES ====================
.PHONY: all console clean run deploy_dlls deploy_bios deploy_localization deploy_fonts help manifest

all: $(TARGET) deploy_dlls deploy_bios deploy_localization deploy_fonts manifest
	@echo.
	@echo [DONE] $(TARGET)
	@echo.

console: $(DIST_DIR)/console_emu.exe deploy_dlls deploy_bios deploy_localization deploy_fonts
	@echo.
	@echo [DONE] $(DIST_DIR)/console_emu.exe
	@echo.

# ---------- Link ----------
$(TARGET): $(C_OBJECTS) $(GUI_OBJECTS) $(RC_OBJ) | $(DIST_DIR)
	@echo [LD]   $(notdir $@)
	$(Q)$(CXX) $^ -o $@ -mwindows $(LDFLAGS)

$(DIST_DIR)/console_emu.exe: $(C_OBJECTS) $(CONSOLE_OBJECTS) | $(DIST_DIR)
	@echo [LD]   $(notdir $@)
	$(Q)$(CXX) $^ -o $@ $(LDFLAGS)

# ---------- Compile (C) ----------
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c
	@echo [CC]   $(notdir $<)
	$(Q)$(CC) $(CFLAGS) -c $< -o $@

# ---------- Compile (C++) ----------
$(BUILD_DIR)/%.o: $(SRC_DIR)/%.cpp
	@echo [CXX]  $(notdir $<)
	$(Q)$(CXX) $(CXXFLAGS) -c $< -o $@

# Console helpers get dedicated object names to avoid collision with GUI versions
$(BUILD_DIR)/console_main.o: $(SRC_DIR_EMU)/console_main.cpp
	@echo [CXX]  $(notdir $<) (console)
	$(Q)$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD_DIR)/cpu_i80148_gui_console.o: $(SRC_DIR_CPU)/i80148/cpu_i80148_gui.cpp
	@echo [CXX]  $(notdir $<) (console)
	$(Q)$(CXX) $(CXXFLAGS) -DNO_IMGUI -c $< -o $@

# ---------- Resources ----------
$(RC_OBJ): $(ICO_FILE)
	@echo [RC]   $(notdir $<)
	@echo IDI_ICON1 ICON "$(ICO_FILE)" | $(WINDRES) -O coff -o $@

# ---------- Deploy ----------
ifeq ($(wildcard $(SDL_DLL_SRC)),)
$(SDL_DLL_DST):
	@echo [WARN] SDL2.dll not found in $(DLL_DIR) - install manually
else
$(SDL_DLL_DST): $(SDL_DLL_SRC) | $(DIST_DIR)
	@echo [DLL]  $(notdir $@)
	@copy /Y "$(subst /,\,$<)" "$(subst /,\,$(DIST_DIR))" >nul
endif

ifeq ($(wildcard $(DISCORD_DLL_SRC)),)
$(DISCORD_DLL_DST):
	@echo [WARN] discord_partner_sdk.dll not found in $(DLL_DIR) - Discord RPC disabled
else
$(DISCORD_DLL_DST): $(DISCORD_DLL_SRC) | $(DIST_DIR)
	@echo [DLL]  $(notdir $@)
	@copy /Y "$(subst /,\,$<)" "$(subst /,\,$(DIST_DIR))" >nul
endif

deploy_dlls: $(SDL_DLL_DST) $(DISCORD_DLL_DST)

deploy_bios:
	@if exist "$(subst /,\,$(BIOS_SRC))" ( \
	    echo [BIOS] Deploying $(notdir $(BIOS_SRC)) folder... & \
	    xcopy /E /I /Y /Q /D "$(subst /,\,$(BIOS_SRC))" "$(subst /,\,$(BIOS_DST))" >nul \
	) else ( \
	    echo [WARN] BIOS folder not found: $(BIOS_SRC) \
	)

deploy_localization:
	@if exist "$(subst /,\,$(LOCALIZATION_SRC))" ( \
	    echo [I18N] Deploying $(notdir $(LOCALIZATION_SRC)) folder... & \
	    xcopy /E /I /Y /Q /D "$(subst /,\,$(LOCALIZATION_SRC))" "$(subst /,\,$(LOCALIZATION_DST))" >nul \
	) else ( \
	    echo [WARN] Localization folder not found: $(LOCALIZATION_SRC) \
	)

deploy_fonts:
	@if exist "$(subst /,\,$(FONTS_SRC))" ( \
	    echo [FONT] Deploying $(notdir $(FONTS_SRC)) folder... & \
	    xcopy /E /I /Y /Q /D "$(subst /,\,$(FONTS_SRC))" "$(subst /,\,$(FONTS_DST))" >nul \
	) else ( \
	    echo [WARN] Fonts folder not found: $(FONTS_SRC) \
	)

manifest: $(TARGET) deploy_dlls deploy_bios deploy_localization deploy_fonts
	@$(PYTHON) --version >nul 2>&1 && ( \
	    echo [MANIFEST] Generating update.txt & \
	    $(PYTHON) "$(subst /,\,$(MANIFEST_SCRIPT))" "$(subst /,\,$(DIST_DIR))" "$(subst /,\,$(SRC_DIR)/include/emulator.hpp)" \
	) || ( \
	    echo [WARN] Python not found - update.txt not generated \
	)

# ---------- Directories (backstop after `make clean`) ----------
$(BUILD_DIR) $(DIST_DIR):
	@if not exist "$(subst /,\,$@)" mkdir "$(subst /,\,$@)" >nul 2>&1

# ---------- Clean ----------
clean:
	@echo [CLEAN] Removing $(BUILD_DIR) and $(DIST_DIR)...
	@if exist "$(subst /,\,$(BUILD_DIR))" rmdir /s /q "$(subst /,\,$(BUILD_DIR))"
	@if exist "$(subst /,\,$(DIST_DIR))"  rmdir /s /q "$(subst /,\,$(DIST_DIR))"

# ---------- Run ----------
run: all
	@cd /d "$(subst /,\,$(DIST_DIR))" && $(TARGET_NAME)

# ---------- Help ----------
help:
	@echo Usage:
	@echo   make           build GUI emulator
	@echo   make console   build console emulator
	@echo   make clean     remove build artifacts
	@echo   make run       build and run
	@echo   make -j8       parallel build (8 jobs)
	@echo   make V=1       verbose output (show full commands)
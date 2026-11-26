# Builds the NanaZip command line (console front end + NanaZip.Core codec
# module) for macOS. Source lists come straight from the upstream .vcxproj
# files, so a NanaZip sync changes this build without editing lists here.
#
# SRC is a patched checkout of the NanaZip submodule; mac/prepare-src.sh
# creates it.

.DEFAULT_GOAL := all

SRC ?= ../build/src
OUT ?= ../build/mac
SHIM := shim
MOBILITY := ../third_party/Mile.Mobility/Mile.Mobility

CC := clang
CXX := clang++
ARCH ?= -arch arm64 -mmacosx-version-min=11.0
OPT ?= -O2 -DNDEBUG
COMMON := $(ARCH) $(OPT) -MMD -MP -fPIC -D_REENTRANT -D_FILE_OFFSET_BITS=64 -D_LARGEFILE_SOURCE -I$(SHIM) -I$(MOBILITY) -I$(OUT)/gen
CFLAGS := $(COMMON)
CXXFLAGS := $(COMMON) -std=c++20

vcx = $(shell sed -n 's/.*<ClCompile Include="\([^"]*\)".*/\1/p' $(1) | tr '\\' '/' | sort -u)
objs = $(patsubst %,$(OUT)/$(1)/%.o,$(2))

# Files the vcxproj lists that only make sense on Windows, per upstream
# 7-Zip's makefile.gcc (its IS_MINGW-only objects).
WIN_ONLY := %/FileSystem.cpp %/Registry.cpp %/MemoryLock.cpp %/DllSecur.c
# Files upstream 7-Zip's makefile.gcc adds on POSIX.
CON_POSIX := SevenZip/CPP/Common/MyWindows.cpp SevenZip/CPP/Windows/Synchronization.cpp
CORE_POSIX := SevenZip/CPP/Common/MyWindows.cpp

CON_DIR := $(SRC)/NanaZip.Universal
CON_SRCS := $(filter-out $(WIN_ONLY),$(call vcx,$(CON_DIR)/NanaZip.Universal.Console.vcxproj)) $(CON_POSIX)
CON_OBJS := $(call objs,console,$(CON_SRCS)) $(OUT)/console/shim/K7Base.cpp.o
CON_DEFS := -DZ7_EXTERNAL_CODECS

CORE_DIR := $(SRC)/NanaZip.Core
CORE_SRCS := $(filter-out $(WIN_ONLY),$(call vcx,$(CORE_DIR)/NanaZip.Core.vcxproj)) $(CORE_POSIX)
# On Windows NanaZip.Core.dll imports Zstandard, LZ4 and xxHash from
# NanaZip.Codecs.dll. Until that module is ported they are linked in here.
LIBS_DIR := $(SRC)/NanaZip.Codecs
LIBS_SRCS := $(patsubst $(LIBS_DIR)/%,%,$(wildcard $(LIBS_DIR)/Zstandard/*/*.c $(LIBS_DIR)/LZ4/*.c $(LIBS_DIR)/xxHash/*.c))
LIBS_INC := -I$(LIBS_DIR)/Zstandard -I$(LIBS_DIR)/LZ4 -I$(LIBS_DIR)/xxHash
LIBS_DEFS := -DZSTD_MULTITHREAD -DZSTD_LEGACY_SUPPORT -DZSTD_DISABLE_ASM
CORE_OBJS := $(call objs,core,$(CORE_SRCS)) $(call objs,libs,$(LIBS_SRCS)) $(OUT)/core/shim/K7Base.cpp.o
CORE_DEFS := -DZ7_EXTERNAL_CODECS -DNSIS_SCRIPT -DZSTD_MULTITHREAD -DZSTD_LEGACY_SUPPORT $(LIBS_INC)

BIN := $(OUT)/bin

# The app links the front end's objects minus the console UI, plus a C
# interface over them.
ENGINE_LIB := $(OUT)/lib/libNanaZipEngine.a
ENGINE_OBJS := $(filter-out $(OUT)/console/SevenZip/CPP/7zip/UI/Console/%,$(CON_OBJS)) $(OUT)/engine/NanaZipEngine.cpp.o
VERSION_H := $(OUT)/gen/Mile.Project.Version.h
$(CON_OBJS) $(CORE_OBJS) $(ENGINE_OBJS): | $(VERSION_H)

# Windows gets this header from the Mile.Project.Configurations MSBuild SDK.
$(VERSION_H): $(SRC)/NanaZip.Project/NanaZip.Project.Version.props gen-version.sh
	@mkdir -p $(@D)
	sh gen-version.sh $< > $@

all: $(BIN)/nanazip $(BIN)/NanaZip.Core.so $(ENGINE_LIB) $(BIN)/engine-probe

$(BIN)/engine-probe: engine/test/engine-probe.c engine/NanaZipEngine.h $(ENGINE_LIB)
	@mkdir -p $(@D)
	$(CC) $(ARCH) -O2 -Iengine $< $(ENGINE_LIB) -lc++ -o $@

$(ENGINE_LIB): $(ENGINE_OBJS)
	@mkdir -p $(@D)
	@echo archive $@
	@rm -f $@
	@ar rcs $@ $^

$(OUT)/engine/%.cpp.o: engine/%.cpp
	@mkdir -p $(@D)
	$(CXX) $(CXXFLAGS) $(CON_DEFS) -I$(CON_DIR)/SevenZip/CPP -Iengine -c $< -o $@

$(BIN)/nanazip: $(CON_OBJS)
	@mkdir -p $(@D)
	@echo link $@
	@$(CXX) $(ARCH) -o $@ $^ -lpthread -ldl

$(BIN)/NanaZip.Core.so: $(CORE_OBJS)
	@mkdir -p $(@D)
	@echo link $@
	@$(CXX) $(ARCH) -shared -o $@ $^ -lpthread -ldl

$(OUT)/console/shim/%.cpp.o: $(SHIM)/%.cpp
	@mkdir -p $(@D)
	$(CXX) $(CXXFLAGS) $(CON_DEFS) -c $< -o $@
$(OUT)/core/shim/%.cpp.o: $(SHIM)/%.cpp
	@mkdir -p $(@D)
	$(CXX) $(CXXFLAGS) $(CORE_DEFS) -c $< -o $@

$(OUT)/console/%.cpp.o: $(CON_DIR)/%.cpp
	@mkdir -p $(@D)
	$(CXX) $(CXXFLAGS) $(CON_DEFS) -c $< -o $@
$(OUT)/console/%.c.o: $(CON_DIR)/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) $(CON_DEFS) -c $< -o $@

$(OUT)/core/%.cpp.o: $(CORE_DIR)/%.cpp
	@mkdir -p $(@D)
	$(CXX) $(CXXFLAGS) $(CORE_DEFS) -c $< -o $@
$(OUT)/core/%.c.o: $(CORE_DIR)/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) $(CORE_DEFS) -c $< -o $@

$(OUT)/libs/%.c.o: $(LIBS_DIR)/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) $(LIBS_DEFS) $(LIBS_INC) -c $< -o $@

-include $(patsubst %.o,%.d,$(CON_OBJS) $(CORE_OBJS) $(ENGINE_OBJS))

clean:
	rm -rf $(OUT)

.PHONY: all clean

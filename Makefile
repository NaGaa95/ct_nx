#---------------------------------------------------------------------------------
.SUFFIXES:
#---------------------------------------------------------------------------------

ifeq ($(strip $(DEVKITPRO)),)
$(error "Please set DEVKITPRO in your environment. export DEVKITPRO=<path to>/devkitpro")
endif

TOPDIR ?= $(CURDIR)
# make SWITCH2=1 builds for the Switch 2 (kaiHEN homebrew) with the ounce-devkit's libounce
ifeq ($(SWITCH2),1)
include $(DEVKITPRO)/libounce/switch2_rules
else
include $(DEVKITPRO)/libnx/switch_rules
endif

#---------------------------------------------------------------------------------
TARGET		:=	ct_nx
APP_TITLE	:=	CHRONO TRIGGER
APP_AUTHOR	:=	naga, ppkantorski
APP_VERSION	:=	1.1.3
BUILD		:=	build
SOURCES		:=	source
DATA		:=	data
INCLUDES	:=	source
#ROMFS	:=	romfs

ifeq ($(SWITCH2),1)
TARGET		:=	$(TARGET)2
BUILD		:=	build_switch2
endif

#---------------------------------------------------------------------------------
# options for code generation
#---------------------------------------------------------------------------------
ifeq ($(SWITCH2),1)
ARCH	:=	$(SWITCH2_CPU) -mtp=soft -fPIE
else
ARCH	:=	-march=armv8-a+crc+crypto -mtune=cortex-a57 -mtp=soft -fPIE
endif

CFLAGS	:=	-g -Wall -O3 -ffunction-sections -flto \
            -fuse-linker-plugin -fomit-frame-pointer -finline-small-functions \
            -fno-strict-aliasing -frename-registers -falign-functions=16 \
            -ftree-vectorize -ffast-math -fno-unwind-tables -fno-asynchronous-unwind-tables \
			$(ARCH) $(DEFINES)

CFLAGS	+=	$(INCLUDE) -D__SWITCH__

# Enable Logging
#CFLAGS += -DEBUG_INSTR=0


CXXFLAGS	:= $(CFLAGS) -std=c++26 -Wno-dangling-else

ASFLAGS	:=	-g $(ARCH)
LDFLAGS	=	-specs=$(LIBNX)/switch.specs -g $(ARCH) -Wl,-Map,$(notdir $*.map)

# SDL2 backs the OpenSL ES shim (audio). GLESv2/EGL/glapi/drm_nouveau are the
# shader pipeline cocos2d-x renders with (pulled in by mesa). FreeType+libpng
# implement the system-font label raster (createTextBitmapShadowStroke). ffmpeg
# (+codec deps) decodes the FMV cutscenes (assets/001.dat..008.dat, H.264/AAC).
ifneq ($(SWITCH2),1)
# Publish all EGL presentation paths, including guest import tables.
LDFLAGS += -Wl,--wrap=eglSwapBuffers,--wrap=eglGetProcAddress,--wrap=__libnx_exit
endif

LIBS	:= -lSDL2 -lGLESv2 -lEGL -lglapi -ldrm_nouveau \
			-Wl,--start-group -lavformat -lavcodec -lswresample -lswscale -lavutil \
			-ldav1d -lopus -lvorbisidec -lwebp -logg -Wl,--end-group \
			-Wl,--start-group -lfreetype -lharfbuzz -Wl,--end-group \
			-lpng -lbz2 -lz -lnx -lm

ifeq ($(SWITCH2),1)
# Switch 2: Mesa's Switch 2 SDK (mesa-26.3.1-switch2-horizon-sdk, installed in
# portlibs/switch2 or given as SWITCH2_MESA), whose libEGL also holds the GL and
# GLES entry points, and kaiHEN's code mapping (libkaihen)
SWITCH2_MESA	?=	$(PORTLIBS_SWITCH2)
ifneq ($(MAKECMDGOALS),clean)
ifeq ($(wildcard $(SWITCH2_MESA)/lib/libmesa_egl.a),)
$(error "No Switch 2 Mesa SDK in $(SWITCH2_MESA): install mesa-26.3.1-switch2-horizon-sdk there or set SWITCH2_MESA")
endif
endif
CPPFLAGS	:=	-I$(SWITCH2_MESA)/include $(CPPFLAGS)
OVERLAY_LIBPATHS	:=	-L$(SWITCH2_MESA)/lib $(OVERLAY_LIBPATHS)
LIBS	:=	-lkaihen $(filter-out -lGLESv1_CM,$(LIBS))
LDFLAGS	+=	-Wl,--wrap=hidInitializeKeyboard,--wrap=hidInitializeMouse,--wrap=hidInitializeTouchScreen \
			-Wl,--wrap=__libnx_exit,--wrap=__nx_exit
endif

CXXFLAGS += -fno-exceptions -ffunction-sections -fdata-sections -fno-rtti
LDFLAGS += -Wl,--as-needed -Wl,--gc-sections

#---------------------------------------------------------------------------------
# list of directories containing libraries, this must be the top level containing
# include and lib
#---------------------------------------------------------------------------------
LIBDIRS	:= $(PORTLIBS) $(LIBNX)


#---------------------------------------------------------------------------------
# no real need to edit anything past this point unless you need to add additional
# rules for different file extensions
#---------------------------------------------------------------------------------
ifneq ($(BUILD),$(notdir $(CURDIR)))
#---------------------------------------------------------------------------------

export OUTPUT	:=	$(CURDIR)/$(TARGET)
export TOPDIR	:=	$(CURDIR)

export VPATH	:=	$(foreach dir,$(SOURCES),$(CURDIR)/$(dir)) \
			$(foreach dir,$(DATA),$(CURDIR)/$(dir))

export DEPSDIR	:=	$(CURDIR)/$(BUILD)

CFILES		:=	$(foreach dir,$(SOURCES),$(notdir $(wildcard $(dir)/*.c)))
CPPFILES	:=	$(foreach dir,$(SOURCES),$(notdir $(wildcard $(dir)/*.cpp)))
SFILES		:=	$(foreach dir,$(SOURCES),$(notdir $(wildcard $(dir)/*.s)))
BINFILES	:=	$(foreach dir,$(DATA),$(notdir $(wildcard $(dir)/*.*)))

#---------------------------------------------------------------------------------
# use CXX for linking C++ projects, CC for standard C
#---------------------------------------------------------------------------------
export LD	:=	$(CXX)

export OFILES_BIN	:=	$(addsuffix .o,$(BINFILES))
export OFILES_SRC	:=	$(CPPFILES:.cpp=.o) $(CFILES:.c=.o) $(SFILES:.s=.o)
export OFILES 	:=	$(OFILES_BIN) $(OFILES_SRC)
export HFILES_BIN	:=	$(addsuffix .h,$(subst .,_,$(BINFILES)))

export INCLUDE	:=	$(foreach dir,$(INCLUDES),-I$(CURDIR)/$(dir)) \
			$(foreach dir,$(LIBDIRS),-I$(dir)/include) \
			-I$(PORTLIBS)/include/freetype2 \
			-I$(PORTLIBS)/include/SDL2 \
			-I$(CURDIR)/$(BUILD)

export LIBPATHS	:=	$(foreach dir,$(LIBDIRS),-L$(dir)/lib)

ifeq ($(strip $(ICON)),)
	icons := $(wildcard *.jpg)
	ifneq (,$(findstring $(TARGET).jpg,$(icons)))
		export APP_ICON := $(TOPDIR)/$(TARGET).jpg
	else
		ifneq (,$(findstring icon.jpg,$(icons)))
			export APP_ICON := $(TOPDIR)/icon.jpg
		endif
	endif
else
	export APP_ICON := $(TOPDIR)/$(ICON)
endif

ifeq ($(strip $(NO_ICON)),)
	export NROFLAGS += --icon=$(APP_ICON)
endif

ifeq ($(strip $(NO_NACP)),)
	export NROFLAGS += --nacp=$(CURDIR)/$(TARGET).nacp
endif

ifneq ($(APP_TITLEID),)
	export NACPFLAGS += --titleid=$(APP_TITLEID)
endif

ifneq ($(ROMFS),)
	export NROFLAGS += --romfsdir=$(CURDIR)/$(ROMFS)
endif

.PHONY: $(BUILD) clean all sdout

#---------------------------------------------------------------------------------
all: $(BUILD)

$(BUILD):
	@[ -d $@ ] || mkdir -p $@
	@$(MAKE) --no-print-directory -C $(BUILD) -f $(CURDIR)/Makefile

#---------------------------------------------------------------------------------
# builds the .nro (via `all`), then stages an sd-card-ready layout under
# ./sdout/switch/ct/ (nro + font folder) and zips its contents to ct_nx.zip
#---------------------------------------------------------------------------------
sdout: all
	@echo packaging sdout ...
	@rm -fr sdout $(TARGET).zip
	@mkdir -p sdout/switch/ct
	@mkdir -p sdout/switch/ct/mods
	@mkdir -p sdout/switch/ct/saves
	@cp $(TARGET).nro sdout/switch/ct/
	@cp -r font sdout/switch/ct/
	@cd sdout && zip -r -q ../$(TARGET).zip .
	@echo created $(TARGET).zip

#---------------------------------------------------------------------------------
clean:
	@echo clean ...
	@rm -fr $(BUILD) $(TARGET).nro $(TARGET).nacp $(TARGET).elf sdout $(TARGET).zip

#---------------------------------------------------------------------------------
else
.PHONY:	all

DEPENDS	:=	$(OFILES:.o=.d)

#---------------------------------------------------------------------------------
# main targets
#---------------------------------------------------------------------------------
all	:	$(OUTPUT).nro

$(OUTPUT).nro	:	$(OUTPUT).elf $(OUTPUT).nacp
$(OUTPUT).elf	:	$(OFILES)

$(OFILES_SRC)	: $(HFILES_BIN)

#---------------------------------------------------------------------------------
# you need a rule like this for each extension you use as binary data
#---------------------------------------------------------------------------------
%.bin.o	%_bin.h :	%.bin
#---------------------------------------------------------------------------------
	@echo $(notdir $<)
	@$(bin2o)

-include $(DEPENDS)

#---------------------------------------------------------------------------------------
endif
#---------------------------------------------------------------------------------------

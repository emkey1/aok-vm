# Builds VirtioGPU.kext inside a Mac OS X 10.4 PowerPC guest with Xcode 2.5 (gcc 4.0,
# the 10.4u SDK). The flags are the ones Xcode 2.5's IOKit Driver template uses.
SDK      ?= /Developer/SDKs/MacOSX10.4u.sdk
CXX      := /Developer/usr/bin/g++-4.0
CC       := /Developer/usr/bin/gcc-4.0
VERSION  := 0.1.0
BUNDLEID := org.aokvm.driver.VirtioGPU
KFLAGS   := -arch ppc -pipe -Os -Wall -Wno-unused-parameter -fmessage-length=0 \
            -mmacosx-version-min=10.4 -isysroot $(SDK) \
            -I/System/Library/Frameworks/Kernel.framework/PrivateHeaders \
            -I$(SDK)/System/Library/Frameworks/Kernel.framework/Headers \
            -fno-common -nostdinc -fno-builtin -finline -fno-keep-inline-functions \
            -force_cpusubtype_ALL -fno-exceptions -msoft-float -static -mlong-branch \
            -DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT
CXXFLAGS := -x c++ -fapple-kext -fno-rtti -fcheck-new $(KFLAGS)
OBJS     := build/VirtioPCI.o build/VirtioGPU.o build/VirtioGPUAccel.o build/VirtioGPUSurface.o build/VirtioGPU3D.o
KEXT     := build/VirtioGPU.kext

all: $(KEXT)

build/%.o: %.cpp VirtioGPU.h VirtioGPUAccel.h VirtioGPUSurface.h VirtioGPU3D.h VirtioPCI.h virtio_gpu_proto.h
	@mkdir -p build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/info.c:
	@mkdir -p build
	printf '#include <mach/mach_types.h>\nextern kern_return_t _start(kmod_info_t *, void *);\nextern kern_return_t _stop(kmod_info_t *, void *);\nKMOD_EXPLICIT_DECL($(BUNDLEID), "$(VERSION)", _start, _stop)\n__private_extern__ kmod_start_func_t *_realmain = 0;\n__private_extern__ kmod_stop_func_t *_antimain = 0;\n__private_extern__ int _kext_apple_cc = __APPLE_CC__;\n' > $@

build/info.o: build/info.c
	$(CC) -x c $(KFLAGS) -c $< -o $@

$(KEXT): $(OBJS) build/info.o Info.plist
	rm -rf $(KEXT)
	mkdir -p $(KEXT)/Contents/MacOS
	$(CXX) -o $(KEXT)/Contents/MacOS/VirtioGPU $(OBJS) -arch ppc -static -nostdlib -r \
	    -lkmodc++ build/info.o -lkmod -lcc_kext -lcpp_kext -Wl,-Y,1455 \
	    -mmacosx-version-min=10.4 -isysroot $(SDK)
	cp Info.plist $(KEXT)/Contents/Info.plist

clean:
	rm -rf build

.PHONY: all clean

cmake_minimum_required(VERSION 3.10)
project(QemuVGA C)
include_directories(src compat)
add_compile_options(-include aok-compat.h -Wno-error=int-conversion -Wno-error=return-mismatch)
add_ndrv(qemu_vga KIND GENERIC CFRAG_NAME "QemuVGA" FILES
  src/DriverDoDriverIO.c src/DriverGestaltHandler.c src/DriverQDCalls.c src/QemuEdid.c src/QemuVga.c src/MacDriverUtils.c)
target_link_libraries(qemu_vga DriverServicesLib NameRegistryLib PCILib VideoServicesLib)

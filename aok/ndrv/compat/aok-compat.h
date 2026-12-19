/*
 * AOK VM: what the QemuVGA driver takes from Apple's Universal Interfaces that
 * Retro68's Multiversal Interfaces lack. Layouts and values are those of the
 * classic driver model (Designing PCI Cards and Drivers for Power Macintosh
 * Computers); the command codes and DriverGestalt selectors were checked
 * against the driver QEMU ships (pc-bios/qemu_vga.ndrv, built with
 * CodeWarrior), the rest against IOGraphics' ndrvsupport headers (APSL).
 */
#pragma once
#include <MacTypes.h>
#include <Devices.h>
#include <NameRegistry.h>
#include <DriverServices.h>

#ifndef TRUE
#define TRUE    1
#define FALSE   0
#endif

typedef unsigned long long UInt64;
typedef SInt32 IODisplayModeID;
typedef void *RegPropertyValue;
typedef UInt32 PCIRegisterNumber;

#pragma pack(push, 2)

/* Devices.h: the native driver model */
typedef SInt16 DriverRefNum;
typedef struct OpaqueIOCommandID *IOCommandID;
typedef UInt32 IOCommandKind;
enum {
    kSynchronousIOCommandKind  = 0x00000001,
    kAsynchronousIOCommandKind = 0x00000002,
    kImmediateIOCommandKind    = 0x00000004
};
typedef UInt32 IOCommandCode;
enum {
    kOpenCommand = 0, kCloseCommand = 1, kReadCommand = 2, kWriteCommand = 3,
    kControlCommand = 4, kStatusCommand = 5, kKillIOCommand = 6,
    kInitializeCommand = 7, kFinalizeCommand = 8, kReplaceCommand = 9,
    kSupersededCommand = 10, kSuspendCommand = 11, kResumeCommand = 12
};
typedef struct DriverInitInfo { DriverRefNum refNum; RegEntryID deviceEntry; } DriverInitInfo, *DriverInitInfoPtr;
typedef DriverInitInfo DriverReplaceInfo, *DriverReplaceInfoPtr;
typedef struct DriverFinalInfo { DriverRefNum refNum; RegEntryID deviceEntry; } DriverFinalInfo, *DriverFinalInfoPtr;
typedef DriverFinalInfo DriverSupersededInfo, *DriverSupersededInfoPtr;
typedef union IOCommandContents {
    ParmBlkPtr pb;
    DriverInitInfoPtr initialInfo;
    DriverFinalInfoPtr finalInfo;
    DriverReplaceInfoPtr replaceInfo;
    DriverSupersededInfoPtr supersededInfo;
} IOCommandContents;

/* Ndrv service category types */
enum { kNdrvTypeIsGeneric = 'genr', kNdrvTypeIsVideo = 'vido' };

/* QuickDraw pixel types */
enum { clutType = 0, fixedType = 1, directType = 2 };

/* the gamma table, as Quickdraw's */
typedef struct GammaTbl {
    short gVersion, gType, gFormulaSize, gChanCnt, gDataCnt, gDataWidth;
    short gFormulaData[1];
} GammaTbl, *GammaTblPtr;

#pragma pack(pop)

/* PCILib */
extern UInt16 EndianSwap16Bit(UInt16 data16);
extern UInt32 EndianSwap32Bit(UInt32 data32);

/* Device Manager and DriverServicesLib pieces */
enum { ioInProgress = 1, kDriverGestaltCode = 43 };
extern OSErr IOCommandIsComplete(IOCommandID theID, OSErr theResult);
extern void RegistryEntryIDInit(RegEntryID *id);
extern OSStatus RegistryEntryIDCopy(const RegEntryID *src, RegEntryID *dst);

/* PCI.h: an Open Firmware "assigned-addresses" record and its accessors */
#pragma pack(push, 2)
typedef struct PCIAssignedAddress {
    UInt8 addressSpaceFlags;            /* npt000ss of phys.hi */
    UInt8 busNumber;
    UInt8 deviceFunctionNumber;
    UInt8 registerNumber;
    struct { UInt32 hi, lo; } address;
    struct { UInt32 hi, lo; } size;
} PCIAssignedAddress, *PCIAssignedAddressPtr;
#pragma pack(pop)
enum { kPCIConfigSpace = 0, kPCIIOSpace = 1, kPCI32BitMemorySpace = 2, kPCI64BitMemorySpace = 3, kPCIAddressSpaceMask = 0x03 };
#define GetPCIAddressSpaceType(a)   ((a)->addressSpaceFlags & kPCIAddressSpaceMask)
#define GetPCIRegisterNumber(a)     ((a)->registerNumber)
#define kPCIAssignedAddressProperty "assigned-addresses"
#define kAAPLDeviceLogicalAddress   "AAPL,address"

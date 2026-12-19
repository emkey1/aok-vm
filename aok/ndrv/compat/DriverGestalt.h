/* AOK VM: DriverGestalt, what the QemuVGA driver uses (see aok-compat.h) */
#pragma once
#include "aok-compat.h"
#pragma pack(push, 2)
typedef struct DriverGestaltParam {
    UInt8 __cntrlParamHeader[0x1c];     /* CntrlParam up to and with csCode */
    OSType driverGestaltSelector;
    UInt32 driverGestaltResponse;
    UInt32 driverGestaltResponse1, driverGestaltResponse2, driverGestaltResponse3;
    UInt16 driverGestaltfill;
} DriverGestaltParam;
#pragma pack(pop)
enum {
    kdgVersion = 'vers', kdgDeviceType = 'devt', kdgInterface = 'intf', kdgSync = 'sync',
    kdgSupportsSwitching = 'lpwr', kdgSupportsPowerCtl = 'psup'
};

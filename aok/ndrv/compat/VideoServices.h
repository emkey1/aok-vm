/* AOK VM: the Video Services Library, what the QemuVGA driver uses (see aok-compat.h) */
#pragma once
#include "aok-compat.h"
typedef OSType InterruptServiceType;
typedef UInt32 InterruptServiceIDType;
typedef InterruptServiceIDType *InterruptServiceIDPtr;
enum { kVBLInterruptServiceType = 'vbl ', kHBLInterruptServiceType = 'hbl ', kFrameInterruptServiceType = 'fram' };
extern OSErr VSLNewInterruptService(RegEntryID *serviceDevice, InterruptServiceType serviceType, InterruptServiceIDPtr serviceID);
extern OSErr VSLWaitOnInterruptService(InterruptServiceIDType serviceID, Duration timeout);
extern OSErr VSLDisposeInterruptService(InterruptServiceIDType serviceID);
extern OSErr VSLDoInterruptService(InterruptServiceIDType serviceID);

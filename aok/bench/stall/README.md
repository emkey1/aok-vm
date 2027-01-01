# stall: what the app does when QEMU does not answer

A library for AOK VM in the simulator, loaded into the unmodified app. It holds QEMU's main thread, so that the
monitor's 10 seconds run out, and then does what a user would: opens a window, dismisses an alert, taps Start.

    xcrun -sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=15.0 -dynamiclib -fobjc-arc \
        -Wno-arc-performSelector-leaks -framework UIKit -framework Foundation -o stall.dylib stall.c drive.m
    codesign -f -s - stall.dylib
    TAPS=2:window,12:see,13:start,16:ok bash stallrun.sh UDID "AOK VM.app" "AOK x86-64 Default.utm" 14 NAME 22

The 14 is how long the thread is held right after QEMU's greeting (0: not at all). `TAPS` is a list of
seconds:action from then on: `window` (a second app window), `mem` (a memory warning), `holdN` (the main thread held
for N s), `ok`, `start`, `see`. Finding the Start button needs accessibility on in the simulator:

    for k in AccessibilityEnabled ApplicationAccessibilityEnabled; do
        xcrun simctl spawn UDID defaults write com.apple.Accessibility $k -bool true; done

Cases (2027-01-01, HISTORY "How a second machine got onto one engine"):

| case | build 18 before | after |
|---|---|---|
| start held 14 s, a second window, Start tapped | a second start on the engine | the alert is in the window in front; no start |
| running, held 14 s (`12:hold14,13:mem`, `ARGS="-AutosaveLowMemory YES"`) | the app exits, the machine is lost | it runs on |
| running, a second window (`10:window`) | the machine is paused and stays so | it runs on |

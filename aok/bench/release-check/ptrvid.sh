# ptrvid.sh UDID MACHINE LABEL -- the pointer test (aok/ios-app/driver, testPointer) filmed: the machine MACHINE is in
# the app already (simboot.sh puts it there). WAIT seconds for its boot, HOLD at each of the nine places. Then
#   ./spot out/LABEL/v.mov out/LABEL SECONDS   (the film's last SECONDS: 9 * (HOLD + 0.3) + 2)
# says what appeared at each place and saves it as spotN.png. DRIVER is the driver built for testing (dd in it).
D=$1; cd ~/aok-vm-bench/b18; mkdir -p out/$3; rm -f out/$3/*
xcrun simctl io $D recordVideo --codec=h264 --force out/$3/v.mov >/dev/null 2>&1 & r=$!
(cd ${DRIVER:-driver}; TEST_RUNNER_MACHINE="$2" TEST_RUNNER_WAIT=${WAIT:-12} TEST_RUNNER_HOLD=${HOLD:-1.5} perl -e 'alarm 92; exec @ARGV' xcodebuild test-without-building -project AOKDriver.xcodeproj -scheme AOKDriver -destination id=$D -derivedDataPath dd -only-testing:AOKDriverUITests/Drive/testPointer > ../out/$3/run.log 2>&1; echo rc=$?)
kill -INT $r; wait $r; ls -la out/$3/v.mov; grep -c "DRIVE hover" out/$3/run.log

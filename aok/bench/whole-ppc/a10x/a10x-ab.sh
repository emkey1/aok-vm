#!/bin/bash
# a10x-ab.sh: Mac OS 9 on the A10X (ipad-one.sh's workload), one install, twi = QEMU_AOK_WHOLE=0, then whole, whole, twi
for v in ${RUNS:-twi1 whole2 whole3 twi4}; do
  case $v in twi*) export AOKVM_ENV='"QEMU_AOK_WHOLE":"0"' ;; *) unset AOKVM_ENV ;; esac
  bash /private/tmp/claude-501/-Users-mke-git-ish-AOK/7b3fb99e-2b30-444a-9291-e34744be360f/scratchpad/whole/a10x-one.sh $v
done
echo A10X-AB-DONE

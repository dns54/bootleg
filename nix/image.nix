# SPDX-License-Identifier: MIT
{
  lib,
  runCommand,
  coreboot-utils,
}:
{
  pname,
  coreboot,
  me,
  platform,
  flashSize,
}:
let
  name = "${pname}-${coreboot.version}";
  esc = lib.escapeShellArg;
in
runCommand name
  {
    nativeBuildInputs = [ coreboot-utils ];
    passthru = { inherit coreboot me; };
  }
  ''
    head -c ${esc flashSize} /dev/zero | tr '\0' '\377' > blank.rom
    dd if=${coreboot}/descriptor.bin of=blank.rom conv=notrunc status=none
    ifdtool -p ${esc platform} -i ME:${me} blank.rom -O me.rom
    mkdir $out
    ifdtool -p ${esc platform} -i BIOS:${coreboot}/bios.bin me.rom -O $out/${esc name}.rom

    ifdtool -p ${esc platform} -x $out/${esc name}.rom
    cmp flashregion_0_flashdescriptor.bin ${coreboot}/descriptor.bin
    cmp flashregion_1_bios.bin ${coreboot}/bios.bin
    cmp flashregion_2_intel_me.bin ${me}
    [ "$(dd if=flashregion_2_intel_me.bin bs=1 skip=16 count=4 status=none)" = '$FPT' ]
  ''

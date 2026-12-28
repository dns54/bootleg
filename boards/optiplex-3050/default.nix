# SPDX-License-Identifier: MIT
{
  runCommand,
  coreboot-utils,
  mkCoreboot,
  mkIntelMe,
  mkFullImage,
}:
let
  platform = "sklkbl";

  descriptor =
    runCommand "descriptor-optiplex-3050.bin" { nativeBuildInputs = [ coreboot-utils ]; }
      ''
        # Enable Intel ME HAP bit (disable ME after bring-up).
        ifdtool -p ${platform} -M 1 ${./blobs/descriptor.bin} -O $out
        chmod u+w $out

        # FLMSTR1 (0x80): lock descriptor and ME writes from the host CPU/SMM while allowing ME reads.
        printf '\x00\x0f\xa0\x00' | dd of=$out bs=1 seek=$((0x80)) conv=notrunc

        # FLREG1 + FLREG2 (0x44): shrink Intel ME to 0x001000-0x111fff and expand BIOS to 0x112000-0xffffff.
        printf '\x12\x01\xff\x0f\x01\x00\x11\x01' | dd of=$out bs=1 seek=$((0x44)) conv=notrunc

        # Soft strap (0x307): set Coffee Lake CPU support bit (0x80 -> 0xa0).
        printf '\xa0' | dd of=$out bs=1 seek=$((0x307)) conv=notrunc

        ifdtool -p ${platform} -d $out > layout.txt
        grep -q 'HAP bit is set' layout.txt
        grep -q 'Flash Region 1 (BIOS): 00112000 - 00ffffff' layout.txt
        grep -q 'Flash Region 2 (Intel ME): 00001000 - 00111fff' layout.txt
        grep -q 'FLMSTR1:   0x00a00f00' layout.txt
        [ "$(od -An -tx1 -j $((0x307)) -N1 $out | tr -d ' ')" = a0 ]
      '';

  coreboot = mkCoreboot {
    board = ./.;
    pname = "bootleg-optiplex-3050-capsule";
    inherit descriptor platform;
    fspPackage = "KabylakeFspBinPkg";
    capsuleCert = ../../keys/capsule-root.pem;
    corebootRegion = {
      offset = 1773568;
      size = 15003648;
    };
  };

  me = mkIntelMe {
    platform = "sklkbl-h";
    deguardDelta = "optiplex_3050";
    sha512 = "3231ddb79be81f0a631926fc0e533ee7bce2d10032d7d45e56ae8a9894bcf9b4ca0b4f6fd3bc4daa185a464e771e0bf3d1b771a3180739b6896cec911758145b";
  };
in
{
  optiplex-3050 = mkFullImage {
    pname = "bootleg-optiplex-3050";
    inherit coreboot me platform;
    flashSize = "16M";
  };
  optiplex-3050-capsule = coreboot;
}

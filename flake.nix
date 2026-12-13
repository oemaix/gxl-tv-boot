# SPDX-License-Identifier: GPL-2.0-or-later
{
  description = "GXL television boot loader for S905L-class boxes";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = {
    self,
    nixpkgs,
  }: let
    systems = ["x86_64-linux" "aarch64-linux"];
    forAllSystems = f:
      nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    firmwareRev = "4369a138ca24c5ab932b8cbd1af4504570b709df";
    firmwareHash = "sha256-mGRUwdh3nW4gBwWIYHJGjzkezHxABwcwk/1gVRis7Tc=";
    ubootPin = import ./uboot-pin.nix;
    firmwareOf = pkgs:
      pkgs.fetchFromGitHub {
        owner = "LibreELEC";
        repo = "amlogic-boot-fip";
        rev = firmwareRev;
        sha256 = firmwareHash;
      };
    ubootOf = pkgs:
      pkgs.fetchFromGitHub {
        owner = ubootPin.owner;
        repo = ubootPin.repo;
        rev = ubootPin.rev;
        hash = ubootPin.hash;
      };
    crossPrefix = pkgs: pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc.targetPrefix;
    toolPaths = pkgs: let
      cross = pkgs.pkgsCross.aarch64-multiplatform;
    in
      with pkgs; [
        zsh
        git
        gh
        jq
        nil
        alejandra
        bash
        coreutils
        gawk
        gnugrep
        gnused
        findutils
        gnutar
        gzip
        curl
        cacert
        python3
        gcc
        gnumake
        bison
        flex
        bc
        dtc
        pkg-config
        patch
        openssl
        openssl.dev
        gnutls
        gnutls.dev
        util-linux
        util-linux.dev
        cross.stdenv.cc
      ];
    fipFor = pkgs: let
      firmware = firmwareOf pkgs;
      ubootSrc = ubootOf pkgs;
      prefix = crossPrefix pkgs;
    in
      pkgs.stdenv.mkDerivation {
        pname = "gxl-tv-boot";
        version = ubootPin.tag;
        src = self;
        nativeBuildInputs = toolPaths pkgs;
        hardeningDisable = ["all"];
        dontStrip = true;
        dontConfigure = true;
        buildPhase = ''
          runHook preBuild
          patchShebangs .
          export CROSS_COMPILE=${prefix}
          export FIRMWARE_SRC=${firmware}
          export UBOOT_SRC=${ubootSrc}
          export JOBS=$NIX_BUILD_CORES
          bash scripts/prepare-uboot.sh
          patchShebangs uboot
          export SKIP_UBOOT_PREPARE=yes
          bash scripts/build.sh
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p "$out"
          cp out/u-boot.gxl.sd.bin "$out/u-boot.gxl.sd.bin"
          cp out/uboot/u-boot.bin "$out/u-boot.bin"
          runHook postInstall
        '';
        meta = {
          description = "Packed GXL television FIP";
          platforms = ["x86_64-linux"];
          license = pkgs.lib.licenses.gpl2Plus;
        };
      };
  in {
    packages = forAllSystems (pkgs:
      {
        dev-env = pkgs.buildEnv {
          name = "gxl-tv-dev-env";
          paths = toolPaths pkgs;
        };
      }
      // nixpkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        fip = fipFor pkgs;
        default = fipFor pkgs;
      });

    checks = forAllSystems (pkgs:
      {
        prepare =
          pkgs.runCommand "gxl-tv-prepare-check" {
            nativeBuildInputs = [pkgs.python3 pkgs.git pkgs.patch pkgs.bash];
          } ''
            bash ${self}/scripts/test-prepare.sh
            touch "$out"
          '';
      }
      // nixpkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        fip = let
          built = self.packages.${pkgs.stdenv.hostPlatform.system}.fip;
        in
          pkgs.runCommand "gxl-tv-fip-check" {
            nativeBuildInputs = [pkgs.python3 pkgs.dtc pkgs.bash];
          } ''
            bash ${self}/scripts/check.sh \
              ${built}/u-boot.gxl.sd.bin ${built}/u-boot.bin
            touch "$out"
          '';
      });

    formatter = forAllSystems (pkgs: pkgs.alejandra);

    devShells = forAllSystems (pkgs: let
      devEnv = self.packages.${pkgs.stdenv.hostPlatform.system}.dev-env;
    in {
      default = pkgs.mkShell {
        packages = [devEnv];
        shellHook = ''
          export GXL_TV_DEV_SHELL=1
          export CROSS_COMPILE=${crossPrefix pkgs}
          export PKG_CONFIG_PATH=${devEnv}/lib/pkgconfig''${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}
          export CPATH=${devEnv}/include''${CPATH:+:$CPATH}
          export LIBRARY_PATH=${devEnv}/lib''${LIBRARY_PATH:+:$LIBRARY_PATH}
        '';
      };
    });
  };
}

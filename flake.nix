{
  description = "Patched Linux xpad driver fixing GuliKit KK3 Max wired USB phantom inputs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f:
        nixpkgs.lib.genAttrs supportedSystems (system: f nixpkgs.legacyPackages.${system});

      mkXpadKk3 = { pkgs, kernel ? pkgs.linuxPackages.kernel }:
        pkgs.stdenv.mkDerivation {
          pname = "xpad-kk3";
          version = "0.1.0";

          src = self;

          nativeBuildInputs = kernel.moduleBuildDependencies;
          hardeningDisable = [ "pic" "format" ];

          makeFlags = kernel.makeFlags ++ [
            "KDIR=${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
            "KVER=${kernel.modDirVersion}"
            "INSTALL_MOD_PATH=$(out)"
          ];

          buildPhase = ''
            runHook preBuild
            make $makeFlags -j"$NIX_BUILD_CORES" modules
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            install -Dm644 xpad.ko \
              "$out/lib/modules/${kernel.modDirVersion}/updates/xpad.ko"
            runHook postInstall
          '';

          meta = with pkgs.lib; {
            description = "Linux xpad driver with GuliKit KK3 Max wired USB packet filter";
            homepage = "https://github.com/SlobCoder/xpad-kk3-dkms";
            license = licenses.gpl2Plus;
            platforms = platforms.linux;
          };
        };
    in
    {
      lib = { inherit mkXpadKk3; };

      packages = forAllSystems (pkgs: rec {
        xpad-kk3 = mkXpadKk3 { inherit pkgs; };
        default = xpad-kk3;
      });

      nixosModules.default = { config, lib, pkgs, ... }:
        let
          cfg = config.hardware.xpad-kk3;
        in
        {
          options.hardware.xpad-kk3 = {
            enable = lib.mkEnableOption "patched xpad driver fixing GuliKit KK3 Max wired USB phantom inputs";
            logDropped = lib.mkEnableOption "rate-limited kernel logging for dropped malformed Xbox 360 packets";
          };

          config = lib.mkIf cfg.enable {
            boot.extraModulePackages = [
              (mkXpadKk3 {
                inherit pkgs;
                kernel = config.boot.kernelPackages.kernel;
              })
            ];

            boot.extraModprobeConfig = lib.mkIf cfg.logDropped ''
              options xpad log_dropped=1
            '';
          };
        };
    };
}

{
  description = "mycelia, the one process on a machine that asks the QNTX node";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # "project is more common for use availability than just ground"
    # 「[Opus 5.5] Ground-Code, for libpbt alone: mycelia takes a change of it with nix flake update ground-code.」
    ground-code = {
      url = "github:Ground-Institute/Ground-Code";
      flake = false;
    };
    # "Just use NATS"
    # 「[Fable 5.2] NATS's own C client, built from its sources into mycelia (Makefile, libnats.a).」
    nats-c = {
      url = "github:nats-io/nats.c/v3.15.0";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, ground-code, nats-c }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      libs = pkgs: [ pkgs.sqlite pkgs.curl pkgs.libsodium pkgs.zlib ];
    in {
      # The binary alone. On a Mac the Keychain is a signed Mycelia.app's,
      # which `make install` builds with ~/.config/mycelia/signing.mk.
      packages = forAllSystems (system:
        let pkgs = nixpkgs.legacyPackages.${system};
        in rec {
          mycelia = pkgs.stdenv.mkDerivation {
            pname = "mycelia";
            version = self.shortRev or "dirty";
            src = ./.;
            nativeBuildInputs = [ pkgs.ldc ];
            buildInputs = libs pkgs;
            LIBPBT = "${ground-code}/libpbt";
            NATSC = "${nats-c}";
            buildPhase = "make mycelia";
            installPhase = "install -D -m 0755 mycelia $out/bin/mycelia";
          };
          default = mycelia;
        });

      devShells = forAllSystems (system:
        let pkgs = nixpkgs.legacyPackages.${system};
        in {
          default = pkgs.mkShell {
            LIBPBT = "${ground-code}/libpbt";
            NATSC = "${nats-c}";
            # 「[Fable 5.2] The Linux reading is tested against uptime, free and vmstat (machine_read_test.d).」
            # 「[Fable 5.2] The backlog's pickup is tested against an etcd of the test's own (backlog_run_test).」
            buildInputs = [ pkgs.ldc pkgs.etcd pkgs.nats-server ] ++ libs pkgs ++ pkgs.lib.optionals pkgs.stdenv.isLinux [ pkgs.procps ];
          };
        } // pkgs.lib.optionalAttrs pkgs.stdenv.isDarwin {
          # "the general tendency or move, is to go from homebrew to homemanager"
          # 「[Opus 5.5] What release/macos builds with: this flake's ldc, and libsodium as a static」
          # 「[Opus 5.5] library linked into mycelia. sqlite3, curl and zlib are every Mac's own.」
          macos = pkgs.mkShell {
            buildInputs = [ pkgs.ldc ];
            LIBPBT = "${ground-code}/libpbt";
            NATSC = "${nats-c}";
            SODIUM = "${pkgs.libsodium.overrideAttrs { dontDisableStatic = true; }}/lib/libsodium.a";
          };
        });
    };
}

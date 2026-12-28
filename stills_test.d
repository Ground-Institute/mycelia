module stills_test;

// 「[Opus 5.5] CTFE tests: a failure shows as a compile error.」

import stills;

static assert(unitsOf("") == []);
static assert(unitsOf("nix-daemon.service") == ["nix-daemon.service"]);
static assert(unitsOf(" nix-daemon.service  other.service\t") == ["nix-daemon.service", "other.service"]);

static assert(commandOf(true, ["nix-daemon.service"]) == ["sudo", "-n", "systemctl", "freeze", "nix-daemon.service"]);
static assert(commandOf(false, ["nix-daemon.service"]) == ["sudo", "-n", "systemctl", "thaw", "nix-daemon.service"]);

static assert(lineOf(true, ["nix-daemon.service"]) == "nix-daemon.service stands still: work stands still for memory");
static assert(lineOf(false, ["nix-daemon.service"]) == "nix-daemon.service goes on: memory is calm again");
static assert(refusedOf(true, ["nix-daemon.service"], "sudo: a password is required\n")
    == "nix-daemon.service was not frozen while work stands still for memory: sudo: a password is required");

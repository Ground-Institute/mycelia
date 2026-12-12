// "Mycelia owned in the way that Mycelia will update itself, and the rest without needing the rest"
// 「[Opus 5.5] What app.d says without asking anybody: which app a program is the program of, and」
// 「[Opus 5.5] who signed an app and as what, from what codesign says, and which file is a program.」

import app;

static assert(appOf("/Users/a/.local/lib/mycelia/Mycelia.app/Contents/MacOS/mycelia") == "/Users/a/.local/lib/mycelia/Mycelia.app");
static assert(appOf("/opt/mycelia/bin/mycelia") is null, "a program outside an app is no app's");
static assert(appOf("/var/lib/mycelia/mycelia") is null);
static assert(appOf("/x/Mycelia/Contents/MacOS/mycelia") is null, "a folder not named .app is no app");
static assert(appOf("/x/.app/Contents/MacOS/mycelia") is null, "an app has a name");
static assert(appOf("/x/Mycelia.app/Contents/MacOS/") is null, "an app's folder is no program");
static assert(appOf("Contents/MacOS/mycelia") is null);

enum SHOWN = "Executable=/x/Mycelia.app/Contents/MacOS/mycelia\nIdentifier=a.b\nAuthority=Apple Development: Somebody (ABCDE12345)\nAuthority=Apple Worldwide Developer Relations Certification Authority\nAuthority=Apple Root CA\nTeamIdentifier=ABCDE12345\n";
static assert(authorityIn(SHOWN) == "Apple Development: Somebody (ABCDE12345)", "the first authority is who signed");
static assert(authorityIn("Executable=/x/mycelia\nSignature=adhoc\nTeamIdentifier=not set\n") == "-", "an ad-hoc signature is signed again ad hoc");
static assert(authorityIn("") == "-");

static assert(identifierIn(SHOWN) == "a.b");
static assert(identifierIn("Executable=/x/mycelia\nSignature=adhoc\n") is null);

static assert(machO([0xcf, 0xfa, 0xed, 0xfe, 0x0c]), "a 64-bit program");
static assert(machO([0xca, 0xfe, 0xba, 0xbe]), "a fat program");
static assert(!machO([0x23, 0x21, 0x2f, 0x62]), "a script is no program");
static assert(!machO([0xcf, 0xfa]));

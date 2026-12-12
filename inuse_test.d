module inuse_test;

// 「[Opus 5.5] CTFE tests — failure shows as a compile error.」

// "but only one user is allowed to be truly active at a time"
import inuse : mayRun;

// "if a user is actually active, it should not let another user start services"
// 「[Opus 5.5] A user's services run while the machine is held by nobody, or by that user.」
static assert(mayRun("wren", []));
static assert(mayRun("wren", ["wren"]));
static assert(!mayRun("wren", ["otto"]));
static assert(!mayRun("wren", ["wren", "otto"]), "a machine two hold is held by another too");

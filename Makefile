.PHONY: test install

PREFIX ?= $(HOME)/.local

# Every recipe runs with the compiler and libraries flake.lock pins, the ones CI
# builds with. Outside the pinned shell make enters it and runs the same goals
# there (Ground-Code's Makefile: Homebrew's ldc2 is x86_64 on an arm64 Mac).
PINNED := $(findstring /nix/store/,$(shell command -v ldc2))

ifeq ($(PINNED),)
GOALS := $(or $(MAKECMDGOALS),mycelia)
.PHONY: $(GOALS)
$(firstword $(GOALS)):
	nix develop .#default --command make $(GOALS)
ifneq ($(words $(GOALS)),1)
$(wordlist 2,$(words $(GOALS)),$(GOALS)):
	@:
endif
else

# "so, why would the part that asks the node, not be able to be its own tiny binary"
# "its not even like it needs to be -betterC"
# 「[Fable 5.2] D whole, with its runtime: the modules below and what they link.」
# "project is more common for use availability than just ground"
# 「[Opus 5.5] The pbt reader is libpbt, in Ground-Code, at the commit flake.lock pins; the dev shell names it.」
LIBPBT ?= $(error LIBPBT names no libpbt: the dev shells name it, and release/linux fetches it at the commit flake.lock pins)
PBT = $(LIBPBT)/pbt/read.d $(LIBPBT)/pbt/common.d $(LIBPBT)/pbt/said.d
SOURCES = bin/mycelia.d mycelia.d camefrom.d homes.d running.d carried.d hands.d refused.d sacred_error.d etcd.d backlog.d deploys.d pushed.d tmux.d qntx.d statusline.d sql.d named.d probe.d json.d lasts.d \
          http.d asks.d said.d held.d zbuf.d token.d signed.d dq/sign.d unbroken.d machine.d ready.d says.d sent.d went.d inuse.d leaves.d serves.d puts.d app.d stands.d claude.d herdr.d seal.d tree.d room.d released.d stills.d sky.d asked.d activity.d carries.d incident.d $(PBT)
LIBS = -L-lsqlite3 -L-lcurl -L-lsodium -L-lz

# "Just use NATS"
# 「[Fable 5.2] NATS's own C client, from the sources flake.lock pins; the dev shells name them, and」
# 「[Fable 5.2] release/linux fetches them. It is built without TLS: mycelia asks this machine's own.」
NATSC ?= $(error NATSC names no nats.c: the dev shells name it, and release/linux fetches it at the commit flake.lock pins)
NATSC_FLAGS ?= $(if $(filter Linux,$(shell uname -s)),-D_GNU_SOURCE)
libnats.a:
	mkdir -p nats-o
	for f in $(NATSC)/src/*.c $(NATSC)/src/unix/*.c $(NATSC)/src/glib/*.c; do \
	  $(CC) -c -O2 -D_REENTRANT $(NATSC_FLAGS) -I$(NATSC)/src -o nats-o/$$(basename $$(dirname $$f))-$$(basename $$f .c).o $$f || exit 1; done
	ar rcs $@ nats-o/*.o
carry.o: carry.c
	$(CC) -c -O2 $(NATSC_FLAGS) -I$(NATSC)/src -o $@ carry.c
# 「[Opus 5.6] A session that ended is answered for 10 seconds, and not a day: carried_run_test.d waits for that to end.」
# 「[Opus 5.6] It is watched, and NATS's client is, so that memory that is read after it was let go ends the test there」
# 「[Opus 5.6] and is said with who let it go: without this it is read as if nothing was wrong.」
# 「[Opus 5.6] On Linux alone. The pinned clang's AddressSanitizer (21.1.8) stands still on macOS 26.7.3 before main,」
# 「[Opus 5.6] in an empty program too: it waits for its own lock (sampled in run 51846162421). A Mac runs the same」
# 「[Opus 5.6] test unwatched.」
WATCHED_BY = $(if $(filter Linux,$(shell uname -s)),-fsanitize=address)
WATCHED = -g -O1 -fno-omit-frame-pointer $(WATCHED_BY)
carry_watched.o: carry.c
	$(CC) -c $(WATCHED) $(NATSC_FLAGS) -DENDED_HEARD=10 -DMOST_HEARD=10 -I$(NATSC)/src -o $@ carry.c
libnats_watched.a:
	mkdir -p nats-watched
	for f in $(NATSC)/src/*.c $(NATSC)/src/unix/*.c $(NATSC)/src/glib/*.c; do \
	  $(CC) -c $(WATCHED) -D_REENTRANT $(NATSC_FLAGS) -I$(NATSC)/src -o nats-watched/$$(basename $$(dirname $$f))-$$(basename $$f .c).o $$f || exit 1; done
	ar rcs $@ nats-watched/*.o
carry_test.o: carry_test.c
	$(CC) -c -O2 $(NATSC_FLAGS) -I$(NATSC)/src -o $@ carry_test.c

# "mycelia connect needs to also be a thing"
# The Keychain (touch.c), and the door the browser comes back to (door.m).
touch.o: touch.c
	clang -c -o $@ touch.c
door.o: door.m
	clang -c -fobjc-arc -o $@ door.m
# A machine with no Keychain and no door, as k: mycelia asks the node and keeps
# what it learns there, and a press made on it says it is the Mac's to make.
touch_none.o: touch_none.c
	$(CC) -c -o $@ touch_none.c
# "maybe that should just be the thing that owns this actually,"
# "the linux reading is actually important"
# 「[Fable 5.2] The machine, as its kernel says it: the Mac's (machine_mac.c), and Linux's, as k's」
# 「[Fable 5.2] and q's (machine_linux.c).」
machine_mac.o: machine_mac.c
	clang -c -o $@ machine_mac.c
machine_linux.o: machine_linux.c
	$(CC) -c -o $@ machine_linux.c
machine_weight.o: machine_weight.c
	$(CC) -c -o $@ machine_weight.c
ifeq ($(shell uname -s),Darwin)
MACHINE = machine_mac.o
MACHINE_LIBS = -L-framework -LIOKit -L-framework -LCoreFoundation -L-framework -LCoreGraphics
OWN = touch.o door.o $(MACHINE) carry.o libnats.a
OWN_LIBS = -L-framework -LSecurity -L-framework -LCoreFoundation -L-framework -LAppKit -L-framework -LFoundation -L-framework -LLocalAuthentication -L-framework -LIOKit -L-framework -LCoreGraphics
else
MACHINE = machine_linux.o
MACHINE_LIBS =
OWN = touch_none.o $(MACHINE) carry.o libnats.a
OWN_LIBS =
endif
# 「[Opus 5.5] The modules, for release/linux, which builds them without make's pinned shell.」
sources:
	@echo $(SOURCES)

mycelia: $(SOURCES) $(OWN)
	ldc2 -of=$@ -I=. -I=$(LIBPBT) $(SOURCES) $(OWN) $(LIBS) $(OWN_LIBS)

# "kept. kept bro, i want to put my finger on, and then not have to thing about it anymore"
# The person's session lives in a Keychain group only a binary signed with the
# team's profile sees, so mycelia is an app: the binary, the profile, and a
# signature naming the group. How this Mac signs is its own, outside the tree.
# The app answers mycelia://, the door the node sends the browser back to, and
# shows nothing: no Dock icon, no menu.
-include $(HOME)/.config/mycelia/signing.mk
Mycelia.app: mycelia
	@test -n "$(MYCELIA_IDENTITY)" || { echo "Mycelia.app: ~/.config/mycelia/signing.mk names no MYCELIA_IDENTITY to sign with"; exit 1; }
	rm -rf $@ && mkdir -p $@/Contents/MacOS
	cp mycelia $@/Contents/MacOS/mycelia
	cp "$(MYCELIA_PROFILE)" $@/Contents/embedded.provisionprofile
	printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
		'<key>CFBundleIdentifier</key><string>$(MYCELIA_BUNDLE)</string>' \
		'<key>CFBundleExecutable</key><string>mycelia</string>' \
		'<key>CFBundlePackageType</key><string>APPL</string>' \
		'<key>LSUIElement</key><true/>' \
		'<key>CFBundleURLTypes</key><array><dict>' \
		'<key>CFBundleURLName</key><string>$(MYCELIA_BUNDLE).door</string>' \
		'<key>CFBundleURLSchemes</key><array><string>mycelia</string></array>' \
		'</dict></array>' '</dict></plist>' > $@/Contents/Info.plist
	printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
		'<key>com.apple.application-identifier</key><string>$(MYCELIA_TEAM).$(MYCELIA_BUNDLE)</string>' \
		'<key>com.apple.developer.team-identifier</key><string>$(MYCELIA_TEAM)</string>' \
		'<key>keychain-access-groups</key><array><string>$(MYCELIA_TEAM).$(MYCELIA_BUNDLE)</string></array>' \
		'</dict></plist>' > mycelia.entitlements
	codesign -f -s $(MYCELIA_IDENTITY) --entitlements mycelia.entitlements $@

# CTFE tests compile or fail to; named's and signed's run.
TEST_OUT = build
test: $(MACHINE) machine_weight.o carry.o carry_watched.o carry_test.o libnats.a libnats_watched.a
	mkdir -p $(TEST_OUT)
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) json.d json_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) lasts.d json.d lasts_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) sql.d sql_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) qntx.d json.d qntx_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) probe.d qntx.d json.d http.d zbuf.d probe_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) tmux.d statusline.d json.d tmux_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) mycelia.d refused.d sacred_error.d zbuf.d tmux.d statusline.d json.d mycelia_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) etcd.d mycelia.d refused.d sacred_error.d zbuf.d tmux.d statusline.d json.d etcd_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) backlog.d backlog_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) deploys.d etcd.d deploys_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) went.d asks.d http.d went_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) sent.d went.d deploys.d etcd.d sent_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) room.d room_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) pushed.d lasts.d probe.d qntx.d mycelia.d refused.d sacred_error.d zbuf.d tmux.d statusline.d json.d pushed_test.d
	ldc2 -of=$(TEST_OUT)/pushed-run-test -I=. -I=$(LIBPBT) $(filter-out bin/mycelia.d,$(SOURCES)) pushed_run_test.d carry.o libnats.a $(MACHINE) $(LIBS) $(MACHINE_LIBS)
	$(TEST_OUT)/pushed-run-test
	ldc2 -of=$(TEST_OUT)/named-test -I=. -I=$(LIBPBT) named.d named_test.d
	$(TEST_OUT)/named-test
	ldc2 -of=$(TEST_OUT)/refused-test -I=. -I=$(LIBPBT) refused.d sacred_error.d zbuf.d refused_test.d
	$(TEST_OUT)/refused-test
	ldc2 -unittest -main -of=$(TEST_OUT)/signed-test -I=. -I=$(LIBPBT) signed.d dq/sign.d sacred_error.d signed_test.d zbuf.d token.d -L-lsodium
	$(TEST_OUT)/signed-test
	ldc2 -unittest -main -of=$(TEST_OUT)/tmux-test -I=. -I=$(LIBPBT) tmux.d statusline.d json.d qntx.d tmux_test.d
	$(TEST_OUT)/tmux-test
	ldc2 -unittest -main -of=$(TEST_OUT)/camefrom-test -I=. -I=$(LIBPBT) camefrom.d camefrom_test.d signed.d dq/sign.d sacred_error.d zbuf.d token.d -L-lsodium
	$(TEST_OUT)/camefrom-test
	ldc2 -unittest -main -of=$(TEST_OUT)/homes-test -I=. -I=$(LIBPBT) homes_test.d homes.d camefrom.d sql.d said.d signed.d dq/sign.d sacred_error.d zbuf.d token.d -L-lsodium -L-lsqlite3
	$(TEST_OUT)/homes-test
	ldc2 -of=$(TEST_OUT)/carried-run-test -I=. -I=$(LIBPBT) carried_run_test.d carried.d hands.d camefrom.d homes.d sql.d said.d signed.d dq/sign.d sacred_error.d zbuf.d token.d carry_watched.o carry_test.o libnats_watched.a -L-lsodium -L-lsqlite3 $(addprefix -Xcc=,$(WATCHED_BY))
	ASAN_OPTIONS=detect_leaks=0 $(TEST_OUT)/carried-run-test
	ldc2 -of=$(TEST_OUT)/carried-several-run-test -I=. -I=$(LIBPBT) carried_several_run_test.d carried.d hands.d camefrom.d homes.d sql.d said.d signed.d dq/sign.d sacred_error.d zbuf.d token.d carry_watched.o carry_test.o libnats_watched.a -L-lsodium -L-lsqlite3 $(addprefix -Xcc=,$(WATCHED_BY))
	ASAN_OPTIONS=detect_leaks=0 $(TEST_OUT)/carried-several-run-test
	ldc2 -of=$(TEST_OUT)/hands-run-test -I=. -I=$(LIBPBT) hands_run_test.d carried.d hands.d camefrom.d homes.d sql.d said.d signed.d dq/sign.d sacred_error.d zbuf.d token.d carry_watched.o carry_test.o libnats_watched.a -L-lsodium -L-lsqlite3 $(addprefix -Xcc=,$(WATCHED_BY))
	ASAN_OPTIONS=detect_leaks=0 $(TEST_OUT)/hands-run-test
	ldc2 -of=$(TEST_OUT)/unbroken-test -I=. -I=$(LIBPBT) unbroken.d unbroken_test.d
	$(TEST_OUT)/unbroken-test
	ldc2 -of=$(TEST_OUT)/asks-test -I=. -I=$(LIBPBT) asks.d asks_test.d said.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d -L-lcurl -L-lsodium
	$(TEST_OUT)/asks-test
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) machine.d machine_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) inuse.d inuse_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) ready.d ready_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) stills.d stills_test.d
	ldc2 -of=$(TEST_OUT)/leaves-run-test -I=. -I=$(LIBPBT) leaves.d stills.d said.d leaves_run_test.d
	$(TEST_OUT)/leaves-run-test
	ldc2 -of=$(TEST_OUT)/held-test -I=. -I=$(LIBPBT) held.d said.d held_test.d
	$(TEST_OUT)/held-test
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) sky.d sky_test.d
	ldc2 -of=$(TEST_OUT)/serves-test -I=. -I=$(LIBPBT) serves_test.d serves.d $(PBT) sacred_error.d refused.d zbuf.d
	$(TEST_OUT)/serves-test
	ldc2 -of=$(TEST_OUT)/machine-read-test -I=. -I=$(LIBPBT) machine.d machine_read_test.d $(MACHINE) machine_weight.o $(MACHINE_LIBS)
	$(TEST_OUT)/machine-read-test
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) puts.d room.d app.d puts_test.d
	ldc2 -c -od=$(TEST_OUT) -I=. -I=$(LIBPBT) app.d app_test.d
	ldc2 -of=$(TEST_OUT)/puts-run-test -I=. -I=$(LIBPBT) puts.d room.d app.d stands.d claude.d herdr.d seal.d tree.d puts_run_test.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d serves.d $(PBT) refused.d said.d released.d -L-lcurl -L-lsodium -L-lz
	$(TEST_OUT)/puts-run-test
	ldc2 -d-version=PutsHeld -of=$(TEST_OUT)/puts-deploy-test -I=. -I=$(LIBPBT) puts.d room.d app.d stands.d claude.d herdr.d seal.d tree.d puts_deploy_test.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d serves.d $(PBT) refused.d said.d released.d -L-lcurl -L-lsodium -L-lz
	$(TEST_OUT)/puts-deploy-test
	ldc2 -of=$(TEST_OUT)/sky-run-test -I=. -I=$(LIBPBT) sky.d hands.d asked.d said.d stills.d sky_run_test.d
	$(TEST_OUT)/sky-run-test
	ldc2 -of=$(TEST_OUT)/activity-run-test -I=. -I=$(LIBPBT) activity.d asked.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d said.d activity_run_test.d -L-lcurl -L-lsodium
	$(TEST_OUT)/activity-run-test
	ldc2 -of=$(TEST_OUT)/carries-run-test -I=. -I=$(LIBPBT) carries.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d said.d node_standin.d carries_run_test.d -L-lcurl -L-lsodium
	$(TEST_OUT)/carries-run-test
	ldc2 -of=$(TEST_OUT)/incident-run-test -I=. -I=$(LIBPBT) incident.d carries.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d said.d node_standin.d incident_run_test.d -L-lcurl -L-lsodium
	$(TEST_OUT)/incident-run-test
	ldc2 -of=$(TEST_OUT)/tree-run-test -I=. -I=$(LIBPBT) tree.d tree_run_test.d -L-lz
	$(TEST_OUT)/tree-run-test
	ldc2 -of=$(TEST_OUT)/seal-run-test -I=. -I=$(LIBPBT) seal.d tree.d seal_run_test.d -L-lsodium -L-lz
	$(TEST_OUT)/seal-run-test
	ldc2 -of=$(TEST_OUT)/stands-run-test -I=. -I=$(LIBPBT) stands_run_test.d puts.d room.d app.d stands.d claude.d herdr.d seal.d tree.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d serves.d $(PBT) refused.d said.d released.d -L-lcurl -L-lsodium -L-lz
	$(TEST_OUT)/stands-run-test
	ldc2 -of=$(TEST_OUT)/claude-run-test -I=. -I=$(LIBPBT) claude_run_test.d claude.d herdr.d puts.d room.d app.d stands.d seal.d tree.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d serves.d $(PBT) refused.d said.d released.d -L-lcurl -L-lsodium -L-lz
	$(TEST_OUT)/claude-run-test
	ldc2 -of=$(TEST_OUT)/herdr-run-test -I=. -I=$(LIBPBT) herdr_run_test.d claude.d herdr.d puts.d room.d app.d stands.d seal.d tree.d http.d zbuf.d token.d signed.d dq/sign.d sacred_error.d serves.d $(PBT) refused.d said.d released.d -L-lcurl -L-lsodium -L-lz
	$(TEST_OUT)/herdr-run-test
	ldc2 -of=$(TEST_OUT)/backlog-run-test -I=. -I=$(LIBPBT) $(filter-out bin/mycelia.d,$(SOURCES)) backlog_run_test.d carry.o libnats.a $(MACHINE) $(LIBS) $(MACHINE_LIBS)
	sh backlog_run_test.sh $(TEST_OUT)/backlog-run-test
	ldc2 -of=$(TEST_OUT)/collected-run-test -I=. -I=$(LIBPBT) $(filter-out bin/mycelia.d,$(SOURCES)) collected_run_test.d carry.o libnats.a $(MACHINE) $(LIBS) $(MACHINE_LIBS)
	sh backlog_run_test.sh $(TEST_OUT)/collected-run-test
	ldc2 -of=$(TEST_OUT)/deploys-run-test -I=. -I=$(LIBPBT) $(filter-out bin/mycelia.d,$(SOURCES)) deploys_run_test.d carry.o libnats.a $(MACHINE) $(LIBS) $(MACHINE_LIBS)
	sh deploys_run_test.sh $(TEST_OUT)/deploys-run-test
	ldc2 -of=$(TEST_OUT)/running-run-test -I=. -I=$(LIBPBT) $(filter-out bin/mycelia.d,$(SOURCES)) running_run_test.d carry.o libnats.a $(MACHINE) $(LIBS) $(MACHINE_LIBS)
	sh deploys_run_test.sh $(TEST_OUT)/running-run-test
	ldc2 -of=$(TEST_OUT)/sent-run-test -I=. -I=$(LIBPBT) $(filter-out bin/mycelia.d,$(SOURCES)) sent_run_test.d carry.o libnats.a $(MACHINE) $(LIBS) $(MACHINE_LIBS)
	sh deploys_run_test.sh $(TEST_OUT)/sent-run-test
	ldc2 -of=$(TEST_OUT)/says-run-test -I=. -I=$(LIBPBT) $(filter-out bin/mycelia.d,$(SOURCES)) says_run_test.d carry.o libnats.a $(MACHINE) $(LIBS) $(MACHINE_LIBS)
	$(TEST_OUT)/says-run-test

# The app lives under PREFIX/lib, and ~/.local/bin/mycelia points into it,
# which is what launchd and systemd run. Renamed into place, never copied over
# the one running (Ground-Code's Makefile, 2026-09-14: a binary cp wrote over
# was SIGKILLed on every launch). The app is registered for mycelia://.
ifeq ($(shell uname -s),Darwin)
install: Mycelia.app
	mkdir -p $(PREFIX)/bin $(PREFIX)/lib/mycelia
	rm -rf $(PREFIX)/lib/mycelia/Mycelia.app.new && cp -R Mycelia.app $(PREFIX)/lib/mycelia/Mycelia.app.new
	rm -rf $(PREFIX)/lib/mycelia/Mycelia.app && mv $(PREFIX)/lib/mycelia/Mycelia.app.new $(PREFIX)/lib/mycelia/Mycelia.app
	ln -sfn ../lib/mycelia/Mycelia.app/Contents/MacOS/mycelia $(PREFIX)/bin/mycelia
	/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f $(PREFIX)/lib/mycelia/Mycelia.app
else
install: mycelia
	mkdir -p $(PREFIX)/bin
	cp mycelia $(PREFIX)/bin/mycelia.new && mv -f $(PREFIX)/bin/mycelia.new $(PREFIX)/bin/mycelia
endif

endif

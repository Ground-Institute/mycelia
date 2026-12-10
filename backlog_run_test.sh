#!/bin/sh
# 「[Fable 5.2] Runs the test named first against an etcd of its own: started on loopback ports」
# 「[Fable 5.2] nobody else uses, in a folder nobody else uses, and stopped when the test ends.」
# 「[Fable 5.2] As QNTX's scripts/with-etcd.sh does it.」
#
# "names and collections and just smaller things, messages say's status"
# 「[Fable 5.2] It authenticates, as q, k and l's does: the test's mycelia asks as the user」
# 「[Fable 5.2] picks, whose role reaches /backlog/ and nothing else, and the test itself puts」
# 「[Fable 5.2] items there as root, as whoever fills the backlog would with its own user. What」
# 「[Fable 5.2] etcd gives a user to ask with lasts one second here, so the test sees mycelia」
# 「[Fable 5.2] ask to be let in again.」
set -eu
test=$1
dir=$(mktemp -d)
pid=""
stop() {
    if [ -n "$pid" ]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    rm -rf "$dir"
}
trap stop EXIT

free_port() {
    python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()'
}

started=""
for attempt in 1 2 3 4 5; do
    client="http://127.0.0.1:$(free_port)"
    peer="http://127.0.0.1:$(free_port)"
    rm -rf "$dir/data"
    etcd --name backlog-test --data-dir "$dir/data" \
        --listen-client-urls "$client" --advertise-client-urls "$client" \
        --listen-peer-urls "$peer" --initial-advertise-peer-urls "$peer" \
        --initial-cluster "backlog-test=$peer" \
        --auth-token-ttl 1 \
        --log-outputs "$dir/etcd.log" >/dev/null 2>&1 &
    pid=$!
    for _ in $(seq 1 100); do
        if etcdctl --endpoints "$client" endpoint health >/dev/null 2>&1; then
            started=yes
            break
        fi
        if ! kill -0 "$pid" 2>/dev/null; then
            break
        fi
        sleep 0.1
    done
    [ -n "$started" ] && break
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    pid=""
    if ! grep -q "address already in use" "$dir/etcd.log" 2>/dev/null; then
        cat "$dir/etcd.log" >&2
        exit 1
    fi
done
if [ -z "$started" ]; then
    cat "$dir/etcd.log" >&2
    exit 1
fi

# 「[Fable 5.2] The passwords are made here and kept in files, as a node's is. The one of」
# 「[Fable 5.2] picks carries a quote and a backslash: it is still that password when asked with.」
python3 -c 'import secrets; print(secrets.token_hex(16))' > "$dir/root-password"
python3 -c 'import secrets; print("a\"b\\" + secrets.token_hex(16))' > "$dir/picks-password"
ctl="etcdctl --endpoints $client"
{
    $ctl user add "root:$(cat "$dir/root-password")"
    $ctl user grant-role root root
    $ctl role add picks
    $ctl role grant-permission --prefix picks readwrite /backlog/
    $ctl user add "picks:$(cat "$dir/picks-password")"
    $ctl user grant-role picks picks
    $ctl auth enable
} >"$dir/setup.log" 2>&1 || { cat "$dir/setup.log" >&2; exit 1; }

QNTX_ETCD_ENDPOINT="$client" QNTX_ETCD_USER=picks QNTX_ETCD_PASSWORD_FILE="$dir/picks-password" \
    RAMEN_BACKLOG="$dir/backlog" BACKLOG_TEST_ROOT_PASSWORD_FILE="$dir/root-password" "$test"

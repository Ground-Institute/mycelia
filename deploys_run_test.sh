#!/bin/sh
# 「[Fable 5.2] Runs the test named first against an etcd of its own: started on loopback ports」
# 「[Fable 5.2] nobody else uses, in a folder nobody else uses, and stopped when the test ends.」
# 「[Fable 5.2] As QNTX's scripts/with-etcd.sh does it.」
#
# "the way to think of etcd is cluster wide right?"
# 「[Opus 5.5] It authenticates, as the cluster's does: the test's mycelia is T, and asks as the」
# 「[Opus 5.5] user mycelia, whose role reaches /deploy/ and /deployed/; the test puts deploys」
# 「[Opus 5.5] there as root, as the node that is asked for one would. The first member it names」
# 「[Opus 5.5] answers nobody, so mycelia is seen to give way to the next.」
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
    etcd --name deploys-test --data-dir "$dir/data" \
        --listen-client-urls "$client" --advertise-client-urls "$client" \
        --listen-peer-urls "$peer" --initial-advertise-peer-urls "$peer" \
        --initial-cluster "deploys-test=$peer" \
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

python3 -c 'import secrets; print(secrets.token_hex(16))' > "$dir/root-password"
python3 -c 'import secrets; print(secrets.token_hex(16))' > "$dir/deploys-password"
ctl="etcdctl --endpoints $client"
{
    $ctl user add "root:$(cat "$dir/root-password")"
    $ctl user grant-role root root
    $ctl role add deploys
    $ctl role grant-permission --prefix deploys readwrite /deploy/
    $ctl role grant-permission --prefix deploys readwrite /deployed/
    $ctl role grant-permission --prefix deploys readwrite /running/
    $ctl role grant-permission --prefix deploys readwrite /machine/
    $ctl role grant-permission --prefix deploys readwrite /away/
    $ctl role grant-permission --prefix deploys read /limit/
    $ctl role grant-permission --prefix deploys readwrite /sent/
    $ctl user add "mycelia:$(cat "$dir/deploys-password")"
    $ctl user grant-role mycelia deploys
    $ctl auth enable
} >"$dir/setup.log" 2>&1 || { cat "$dir/setup.log" >&2; exit 1; }

QNTX_ETCD_ENDPOINT="http://127.0.0.1:$(free_port),$client" QNTX_ETCD_USER=mycelia QNTX_ETCD_PASSWORD_FILE="$dir/deploys-password" \
    MYCELIA_NODE=T BACKLOG_TEST_ROOT_PASSWORD_FILE="$dir/root-password" "$test"

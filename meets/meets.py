#!/usr/bin/env python3
# "is the issue we were using NATS as a database in a sense?"
#
# 「[Opus 5.6] The two halves, met: laye-front and mycelia as CI built them, two layes and two machines,」
# 「[Opus 5.6] one etcd and three NATS servers, all made here and gone after. Stood in for are the person,」
# 「[Opus 5.6] whose release is written into etcd as laye writes one, the session, which is a process that」
# 「[Opus 5.6] sleeps, and ground, of which only the store is here.」
import base64, json, os, pathlib, shutil, signal, sqlite3, subprocess, sys, time, urllib.request
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives import serialization as ser

NEW_LAYE, OLD_LAYE, NEW_MYC, OLD_MYC, ETCD, NATS = [os.path.abspath(p) for p in sys.argv[1:7]]
ROOT = pathlib.Path(sys.argv[7]).absolute()
A58 = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz'
failed, procs = [], []
T0 = time.time()


def say(*a): print('%7.2f' % (time.time() - T0), *a, flush=True)


def check(ok, what, beside=''):
    say('ok  ' if ok else 'FAIL', what, '' if ok else ': ' + str(beside)[:1500])
    if not ok: failed.append(what)


def did_of(pub):
    n = int.from_bytes(b'\xed\x01' + pub, 'big'); s = ''
    while n: n, r = divmod(n, 58); s = A58[r] + s
    return 'did:key:z' + s


def pub_of(did):
    n = 0
    for c in did[len('did:key:z'):]: n = n * 58 + A58.index(c)
    return n.to_bytes(34, 'big')[2:]


def nkey(pub):
    raw = bytes([20 << 3]) + pub; crc = 0
    for b in raw:
        crc ^= b << 8
        for _ in range(8): crc = ((crc << 1) ^ 0x1021 if crc & 0x8000 else crc << 1) & 0xffff
    return base64.b32encode(raw + crc.to_bytes(2, 'little')).decode().rstrip('=')


def pub_of_seed(n):
    k = Ed25519PrivateKey.from_private_bytes(n.to_bytes(32, 'big'))
    return k.public_key().public_bytes(ser.Encoding.Raw, ser.PublicFormat.Raw)


def start(name, args, env=None, cwd=None):
    log = open(ROOT / (name + '.log'), 'ab')
    p = subprocess.Popen(args, stdout=log, stderr=log, env=env, cwd=cwd, stdin=subprocess.DEVNULL)
    p.name = name; procs.append(p); return p


def stop(p, how=signal.SIGKILL):
    if p.poll() is None: p.send_signal(how); p.wait()
    procs.remove(p)


def log(name): return (ROOT / (name + '.log')).read_text(errors='replace')


def until(so, secs, every=.1):
    end = time.time() + secs
    while time.time() < end:
        if so(): return True
        time.sleep(every)
    return bool(so())


def etcd(path, body, t=5):
    r = urllib.request.Request('http://127.0.0.1:12379' + path, json.dumps(body).encode(), {'Content-Type': 'application/json'})
    return json.load(urllib.request.urlopen(r, timeout=t))


b64 = lambda s: base64.b64encode(s.encode()).decode()


def held(prefix):
    a = etcd('/v3/kv/range', {'key': b64(prefix), 'range_end': b64(prefix[:-1] + chr(ord(prefix[-1]) + 1))})
    return {base64.b64decode(k['key']).decode(): json.loads(base64.b64decode(k['value'])) for k in a.get('kvs', [])}


def news(): return held('/news/')


count = [0]


def release(did, called, ago=0):
    # 「[Opus 5.6] As collected.rs writes one: the News, and the Task of what was said.」
    count[0] += 1; id_ = 'met%d' % count[0]
    n = {'id': id_, 'for': 'google:1', 'name': 'Fia to ' + called, 'note': 'send the export ' + id_, 'to': called, 'did': did,
         'from': 'did:key:z6MkFia', 'tasks': ['task-' + id_], 'until': int(time.time()) - ago + 86400}
    t = {'id': 'task-' + id_, 'context': 'c', 'state': 'TASK_STATE_WORKING', 'says': '', 'to': called, 'did': did}
    for k, v in (('/tasks/task-' + id_, t), ('/news/' + id_, n)): etcd('/v3/kv/put', {'key': b64(k), 'value': b64(json.dumps(v))})
    return id_


def stream():
    # 「[Opus 5.6] Messages on SAID, by the server that leads it; None while there is no stream.」
    for i in range(3):
        try: j = json.load(urllib.request.urlopen('http://127.0.0.1:%d/jsz?accounts=1&streams=1' % (18222 + i), timeout=3))
        except OSError: continue
        for a in j.get('account_details', []):
            for s in a.get('stream_detail', []):
                if s['name'] == 'SAID' and s.get('cluster', {}).get('leader') == 'n%d' % i: return s['state']['messages']


# 「[Opus 5.6] mycelia takes for a session's id what Claude Code gives one: hex and dashes (camefrom.d, anId).」
id_of = lambda s: '%s-0000-4000-8000-000000000000' % s.encode().hex()[:8].ljust(8, '0')


class Machine:
    def __init__(self, name, seed, sessions):
        self.name, self.home = name, ROOT / name
        self.did = did_of(pub_of_seed(seed)); self.pub = pub_of_seed(seed); self.sleeps = {}; self.p = None
        for d in ('.qntx/sessions', '.claude/sessions', '.local/share/ground', '.local/state/ug'): (self.home / d).mkdir(parents=True)
        self.secret('.qntx/key', seed)
        self.did_of = {}
        for s, k in sessions.items():
            (self.home / '.qntx/sessions' / id_of(s)).mkdir(); self.secret('.qntx/sessions/%s/key' % id_of(s), k); self.did_of[s] = did_of(pub_of_seed(k))
        self.db = self.home / '.local/share/ground/ground.db'
        c = sqlite3.connect(self.db)
        c.execute('CREATE TABLE attestations (id TEXT PRIMARY KEY, subjects TEXT, predicates TEXT, contexts TEXT, actors TEXT, timestamp TEXT, source TEXT, attributes TEXT)')
        c.execute('CREATE TABLE put_there (id TEXT)')
        c.execute('CREATE TRIGGER shown AFTER INSERT ON attestations BEGIN INSERT INTO put_there VALUES (NEW.id); END')
        c.commit(); c.close()

    def secret(self, at, n):
        f = self.home / at; f.write_text('%064x\n' % n); f.chmod(0o600)

    def runs(self, s):
        self.sleeps[s] = subprocess.Popen(['sleep', '3600'])
        (self.home / '.claude/sessions' / (id_of(s) + '.json')).write_text(json.dumps({'sessionId': id_of(s), 'pid': self.sleeps[s].pid}))

    def ends(self, s):
        self.sleeps[s].kill(); self.sleeps[s].wait(); (self.home / '.claude/sessions' / (id_of(s) + '.json')).unlink()

    def mycelia(self, binary):
        env = {'HOME': str(self.home), 'PATH': os.environ['PATH'], 'MYCELIA_NATS': 'nats://127.0.0.1:14222'}
        self.p = start('mycelia-' + self.name, [binary], env, self.home)

    def has(self, id_):
        # 「[Opus 5.6] How often it was put before the session, and not whether a row is there: mycelia puts one」
        # 「[Opus 5.6] with OR IGNORE. And how often mycelia says that it put it.」
        c = sqlite3.connect(self.db, timeout=10)
        r = c.execute('SELECT count(*) FROM put_there WHERE id = ?1', ('immediate:news:' + id_,)).fetchone()[0]
        c.close(); return max(r, log('mycelia-' + self.name).count(' ' + id_ + ' is with '))


class Laye:
    def __init__(self, name, port):
        self.name, self.port, self.at = name, port, ROOT / name
        self.at.mkdir(); self.p = None

    def start(self, binary, nats=True):
        (self.at / 'laye.toml').write_text('\n'.join([
            'listen = "127.0.0.1:%d"' % self.port, 'key = "%s/key"' % self.at, 'held = "%s/held.jsonl"' % self.at,
            'invitations = "%s/invitations.jsonl"' % self.at, 'ceremony = "http://127.0.0.1:9"',
            'public_origins = ["http://127.0.0.1:%d"]' % self.port, 'root_identities = ["did:key:z6MkRoot"]', 'binding_signers = []',
            'issuer = "http://127.0.0.1:%d"' % self.port, '[qntx]', 'origin = "http://127.0.0.1:9"', 'did = "did:key:z6MkNode"',
            '[names]', 'etcd = "http://127.0.0.1:12379"', 'admitters = []',
            '[passkeys]', 'rp_id = "localhost"', 'origins = ["http://127.0.0.1:%d"]' % self.port]
            + (['[nats]', 'at = "nats://127.0.0.1:14223"', 'replicas = 3'] if nats else [])) + '\n')
        before = len(log(self.name)) if (ROOT / (self.name + '.log')).exists() else 0
        self.p = start(self.name, [binary, str(self.at / 'laye.toml')])
        came = lambda: [l for l in log(self.name)[before:].splitlines() if l.startswith('{') and '"listening"' in l]
        if not until(lambda: came() or self.p.poll() is not None, 70) or not came(): raise SystemExit('laye did not start: ' + log(self.name)[-2000:])
        self.did = json.loads(came()[0])['did']


def main():
    ROOT.mkdir(parents=True)
    etcd_ = start('etcd', [ETCD, '--name', 'e', '--data-dir', str(ROOT / 'etcd'), '--listen-client-urls', 'http://127.0.0.1:12379',
                           '--advertise-client-urls', 'http://127.0.0.1:12379', '--listen-peer-urls', 'http://127.0.0.1:12380',
                           '--initial-advertise-peer-urls', 'http://127.0.0.1:12380', '--initial-cluster', 'e=http://127.0.0.1:12380', '--log-level', 'warn'])
    def well():
        try: etcd('/v3/kv/range', {'key': 'AA=='}); return True
        except OSError: return False
    if not until(well, 30): raise SystemExit('etcd: ' + log('etcd')[-1500:])

    one = Machine('one', 101, {'maria': 1, 'ends': 2, 'later': 3, 'shared': 4})
    two = Machine('two', 102, {'other': 5, 'shared': 4, 'nobody': 77})
    l1, l2 = Laye('laye-1', 18790), Laye('laye-2', 18791)
    # 「[Opus 5.6] Each laye makes its key at its first start; NATS is told of it after.」
    for l in (l1, l2): l.start(NEW_LAYE, nats=False); stop(l.p)
    users = ', '.join('{ nkey: %s }' % nkey(p) for p in (pub_of(l1.did), pub_of(l2.did), one.pub, two.pub))
    def nats(i, keeps=True):
        f = ROOT / ('nats-%d.conf' % i)
        f.write_text('server_name: n%d\nlisten: "127.0.0.1:%d"\nhttp: "127.0.0.1:%d"\n%s'
                     'cluster { name: met, listen: "127.0.0.1:%d", routes: [ %s ] }\nauthorization { users: [ %s ] }\n' % (
                         i, 14222 + i, 18222 + i, 'jetstream { store_dir: "%s" }\n' % (ROOT / ('js%d' % i)) if keeps else '', 16222 + i,
                         ', '.join('"nats://127.0.0.1:%d"' % (16222 + k) for k in range(3)), users))
        return start('nats-%d' % i, [NATS, '-c', str(f)])
    servers = [nats(i) for i in range(3)]
    if not until(lambda: any('JetStream cluster new metadata leader' in log('nats-%d' % i) for i in range(3)), 40) or any(p.poll() is not None for p in servers):
        raise SystemExit('NATS does not stand: ' + log('nats-0')[-1500:])

    gone = lambda id_: '/news/' + id_ not in news()
    task = lambda id_: held('/tasks/')['/tasks/task-' + id_]
    one.runs('maria'); maria = one.did_of['maria']
    for m in (one, two): m.mycelia(NEW_MYC)
    for l in (l1, l2): l.start(NEW_LAYE)

    say('## two new layes, two new machines')
    begun = time.time(); id_ = release(maria, 'Maria')
    check(until(lambda: gone(id_), 60), 'what was released is received', news())
    if failed: raise SystemExit('the two do not meet at all, so nothing after it says anything')
    say('     after %.1f s' % (time.time() - begun))
    check(one.has(id_) == 1, 'it is before its session, once', one.has(id_))
    check(task(id_)['state'] == 'TASK_STATE_COMPLETED', 'who sent it is told that it was received', task(id_))
    check(sum(log(l.name).count(id_ + ' is with its session') for l in (l1, l2)) == 1, 'one laye of the two marked it')
    check(stream() is None, 'and NATS keeps nothing: there is no stream', stream())
    many = [release(maria, 'Maria') for _ in range(20)]
    check(until(lambda: not news(), 60), 'twenty at once are received', len(news()))
    check(all(one.has(i) == 1 for i in many), 'each once', [one.has(i) for i in many])

    begun = time.time(); many = [release(maria, 'Maria') for _ in range(300)]
    check(until(lambda: not news(), 120), 'three hundred at once are received', len(news()))
    say('     after %.1f s' % (time.time() - begun))
    check(all(one.has(i) == 1 for i in many), 'each once', [i for i in many if one.has(i) != 1])

    say('## its session does not run; then it does')
    waits = release(one.did_of['later'], 'Later', ago=55)
    said = lambda i: ' '.join(n['why'] for n in news().get('/news/' + i, {}).get('not_yet', {}).values())
    check(until(lambda: 'listens' in said(waits), 30), 'refused is said as refused', news())
    check('listens' in task(waits)['says'], 'also to who sent it', task(waits))
    one.runs('later')
    check(until(lambda: gone(waits), 40), 'it comes once its session runs', news())
    check(one.has(waits) == 1, 'once', one.has(waits))

    say('## a machine that stands still holds up no other')
    two.runs('other'); time.sleep(8)
    two.p.send_signal(signal.SIGSTOP)
    dark = release(two.did_of['other'], 'Other', ago=55); begun = time.time(); lit = release(maria, 'Maria')
    check(until(lambda: gone(lit), 30), 'the other is received', news())
    say('     after %.1f s' % (time.time() - begun))
    check(until(lambda: 'no answer' in said(dark), 60), 'no answer is said as no answer', news())
    two.p.send_signal(signal.SIGCONT)
    check(until(lambda: gone(dark), 60), 'it is received once the machine goes on', news())
    check(two.has(dark) == 1, 'once', two.has(dark))

    say('## ground does not take it')
    one.db.rename(str(one.db) + '.away')
    no = release(maria, 'Maria', ago=55)
    check(until(lambda: "ground's store" in said(no), 40), 'answered no is said with its reason', news())
    pathlib.Path(str(one.db) + '.away').rename(one.db)
    check(until(lambda: gone(no), 40) and one.has(no) == 1, 'it lands once ground takes it again', news())

    say('## it landed, its session ended, and mycelia and both layes restarted before etcd had the answer')
    one.runs('ends'); time.sleep(8); ends = one.did_of['ends']
    last = release(ends, 'Ends')
    # 「[Opus 5.6] etcd stands still the moment the message is with its session, as near as this can see it.」
    until(lambda: one.has(last) == 1, 40, .005)
    etcd_.send_signal(signal.SIGSTOP); say('     etcd stands still')
    # 「[Opus 5.6] And mycelia restarted too: what it knows of who ended is in ground's store.」
    one.ends('ends'); [stop(l.p) for l in (l1, l2)]; stop(one.p); one.mycelia(NEW_MYC); time.sleep(8)
    etcd_.send_signal(signal.SIGCONT)
    unmarked = not gone(last)
    say('     etcd had it before it stood still:', not unmarked)
    for l in (l1, l2): l.start(NEW_LAYE)
    check(until(lambda: gone(last), 40) and one.has(last) == 1, 'the second ask is told that it landed', news())
    check(task(last)['state'] == 'TASK_STATE_COMPLETED', 'and nobody is asked about it again', task(last))

    say('## one key on two machines')
    one.runs('shared'); two.runs('shared'); time.sleep(8)
    both = release(one.did_of['shared'], 'Shared')
    check(until(lambda: gone(both), 40), 'it is received', news())
    check(until(lambda: any(one.did in log(l.name) and two.did in log(l.name) for l in (l1, l2)), 20), 'laye names both machines')
    say('     on one: %d, on two: %d' % (one.has(both), two.has(both)))

    say('## JetStream is away, and NATS is there')
    # 「[Opus 5.6] The two servers the layes and the machines dial keep nothing now; the third is no majority.」
    was = release(two.did_of['other'], 'Other'); until(lambda: gone(was), 40)
    for i in (0, 1): stop(servers[i]); servers[i] = nats(i, keeps=False)
    time.sleep(8); begun = time.time()
    alone = release(maria, 'Maria')
    check(until(lambda: gone(alone), 60) and one.has(alone) == 1, 'it is received, once', (one.has(alone), news()))
    say('     after %.1f s' % (time.time() - begun))
    nobody = release(two.did_of['nobody'], 'Nobody', ago=55)
    check(until(lambda: 'listens' in said(nobody), 60) and 'could not' not in said(nobody), 'that nobody listens is all that is said', said(nobody))
    for i in (0, 1): stop(servers[i]); servers[i] = nats(i)
    time.sleep(8)
    two.runs('nobody')
    check(until(lambda: gone(nobody), 40) and two.has(nobody) == 1, 'it is received once its session runs, once', (two.has(nobody), news()))

    say('## one of the three NATS servers is gone')
    stop(servers[2]); time.sleep(5)
    without = release(maria, 'Maria')
    check(until(lambda: gone(without), 60) and one.has(without) == 1, 'it is received with two', news())

    say('## the change-over, each machine at its own time')
    for step, (la, lb, ma) in enumerate([(OLD_LAYE, OLD_LAYE, OLD_MYC), (NEW_LAYE, OLD_LAYE, OLD_MYC), (NEW_LAYE, NEW_LAYE, OLD_MYC),
                                         (OLD_LAYE, OLD_LAYE, NEW_MYC), (NEW_LAYE, OLD_LAYE, NEW_MYC), (NEW_LAYE, NEW_LAYE, NEW_MYC)]):
        name = 'layes %s and %s, mycelia %s' % tuple('new' if x in (NEW_LAYE, NEW_MYC) else 'old' for x in (la, lb, ma))
        # 「[Opus 5.6] Released while everything is being restarted, which is when a message could be lost.」
        stop(one.p); before = release(maria, 'Maria'); stop(l1.p); stop(l2.p)
        l1.start(la); one.mycelia(ma); l2.start(lb)
        after = release(maria, 'Maria')
        ok = until(lambda: not news(), 90)
        check(ok, name + ': received', news())
        check((one.has(before), one.has(after)) == (1, 1), name + ': each once', (one.has(before), one.has(after)))
        say('     the stream holds', stream())
    # 「[Opus 5.6] What an older laye put there, and no mycelia takes any more, stands until its day is over.」
    was = stream(); last = release(maria, 'Maria')
    check(until(lambda: gone(last), 40) and one.has(last) == 1, 'and once all are new: received, once', news())
    check(stream() == was, 'and nothing more is put on the stream', (was, stream()))


try:
    main()
finally:
    for p in procs:
        if p.poll() is None: p.send_signal(signal.SIGCONT); p.kill()
    subprocess.run(['pkill', '-x', 'sleep'])
    for f in sorted(ROOT.glob('*.log')):
        t = f.read_text(errors='replace').splitlines(); print('#### %s, %d lines' % (f.name, len(t)))
        for l in (t[-60:] if f.name.startswith(('laye', 'mycelia')) else t[-6:]): print(l[:700])
print('%d failed' % len(failed)); [print('FAIL', x) for x in failed]
sys.exit(1 if failed else 0)

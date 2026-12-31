#!/bin/sh
set -eu
image="${1:?candidate image required}"
[ "$(docker image inspect --format '{{.Config.User}}' "$image")" = "1000:1000" ]
id='';volume=''
cleanup(){ [ -z "$id" ] || docker rm -f -v "$id" >/dev/null 2>&1 || true; [ -z "$volume" ] || docker volume rm "$volume" >/dev/null 2>&1 || true; }
trap cleanup EXIT INT TERM
v="hhf-f3-adguard-$$-$(date +%s)";if docker volume inspect "$v" >/dev/null 2>&1;then exit 1;fi;volume=$(docker volume create "$v")
helper='golang@sha256:d545147393d9f53226bb60624f0f53a6173493c9d3eb456ec800e15b9152036e'
docker run --rm --network none "$image" --version | grep -F '1.0.3'
if docker run --rm --network none --read-only --tmpfs /adguard/run:uid=1000,gid=1000 "$image"; then echo 'first run without required secure config accepted' >&2;exit 1;fi
export ADGUARD_PASSWORD_HASH="$(docker run --rm --network none "$helper" python3 -W ignore::DeprecationWarning -c 'import crypt; print(crypt.crypt("hhf-synthetic-dns-acceptance",crypt.mksalt(crypt.METHOD_BLOWFISH,rounds=4096)))')"
id=$(docker run -d --network none --read-only --security-opt no-new-privileges --cap-drop ALL --tmpfs /tmp:mode=1777 --tmpfs /adguard/run:uid=1000,gid=1000 -e ADGUARD_PASSWORD_HASH -v "$volume:/adguard/etc" "$image")
docker run --rm --network "container:$id" --read-only "$helper" python3 -c '
import urllib.request,json,base64,time
base="http://127.0.0.1:3000/control/"
auth="Basic "+base64.b64encode(b"admin:hhf-synthetic-dns-acceptance").decode()
def call(path,data=None):
 req=urllib.request.Request(base+path,data=None if data is None else json.dumps(data).encode(),headers={"Content-Type":"application/json","Authorization":auth})
 with urllib.request.urlopen(req,timeout=15) as r: assert r.status==200
for i in range(30):
 try: call("status");break
 except Exception: time.sleep(1)
else: raise RuntimeError("authenticated status did not become ready")
call("rewrite/add",{"domain":"fixture.invalid","answer":"192.0.2.55"})
'
query(){
docker run --rm --network "container:$id" --read-only "$helper" python3 -c '
import socket,struct,urllib.request,base64
auth="Basic "+base64.b64encode(b"admin:hhf-synthetic-dns-acceptance").decode()
with urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:3000/control/status",headers={"Authorization":auth}),timeout=10) as r: assert r.status==200
msg=bytes.fromhex("123401000001000000000000")+b"\x07fixture\x07invalid\x00"+bytes.fromhex("00010001")
with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
 s.settimeout(5);s.sendto(msg,("127.0.0.1",5353));res,_=s.recvfrom(4096)
 assert res[:2]==msg[:2] and struct.unpack("!H",res[6:8])[0]>=1 and socket.inet_aton("192.0.2.55") in res
'
}
query
docker stop "$id" >/dev/null
docker start "$id" >/dev/null
n=0;until query;do n=$((n+1));[ "$n" -lt 15 ]||exit 1;sleep 1;done
echo 'PASS AdGuard secure rootless initialization, authenticated API, actual offline DNS rewrite and persistence. Original public-root NS test remains deferred.'

package main
import("fmt";"os";"regexp";"strconv";"strings";"syscall")
const path="/adguard/etc/config.yaml"
var bcrypt=regexp.MustCompile("^\\$2[aby]\\$([0-9]{2})\\$[./A-Za-z0-9]{53}$")
var user=regexp.MustCompile("^[A-Za-z0-9_.-]{1,64}$")
func fail(s string){fmt.Fprintln(os.Stderr,s);os.Exit(1)}
func main(){
 if len(os.Args)>1{if e:=syscall.Exec("/usr/local/bin/AdGuardHome",append([]string{"AdGuardHome"},os.Args[1:]...),os.Environ());e!=nil{fail("cannot execute AdGuard Home")}}
 existing,err:=os.ReadFile(path)
 cfg:=os.Getenv("ADGUARD_CONFIG")
 hash:=os.Getenv("ADGUARD_PASSWORD_HASH")
 if cfg!=""&&hash!=""{fail("choose ADGUARD_CONFIG or ADGUARD_PASSWORD_HASH")}
 if err==nil {
  if cfg!=""&&cfg!=string(existing){fail("ADGUARD_CONFIG conflicts with existing config; edit mounted file")}
 }else if !os.IsNotExist(err){fail("cannot read existing AdGuard configuration")}else{
  if cfg==""{
   m:=bcrypt.FindStringSubmatch(hash);if len(m)!=2{fail("first rootless launch requires ADGUARD_PASSWORD_HASH or ADGUARD_CONFIG")}
   cost,e:=strconv.Atoi(m[1]);if e!=nil||cost<10||cost>15{fail("bcrypt hash cost must be 10 through 15")}
   name:=os.Getenv("ADGUARD_USER");if name==""{name="admin"};if !user.MatchString(name){fail("invalid AdGuard username")}
   port:=os.Getenv("ADGUARD_DNS_PORT");if port==""{port="5353"};n,e:=strconv.Atoi(port);if e!=nil||n<1||n>65535||strconv.Itoa(n)!=port{fail("invalid DNS port")}
   cfg=fmt.Sprintf("schema_version: 35\nhttp:\n  address: 0.0.0.0:3000\nusers:\n  - name: %s\n    password: '%s'\ndns:\n  bind_hosts:\n    - 0.0.0.0\n  port: %d\n  upstream_dns:\n    - 9.9.9.10\n  bootstrap_dns:\n    - 9.9.9.10\n  cache_size: 4194304\n  hostsfile_enabled: false\ndhcp:\n  enabled: false\nfiltering:\n  protection_enabled: true\nlog:\n  enabled: true\n  file: \"\"\n  verbose: false\n",name,hash,n)
  }
  if len(cfg)>2<<20||strings.ContainsRune(cfg,0){fail("invalid initial AdGuard config")}
  f,e:=os.OpenFile(path,os.O_CREATE|os.O_WRONLY|os.O_EXCL|syscall.O_NOFOLLOW,0600);if e!=nil{fail("cannot create initial configuration")};_,e=f.WriteString(cfg);c:=f.Close();if e!=nil||c!=nil{fail("cannot persist initial configuration")}
 }
 env:=make([]string,0)
 for _,s:=range os.Environ(){if !strings.HasPrefix(s,"ADGUARD_CONFIG=")&&!strings.HasPrefix(s,"ADGUARD_PASSWORD_HASH="){env=append(env,s)}}
 if e:=syscall.Exec("/usr/local/bin/AdGuardHome",[]string{"AdGuardHome","-c",path,"--pidfile","/adguard/run/adguard.pid","--work-dir","/adguard/var","--no-check-update"},env);e!=nil{fail("cannot execute AdGuard Home")}
}

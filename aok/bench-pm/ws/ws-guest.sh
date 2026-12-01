#!/bin/sh
# in Tiger: ws-guest.sh -- the workload suite, each test timed with Time::HiRes: "NAME SECONDS".
PATH=/usr/pkg/bin:/usr/bin:/bin:/usr/sbin:/sbin; export PATH
cd /tmp
if [ ! -f ws.dat ]; then
  cat /System/Library/Frameworks/AppKit.framework/AppKit /System/Library/Frameworks/Foundation.framework/Foundation \
      /System/Library/Frameworks/CoreFoundation.framework/CoreFoundation /usr/lib/libSystem.B.dylib \
      /System/Library/Frameworks/AppKit.framework/AppKit > ws.big; dd if=ws.big of=ws.dat bs=1048576 count=16 2>/dev/null; rm -f ws.big
  find /System/Library -name '*.plist' > /dev/null 2>&1      # warm the caches once
fi
t() { n=$1; shift; perl -MTime::HiRes=time -e '$t=time; system(@ARGV)==0 or print STDERR "FAILED @ARGV\n"; printf "%s %.2f\n", shift(@ARGV), time-$t' "$n" "$@" 2>&1 | awk -v n=$n '{print}' ; }
tt() { n=$1; shift; perl -MTime::HiRes=time -e '$n=shift; $t=time; system(@ARGV); printf "%s %.2f\n", $n, time-$t' "$n" "$@"; }
tt forkexec sh -c 'i=0; while [ $i -lt 1000 ]; do /usr/bin/true; i=$((i+1)); done'
tt shloop sh -c 'i=0; s=0; while [ $i -lt 30000 ]; do s=$((s+i%7)); i=$((i+1)); done'
tt perl perl -e 'my %h; for my $i (1..200000) { $h{"k$i"} = $i * 3 } my $s = 0; for (keys %h) { $s += $h{$_} if /7/ } my $x = join(",", sort { $a <=> $b } values %h); print STDERR "" '
tt python python -c 'd = {}
for i in range(200000): d["k%d" % i] = i * 3
s = 0
for k in d.keys():
    if "7" in k: s += d[k]
l = d.values(); l.sort()'
tt ruby ruby -e 'h = {}; 200000.times { |i| h["k#{i}"] = i * 3 }; s = 0; h.each { |k, v| s += v if k.include?("7") }; h.values.sort'
tt php php -r '$h = array(); for ($i = 0; $i < 200000; $i++) $h["k$i"] = $i * 3; $s = 0; foreach ($h as $k => $v) if (strpos($k, "7") !== false) $s += $v; sort($h);'
tt sqlite sh -c 'rm -f ws.db; (echo "begin; create table t(a integer, b text);"; i=0; perl -e "for (1..40000) { print qq{insert into t values(\$_, \"r\$_\");\n} }"; echo "commit; create index ta on t(b); select count(*), sum(a) from t where b like \"%7%\";") | /usr/bin/sqlite3 ws.db > /dev/null'
tt sha1 sh -c 'openssl dgst -sha1 ws.dat ws.dat ws.dat > /dev/null'
tt aes sh -c 'openssl enc -aes-128-cbc -k x -in ws.dat 2>/dev/null -out /dev/null'
tt md5 sh -c 'md5 -q ws.dat > /dev/null'
tt gzip sh -c 'gzip -n -6 -c ws.dat > ws.gz'
tt gunzip sh -c 'gzip -dc ws.gz > /dev/null'
tt bzip2 sh -c 'bzip2 -9 -c ws.dat > ws.bz2'
tt bunzip2 sh -c 'bzip2 -dc ws.bz2 > /dev/null'
tt find sh -c 'find /System/Library -name "*.plist" > /dev/null 2>&1'
tt lsR sh -c 'ls -lR /usr/lib /usr/share/man > /dev/null 2>&1'
tt tar sh -c 'tar cf - /usr/share/man 2>/dev/null | cat > /dev/null'
ls -l ws.dat ws.gz ws.bz2 | awk '{print "size", $5}'
echo "sum dat $(md5 -q ws.dat)"
echo "sum gz $(gzip -dc ws.gz | md5 -q) $(md5 -q ws.gz)"
echo "sum bz2 $(bzip2 -dc ws.bz2 | md5 -q) $(md5 -q ws.bz2)"
echo "sum sha1 $(openssl dgst -sha1 ws.dat | awk '{print $NF}')"
echo "sum aes $(openssl enc -aes-128-cbc -K 000102030405060708090a0b0c0d0e0f -iv 0 -in ws.dat 2>/dev/null | md5 -q)"
echo "sum sqlite $(echo 'select count(*), sum(a) from t where b like "%7%";' | /usr/bin/sqlite3 ws.db)"
echo "sum perl $(perl -e 'my $s=0; for my $i (1..100000) { $s = ($s * 31 + $i) % 1000003 } print $s')"
echo "sum python $(python -c 'import md5; print md5.new("x" * 100000).hexdigest()')"

echo WS-GUEST-DONE

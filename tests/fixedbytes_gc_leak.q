/ Heap leak check: fixed-length bytes -> table via (types;widths) 1:, then .Q.gc[]
/ usage: <date>/lin-avx2/l_l64 tests/fixedbytes_gc_leak.q
/ exits 0 on pass, 1 on failure
/ .Q.w[]`used does not track these allocations in l, so heap and process RSS are measured.

ROUNDS:5
RSSTOL:8388608                              / allowed RSS drift over ROUNDS (bytes)
fails:0

rss:{4096*"J"$(" " vs first read0 `:/proc/self/statm)1}
mem:{((.Q.w[])`heap),rss[]}
say:{-1 x;}
chk:{[name;ok;msg] if[not ok; fails+:1; say "FAIL ",name,": ",msg]; ok}

/ one record covering every fixed-width type
TYPES:"bxhijefcdpmn"
WIDTHS:1 1 2 4 8 4 8 1 4 8 4 8
NAMES:`$'TYPES
REC:raze (0x01;0x02;0x0300;0x04000000;0x0500000000000000;0x0000c03f;0x000000000000f03f;0x41;0x01000000;0x0100000000000000;0x01000000;0x0100000000000000)
EXPECT:(1b;0x02;3h;4i;5j;1.5e;1f;"A";2000.01.02;2000.01.01D00:00:00.000000001;2000.02m;0D00:00:00.000000001)

tbl:{[b] flip NAMES!(TYPES;WIDTHS) 1: b}
tblskip:{[b] flip `b`h`j!("b h j";1 1 2 4 8) 1: b}      / spaces skip columns but still consume their bytes
tblfile:{[f] flip NAMES!(TYPES;WIDTHS) 1: f}

/ run fn on arg n times per round, .Q.gc[] after each round; after a warm-up round
/ (which settles allocator high-water marks) heap and RSS must not grow round over round
leak:{[name;fn;arg;n;rows]
  r:fn arg;
  chk[name;rows=count r;"rows ",string count r];
  chk[name;98h=type r;"type ",string type r];
  do[n; r:fn arg]; r:0; .Q.gc[];
  b:mem[];
  hist:(ROUNDS;2)#0;
  i:0; do[ROUNDS; do[n; r:fn arg]; r:0; .Q.gc[]; hist[i]:mem[]; i+:1];
  m:last hist;
  say name," rows=",string[rows]," n=",string[n]," heap/rss base=",(" " sv string b)," after=",(" " sv string m);
  chk[name;all b[0]>=hist[;0];"heap grew after .Q.gc[]: ",.Q.s1 hist[;0]];
  chk[name;(m[1]-b[1])<=RSSTOL;"rss grew by ",string m[1]-b[1]];
 }

/ correctness of the conversion itself
t:tbl raze 3#enlist REC;
chk["values";all {x~y}'[EXPECT;first each value flip t];"row 0 mismatch: ",.Q.s1 first t];
chk["cols";NAMES~cols t;"cols ",.Q.s1 cols t];
chk["types";TYPES~exec t from meta t;"types ",exec t from meta t];
t:0;

/ inputs are built per case and freed after, so free heap left by bigger inputs cannot mask a leak
b:raze 10#enlist REC; leak["small";tbl;b;20000;10]
b:raze 10000#enlist REC; leak["medium";tbl;b;200;10000]
b:raze 10000#enlist 16#REC; leak["skip";tblskip;b;200;10000]
b:raze 1000000#enlist REC; leak["large";tbl;b;3;1000000]

F:hsym `$"/tmp/fixedbytes_gc_leak_",string .z.i
F 1: b;
leak["file";tblfile;F;3;1000000]
hdel F;

/ a big conversion must hand its memory back on .Q.gc[]
.Q.gc[]; m0:mem[];
t:tbl b; m1:mem[];
t:0; g:.Q.gc[]; m2:mem[];
say "gc large: heap before=",string[m0 0]," with table=",string[m1 0]," after gc=",string[m2 0]," released=",string g;
chk["gc large";g>0;".Q.gc[] released nothing"];
chk["gc large";m2[0]<=m0[0];"heap not returned: ",string m2[0]-m0[0]];
chk["gc large";(m2[1]-m0[1])<=RSSTOL;"rss not returned: ",string m2[1]-m0[1]];
b:0;

say $[fails;"FAILED: ",string[fails]," check(s)";"PASS"];
exit 0<fails

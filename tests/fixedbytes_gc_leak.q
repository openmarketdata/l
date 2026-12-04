/ Heap leak check: fixed-length bytes -> table via (types;widths) 1:, then .Q.gc[]
/ usage: <date>/lin-avx2/l_l64 tests/fixedbytes_gc_leak.q
/ exits 0 on pass, 1 on failure
/ .Q.w[]`used does not track these allocations in l, so heap and the symbol table are measured.

ROUNDS:5
fails:0

mem:{(.Q.w[])`heap`syms`symw}
say:{-1 x;}
chk:{[name;ok;msg] if[not ok; fails+:1; say "FAIL ",name,": ",msg]; ok}

/ one record covering every fixed-width type; symbols: full width, and null padded (trimmed)
TYPES:"bxhijefcdpmnss"
WIDTHS:1 1 2 4 8 4 8 1 4 8 4 8 4 8
NAMES:`b`x`h`i`j`e`f`c`d`p`m`n`s`t
REC:raze (0x01;0x02;0x0300;0x04000000;0x0500000000000000;0x0000c03f;0x000000000000f03f;0x41;0x01000000;0x0100000000000000;0x01000000;0x0100000000000000;0x41424344;0x5859000000000000)
EXPECT:(1b;0x02;3h;4i;5j;1.5e;1f;"A";2000.01.02;2000.01.01D00:00:00.000000001;2000.02m;0D00:00:00.000000001;`ABCD;`XY)

tbl:{[b] flip NAMES!(TYPES;WIDTHS) 1: b}
tblskip:{[b] flip `b`h`j!("b h j";1 1 2 4 8) 1: b}      / spaces skip columns but still consume their bytes
tblfile:{[f] flip NAMES!(TYPES;WIDTHS) 1: f}
tblsym:{[b] flip `s`i!("si";8 4) 1: b}

/ n distinct 8-byte null-padded symbols, each followed by an int
symbytes:{[n] raze {`byte$(8#string[x],8#"\000"),"\001\000\000\000"} each til n}

/ flags byte -> list of flag names (bits 2..7), applied per row to build a new column
dflags:{`F_MAYBE_BAD_BOOK`F_BAD_TS_RECV`F_MBP`F_SNAPSHOT`F_TOB`F_LAST where 2_reverse 0b vs x}
tbldflags:{[b] update fl:dflags each x from flip `i`x!("ix";4 1) 1: b}

/ n records of int id + flags byte, cycling through all 256 flag values
flagbytes:{[n] raze {(reverse 0x0 vs `int$x),`byte$x mod 256} each til n}

/ 56-byte MBO records from x random records; .Q.gc[] runs inside, while t is still referenced
mbo:{[x]t:flip `length`rtype`publisher_id`instrument_id`ts_event`order_id`price`size`flags`channel_id`action`side`ts_recv`ts_in_delta`sequence!("xxhijjjixxccjii";1 1 2 4 8 8 8 4 1 1 1 1 8 4 4) 1:(56*x)?0x0;.Q.gc[]}
mbotbl:{[x] flip `length`rtype`publisher_id`instrument_id`ts_event`order_id`price`size`flags`channel_id`action`side`ts_recv`ts_in_delta`sequence!("xxhijjjixxccjii";1 1 2 4 8 8 8 4 1 1 1 1 8 4 4) 1:(56*x)?0x0}

/ run fn on arg n times per round, .Q.gc[] after each round; after a warm-up round
/ (which settles allocator high-water marks and interns any symbols) heap and the
/ symbol table must not grow round over round; rows=0N skips the result-is-a-table checks
leak:{[name;fn;arg;n;rows]
  r:fn arg;
  if[not null rows;
    chk[name;rows=count r;"rows ",string count r];
    chk[name;98h=type r;"type ",string type r]];
  do[n; r:fn arg]; r:0; .Q.gc[];
  b:mem[];
  hist:(ROUNDS;2)#0;
  i:0; do[ROUNDS; do[n; r:fn arg]; r:0; .Q.gc[]; hist[i]:mem[]; i+:1];
  m:last hist;
  say name," rows=",string[$[null rows;arg;rows]]," n=",string[n]," heap/syms/symw base=",(" " sv string b)," after=",(" " sv string m);
  chk[name;all b[0]>=hist[;0];"heap grew after .Q.gc[]: ",.Q.s1 hist[;0]];
  chk[name;all b[1 2]~/:hist[;1 2];"symbol table grew (syms symw): ",.Q.s1 hist[;1 2]];
 }

/ correctness of the conversion itself
t:tbl raze 3#enlist REC;
chk["values";all {x~y}'[EXPECT;first each value flip t];"row 0 mismatch: ",.Q.s1 first t];
chk["cols";NAMES~cols t;"cols ",.Q.s1 cols t];
chk["types";TYPES~exec t from meta t;"types ",exec t from meta t];
t:0;

/ inputs are built per case and freed after, so free heap left by bigger inputs cannot mask a leak
b:raze 10000#enlist REC; leak["medium";tbl;b;200;10000]
b:raze 10000#enlist 16#REC; leak["skip";tblskip;b;200;10000]
b:symbytes 10000; leak["sym";tblsym;b;200;10000]
chk["sym values";(`$string til 10000)~(tblsym b)`s;"symbols mismatch"];
b:flagbytes 10000; leak["dflags";tbldflags;b;200;10000]
t:tbldflags flagbytes 256;
chk["dflags values";(dflags each `byte$til 256)~t`fl;"dflags column mismatch"];
chk["dflags values";(`symbol$();enlist `F_MAYBE_BAD_BOOK;enlist `F_LAST;`F_MAYBE_BAD_BOOK`F_BAD_TS_RECV`F_MBP`F_SNAPSHOT`F_TOB`F_LAST)~(t`fl) 0 4 128 255;"dflags spot check: ",.Q.s1 (t`fl) 0 4 128 255];
chk["dflags values";((`int$til 256)~t`i) and 0x00ff~(t`x) 0 255;"id/flags columns mismatch"];
t:0;
t:mbotbl 1000;
chk["mbo values";(1000=count t) and "xxhijjjixxccjii"~exec t from meta t;"mbo meta ",exec t from meta t];
t:0;
/ mbo returns the .Q.gc[] result, not the table, so rows=0N and arg is the record count
leak["mbo small";mbo;10;1000;0N]
leak["mbo medium";mbo;10000;50;0N]
leak["mbo large";mbo;1000000;3;0N]
leak["mbo table";mbotbl;10000;50;10000]
b:raze 1000000#enlist REC; leak["large";tbl;b;3;1000000]

F:hsym `$"/tmp/fixedbytes_gc_leak_",string .z.i
F 1: b;
leak["file";tblfile;F;3;1000000]
hdel F;

/ a big conversion must hand its memory back on .Q.gc[] (first cycle is warm-up)
gcbig:{[b]
  h:(4;4)#0; g:4#0;
  i:0; do[4; .Q.gc[]; m0:mem[]; t:tbl b; m1:mem[]; t:0; g[i]:.Q.gc[]; m2:mem[]; h[i]:m0[0],m1[0],m2[0],m2[1]; i+:1];
  say "gc large: heap before/with table/after gc/syms per cycle=",.Q.s1[h]," released=",.Q.s1 g;
  chk["gc large";all 0<1_g;".Q.gc[] released nothing"];
  chk["gc large";all (1_h[;2])<=h[1;0];"heap not returned: ",.Q.s1 h[;2]];
  chk["gc large";1=count distinct 1_h[;3];"symbol table grew: ",.Q.s1 h[;3]];
 }
gcbig b;
b:0;

say $[fails;"FAILED: ",string[fails]," check(s)";"PASS"];
exit 0<fails

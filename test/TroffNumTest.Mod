MODULE TroffNumTest;
(* Tests of TroffNum: expressions, with their operators, parentheses,
   units and errors, under -x and not, the extensions' >?, <? and <>,
   exponents, (c;e) and units, floating-point ones, and the requests
   .nr, .nrf, .lnr, .lnrf, .rr, .rnn, .af, .aln, .watchn, .unwatchn
   and .warn, and \R.

   It writes the documents n2.tr, n3.tr and n1.tr below and reads them
   as troff -z n2.tr n3.tr n1.tr does, with troff's main loop much
   simplified, as in TroffCopyTest: .tm as the C's tmtmcwr writes it,
   .xflag as the C's, and the main loop's .do. A unit's size is devps's
   (an em 10000 basic units at 10 points, an inch 72000).
   Its expected messages are the reference troff's (191015-2e9b0c6, on
   atla, 2026-12-08), troff -z n2.tr n3.tr n1.tr in C.UTF-8, which ends
   with status 0, but where poroff does as groff 1.25 does, as the user
   agreed (PLAN.md, Phase 7.1; docs/user/differences.md): the rr line,
   where the alias c goes on naming the register a renamed d, and the
   max+1 line, -2147483648 put as it is. The last two lines, the most
   negative number divided by -1, are poroff's: the reference dies there
   of SIGFPE (status 136), and the user chose #1a (PLAN.md, Phase 7.3,
   chunk 3), the quotient wrapping and then too big for an int.
   n1.tr runs last, as after .do xflag 0 there is no .do to go back.

     n2.tr:
     .do xflag 3
     .nr a 3>?5
     .tm >?: \na
     .nr a 3<?5
     .tm <?: \na
     .nr a 3<>5
     .tm <>: \na
     .nr a ( 1 + 2 )
     .tm spaces: \na
     .nr a (1 + 2)
     .tm spaces2: \na
     .nr a 1 + 2
     .tm spaces3: \na
     .nr a 1e3
     .tm 1e3: \na
     .nr a 1.5e2
     .tm 1.5e2: \na
     .nr a 15e-1
     .tm 15e-1: \na
     .nr a 1E+2i
     .tm 1E+2i: \na
     .nr a 1ex
     .tm 1ex: \na
     .nr a 1.5e999
     .tm 1.5e999: \na
     .nr a (i;2)
     .tm (i;2): \na
     .nr a (p;3+1)
     .tm (p;3+1): \na
     .nr a (;3i)
     .tm (;3i): \na
     .nr a 2;3
     .tm 2;3: \na
     .nr a 1s
     .tm 1s: \na
     .nr a 1z
     .tm 1z: \na
     .nr a 1D
     .tm 1D: \na
     .nr a 1C
     .tm 1C: \na
     .nr a 1t
     .tm 1t: \na
     .nr a 1T
     .tm 1T: \na
     .nr a 1M
     .tm 1M: \na
     .nr a -(3)
     .tm -(3): \na
     .nr a (m)
     .tm (m): \na
     .nr a (i)
     .tm (i): \na
     .nr a 3000000000
     .tm 3e9: \na
     .nr a 1+3000000000-3000000000
     .tm 1+big-big: \na
     .nrf f 1.5
     .tm f: \n[f]
     .nrf f 1.25*2
     .tm f: \n[f]
     .nrf f +0.5 0.25
     .tm f: \n[f] \n+[f]
     .nrf f 7%2.5
     .tm f: \n[f]
     .nrf f 1/3
     .tm f: \n[f]
     .nrf f 1e40
     .tm f: \n[f]
     .nrf f 1.5i
     .tm f: \n[f]
     .nrf f 1>?2.5
     .tm f: \n[f]
     .nrf f 2>1.5
     .tm f: \n[f]
     .nrf f 2<=1.5
     .tm f: \n[f]
     .nrf f 1.5=1.5
     .tm f: \n[f]
     .nrf f 1.5<>1.5
     .tm f: \n[f]
     .nrf f 1/0
     .tm f: \n[f]
     .nrf f -.125
     .tm f: \n[f] \nf
     .nrf f 1.5 x
     .af f i
     .nr .g 1
     .tm g: \n(.g
     .nr z \R'r 5'1
     .tm R: \nr
     .nr z \R'r +2'1
     .tm R: \nr
     .nr z \R'r 3x'1
     .tm R: \nr
     .nr z \R'r 4
     .tm R: \nr
     .nr z \R'r'1
     .tm R: \nr

     n3.tr:
     .de M
     .lnr q 5
     .lnr q +1
     .tm local q: \\nq
     .lnrf p 2.5
     .tm local p: \\n[p]
     ..
     .M
     .tm global q: \nq p: \n[p]
     .lnr q 7
     .tm q: \nq
     .nr a 1234
     .af a 00001
     .tm af: \na
     .af a I
     .tm af: \na
     .af a x
     .tm af: \na
     .af a 0
     .af b 1
     .aln c a
     .tm aln: \nc
     .rnn a d
     .tm rnn: \nd \na
     .rr d
     .tm rr: \nd \nc
     .rr nosuch c d
     .watchn e
     .nr e 3 1
     .tm \n+e
     .unwatchn e
     .nr e 4
     .watchn
     .warn 0
     .tm warn: \n[.warn]
     .warn +scale
     .tm warn: \n[.warn]
     .warn +range syntax -scale
     .tm warn: \n[.warn]
     .warn foo
     .tm warn: \n[.warn]
     .warn 3x
     .tm warn: \n[.warn]
     .warn 4+4
     .tm warn: \n[.warn]
     .warn all -number
     .tm warn: \n[.warn]
     .warn
     .tm warn: \n[.warn]
     .nr a 1.5e400
     .tm e400: \na
     .nr a 15e400
     .nr a 1e-400
     .tm e-400: \na
     .nr a 1.5e-1
     .tm 1.5e-1: \na
     .nr a (0-2147483647-1)/(0-1)
     .tm minover: \na
     .nr a 9223372036854775807+1
     .tm llover: \na
     .nr a 1.5
     .tm 1.5: \na
     .nr a 0-1.5
     .tm -1.5: \na
     .nr a 1 \}
     .nr a (1 \}
     .nr a 2e
     .nr a ( 1 + 2
     .tm paren: \na
     .nr a ( 1 )+1
     .tm paren2: \na
     .nr a 1é
     .nr a 5 T
     .nrf f 1e39
     .nrf f 3.5%0
     .nrf f 1e10*1e10
     .tm f: \n[f]
     .nrf f 1e30*1e10
     .nrf f 1e300*1e300
     .nrf f 7.5%2
     .tm f: \n[f]
     .nr a 9e15%7
     .tm mod: \na
     .warn -number
     .nr a x
     .warn +number
     .warn none
     .nr x 1/0
     .nr x 5%0
     .nr x 1x
     .nr x y
     .tm end

     n1.tr:
     .warn 2147483647
     .do xflag 0
     .nr a 1+2*3
     .tm a: \na
     .nr a (1+2)*3
     .tm b: \na
     .nr a 7/2
     .tm 7/2: \na
     .nr a 0-7/2
     .tm -7/2: \na
     .nr a 7%-3
     .tm 7%-3: \na
     .nr a 0-7%3
     .tm -7%3: \na
     .nr a 3>2
     .tm 3>2: \na
     .nr a 3<2:1
     .tm or: \na
     .nr a 2>=2&(1<=0)
     .tm and: \na
     .nr a 2=2
     .tm 2=2: \na
     .nr a 2==3
     .tm 2==3: \na
     .nr a 1i
     .tm 1i: \na
     .nr a 1c
     .tm 1c: \na
     .nr a 1P
     .tm 1P: \na
     .nr a 1p
     .tm 1p: \na
     .nr a 1m
     .tm 1m: \na
     .nr a 1n
     .tm 1n: \na
     .nr a 1v
     .tm 1v: \na
     .nr a 1u
     .tm 1u: \na
     .nr a 1.5i
     .tm 1.5i: \na
     .nr a .25i
     .tm .25i: \na
     .nr a 1.2.3i
     .tm 1.2.3i: \na
     .nr a 3x
     .tm 3x: \na
     .nr a 1D
     .tm 1D: \na
     .nr a 1s
     .tm 1s: \na
     .nr a -|5
     .tm -|5: \na
     .nr a |1i
     .tm |1i: \na
     .nr a 1/0
     .tm 1/0: \na
     .nr a 5%0
     .tm 5%0: \na
     .nr a (1+2
     .tm (1+2: \na
     .nr a 1+2)
     .tm 1+2): \na
     .nr a x
     .tm x: \na
     .nr a 3000000000
     .tm 3e9: \na
     .nr a 2147483647+1
     .tm max+1: \na
     .nr a 99999999999*99999999999
     .tm big: \na
     .nr a 1 2
     .nr a +5
     .tm +5: \na \n+a
     .nr a -3
     .tm -3: \na
     .nr a 2 x
     .tm 2 x: \na \n+a
     .nr a 5i z
     .tm 5i z: \na \n+a
     .nr b 1e2
     .tm 1e2: \nb
     .nr b 5 3
     .tm inc: \n+b \n+b \n-b
     .nr b 7 -2
     .tm inc-: \n+b
     .nr b -(4)
     .tm -(4): \nb
     .nr b 2-(1+(2*3))
     .tm nested: \nb
     .nr b 1+
     .tm 1+: \nb
     .nr b \}
     .tm brace: \nb
     .nr b 1 \}
     .nr b 3;
     .tm 3;: \nb
     .nr
     .nr c
     .tm c: \nc
     .nr c 3 é
     .nr c 4é
     .tm c: \nc
     .nr c (0-9223372036854775807-1)/(0-1)
     .tm minll: \nc

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, UnixFiles, UnixErrors, C := TroffChars,
  I := TroffInput, Ma := TroffMacros, M := TroffMsg, E := TroffEnv,
  Cp := TroffCopy, N := TroffNum;

VAR
  status: INTEGER;  (* what done was given *)
  xflag0: INTEGER;  (* the C's _xflag *)

PROCEDURE Write(name, s: ARRAY OF CHAR);
VAR buf: ARRAY 4096 OF CHAR; n, k, fd, done: LONGINT;
  err: UnixErrors.Error; ok: BOOLEAN;

  PROCEDURE Hex(c: CHAR): INTEGER;
  BEGIN
    IF c <= "9" THEN RETURN ORD(c) - ORD("0") END;
    RETURN ORD(c) - ORD("A") + 10
  END Hex;

BEGIN
  n := 0; k := 0;
  WHILE s[k] # 0X DO
    IF s[k] = "|" THEN buf[n] := 0AX
    ELSIF s[k] = "%" THEN
      buf[n] := CHR(Hex(s[k + 1]) * 16 + Hex(s[k + 2])); INC(k, 2)
    ELSE buf[n] := s[k]
    END;
    INC(n); INC(k)
  END;
  ok := UnixFiles.OpenWrite(name, {UnixFiles.create, UnixFiles.truncate},
    1A4H, fd, err);
  ASSERT(ok);
  ok := UnixFiles.Write(fd, buf, 0, n, done, err);
  ASSERT(ok & (done = n));
  UnixFiles.Close(fd)
END Write;

PROCEDURE Remove(name: ARRAY OF CHAR);
VAR err: UnixErrors.Error;
BEGIN
  IF ~UnixFiles.Remove(name, err) THEN Out.String(err.text); Out.Ln END
END Remove;

(* The hooks *)

PROCEDURE RealPage(): INTEGER;
BEGIN
  RETURN 0
END RealPage;

PROCEDURE Done(code: INTEGER);
BEGIN
  status := code
END Done;

(* \R, the one escape out of copy mode here *)
PROCEDURE Other(k: INTEGER; j: C.Tchar; VAR i: C.Tchar): BOOLEAN;
BEGIN
  IF k = ORD("R") THEN N.SetR; RETURN FALSE END;
  i := j; RETURN TRUE
END Other;

(* The requests *)

(* .tm: tmtmcwr(0, 0, -1, 0, 0), but that a \N character is dropped *)
PROCEDURE Tm;
CONST Ntm = 4096;
VAR c: C.Tchar; j, n, discard: INTEGER; buf: ARRAY Ntm OF CHAR;
  tmtab: ARRAY 33 OF CHAR; ended: BOOLEAN;

  PROCEDURE Put(c: INTEGER);
  BEGIN
    buf[n] := CHR(c MOD 100H); INC(n)
  END Put;

BEGIN
  (* the C's tmtab: the escape that gives each control character *)
  FOR j := 0 TO 32 DO tmtab[j] := 0X END;
  tmtab[0] := "a"; tmtab[C.Left] := "{"; tmtab[C.Right] := "}";
  tmtab[C.Filler] := "&"; tmtab[C.Ohc] := "%"; tmtab[C.Cont] := "c";
  tmtab[C.Presc] := "e"; tmtab[C.Unpad] := " "; tmtab[C.XPar] := "!";
  tmtab[C.Stretch] := "~";
  INC(I.lgf); INC(I.copyf);
  IF I.Skip(FALSE) THEN END;
  n := 0; discard := 0; ended := FALSE;
  WHILE ~ended & (n < Ntm - 5 - 4) DO
    c := I.Getch(); j := C.Cbits(c);
    IF discard > 0 THEN DEC(discard)
    ELSIF c = 0AH THEN Put(0AH); ended := TRUE
    ELSIF C.IsCopy(c) THEN
      IF j < 80H THEN Put(j)
      ELSIF j < 800H THEN Put(0C0H + j DIV 40H); Put(80H + j MOD 40H)
      ELSE
        Put(0E0H + j DIV 1000H); Put(80H + j DIV 40H MOD 40H);
        Put(80H + j MOD 40H)
      END
    ELSIF I.xflag = 0 THEN Put(SHORT(c MOD 100H))
    ELSIF ~C.IsMot(c) THEN
      Put(ORD("\"));
      IF c = C.With(C.Ohc, C.BlBit) THEN j := ORD(":")
      ELSIF C.IsTrans(c) THEN j := ORD(")")
      ELSIF (j >= 0) & (j < 33) & (tmtab[j] # 0X) THEN j := ORD(tmtab[j])
      ELSIF j = Ma.acute THEN j := ORD("'")
      ELSIF j = Ma.grave THEN j := ORD("`")
      ELSIF j = Ma.under THEN j := ORD("_")
      ELSIF j = Ma.minus THEN j := ORD("-")
      ELSE
        DEC(n);
        IF c = C.WordSp THEN j := ORD(" ")
        ELSIF j = C.WordSp THEN j := -1
        ELSIF j = C.Flss THEN INC(discard); j := -1
        END
      END;
      IF j = C.XFunc THEN j := -1 END;
      IF j >= 0 THEN Put(j) END
    END
  END;
  IF n = Ntm - 2 THEN Put(0AH) END;
  RoffDiag.Start;
  FOR j := 0 TO n - 1 DO RoffDiag.Char(buf[j]) END;
  RoffDiag.End;
  DEC(I.copyf); DEC(I.lgf)
END Tm;

(* casexflag, but for gflag *)
PROCEDURE Xflag;
VAR i: INTEGER; b: BOOLEAN;
BEGIN
  b := I.Skip(TRUE);
  INC(N.noscale); i := N.Hatoi(); DEC(N.noscale);
  IF ~N.nonumb THEN xflag0 := i MOD 4; I.xflag := xflag0 END
END Xflag;

(* troff's main loop, for requests and macros; a text line is read and
   dropped *)
PROCEDURE Loop;
VAR i: C.Tchar; j: INTEGER; b: BOOLEAN;
BEGIN
  LOOP
    I.xflag := xflag0;
    I.charf := FALSE; I.copyf := 0; I.lgf := 0; I.nflush := FALSE;
    I.nlflg := FALSE;
    I.bol := TRUE; i := I.Getch(); I.bol := FALSE;
    IF I.abandoned THEN EXIT END;
    j := C.Cbits(i);
    IF i = 0 THEN
    ELSIF (j = E.env.cc) OR (j = E.env.c2) THEN
      INC(I.copyf);
      REPEAT i := I.Getch(); j := C.Cbits(i)
      UNTIL (j # ORD(" ")) & (j # 9);
      I.ch := i;
      DEC(I.copyf);
      j := I.Getrq({2});
      IF (I.xflag # 0) & (j = C.Pair(ORD("d"), ORD("o"))) THEN
        I.xflag := 3; b := I.Skip(TRUE); j := I.Getrq({2})
      END;
      I.noschr := 1; b := I.Control(j, TRUE); I.noschr := 0;
      I.Flushi
    ELSE
      I.ch := i; I.Flushi
    END;
    IF I.abandoned THEN EXIT END
  END
END Loop;

BEGIN
  RoffDiag.SetName("troff");
  status := -1; xflag0 := 1;
  Write("n2.tr",
    ".do xflag 3|.nr a 3>?5|.tm >?: \na|.nr a 3<?5|.tm <?: \na|.nr a 3<>5|.tm <>: \na|.nr a ( 1 + 2 )|.tm spaces: \na|.nr a (1 + 2)|.tm spaces2: \na|.nr a 1 + 2|.tm spaces3: \na|.nr a 1e3|.tm 1e3: \na|.nr a 1.5e2|.tm 1.5e2: \na|.nr a 15e-1|.tm 15e-1: \na|.nr a 1E+2i|.tm 1E+2i: \na|.nr a 1ex|.tm 1ex: \na|.nr a 1.5e999|.tm 1.5e999: \na|.nr a (i;2)|.tm (i;2): \na|.nr a (p;3+1)|.tm (p;3+1): \na|.nr a (;3i)|.tm (;3i): \na|.nr a 2;3|.tm 2;3: \na|.nr a 1s|.tm 1s: \na|.nr a 1z|.tm 1z: \na|.nr a 1D|.tm 1D: \na|.nr a 1C|.tm 1C: \na|.nr a 1t|.tm 1t: \na|.nr a 1T|.tm 1T: \na|.nr a 1M|.tm 1M: \na|.nr a -(3)|.tm -(3): \na|.nr a (m)|.tm (m): \na|.nr a (i)|.tm (i): \na|.nr a 3000000000|.tm 3e9: \na|.nr a 1+3000000000-3000000000|.tm 1+big-big: \na|.nrf f 1.5|.tm f: \n[f]|.nrf f 1.25*2|.tm f: \n[f]|.nrf f +0.5 0.25|.tm f: \n[f] \n+[f]|.nrf f 7%252.5|.tm f: \n[f]|.nrf f 1/3|.tm f: \n[f]|.nrf f 1e40|.tm f: \n[f]|.nrf f 1.5i|.tm f: \n[f]|.nrf f 1>?2.5|.tm f: \n[f]|.nrf f 2>1.5|.tm f: \n[f]|.nrf f 2<=1.5|.tm f: \n[f]|.nrf f 1.5=1.5|.tm f: \n[f]|.nrf f 1.5<>1.5|.tm f: \n[f]|.nrf f 1/0|.tm f: \n[f]|.nrf f -.125|.tm f: \n[f] \nf|.nrf f 1.5 x|.af f i|.nr .g 1|.tm g: \n(.g|.nr z \R'r 5'1|.tm R: \nr|.nr z \R'r +2'1|.tm R: \nr|.nr z \R'r 3x'1|.tm R: \nr|.nr z \R'r 4|.tm R: \nr|.nr z \R'r'1|.tm R: \nr|");
  Write("n3.tr",
    ".de M|.lnr q 5|.lnr q +1|.tm local q: \\nq|.lnrf p 2.5|.tm local p: \\n[p]|..|.M|.tm global q: \nq p: \n[p]|.lnr q 7|.tm q: \nq|.nr a 1234|.af a 00001|.tm af: \na|.af a I|.tm af: \na|.af a x|.tm af: \na|.af a 0|.af b 1|.aln c a|.tm aln: \nc|.rnn a d|.tm rnn: \nd \na|.rr d|.tm rr: \nd \nc|.rr nosuch c d|.watchn e|.nr e 3 1|.tm \n+e|.unwatchn e|.nr e 4|.watchn|.warn 0|.tm warn: \n[.warn]|.warn +scale|.tm warn: \n[.warn]|.warn +range syntax -scale|.tm warn: \n[.warn]|.warn foo|.tm warn: \n[.warn]|.warn 3x|.tm warn: \n[.warn]|.warn 4+4|.tm warn: \n[.warn]|.warn all -number|.tm warn: \n[.warn]|.warn|.tm warn: \n[.warn]|.nr a 1.5e400|.tm e400: \na|.nr a 15e400|.nr a 1e-400|.tm e-400: \na|.nr a 1.5e-1|.tm 1.5e-1: \na|.nr a (0-2147483647-1)/(0-1)|.tm minover: \na|.nr a 9223372036854775807+1|.tm llover: \na|.nr a 1.5|.tm 1.5: \na|.nr a 0-1.5|.tm -1.5: \na|.nr a 1 \}|.nr a (1 \}|.nr a 2e|.nr a ( 1 + 2|.tm paren: \na|.nr a ( 1 )+1|.tm paren2: \na|.nr a 1%C3%A9|.nr a 5 T|.nrf f 1e39|.nrf f 3.5%250|.nrf f 1e10*1e10|.tm f: \n[f]|.nrf f 1e30*1e10|.nrf f 1e300*1e300|.nrf f 7.5%252|.tm f: \n[f]|.nr a 9e15%257|.tm mod: \na|.warn -number|.nr a x|.warn +number|.warn none|.nr x 1/0|.nr x 5%250|.nr x 1x|.nr x y|.tm end|");
  Write("n1.tr",
    ".warn 2147483647|.do xflag 0|.nr a 1+2*3|.tm a: \na|.nr a (1+2)*3|.tm b: \na|.nr a 7/2|.tm 7/2: \na|.nr a 0-7/2|.tm -7/2: \na|.nr a 7%25-3|.tm 7%25-3: \na|.nr a 0-7%253|.tm -7%253: \na|.nr a 3>2|.tm 3>2: \na|.nr a 3<2:1|.tm or: \na|.nr a 2>=2&(1<=0)|.tm and: \na|.nr a 2=2|.tm 2=2: \na|.nr a 2==3|.tm 2==3: \na|.nr a 1i|.tm 1i: \na|.nr a 1c|.tm 1c: \na|.nr a 1P|.tm 1P: \na|.nr a 1p|.tm 1p: \na|.nr a 1m|.tm 1m: \na|.nr a 1n|.tm 1n: \na|.nr a 1v|.tm 1v: \na|.nr a 1u|.tm 1u: \na|.nr a 1.5i|.tm 1.5i: \na|.nr a .25i|.tm .25i: \na|.nr a 1.2.3i|.tm 1.2.3i: \na|.nr a 3x|.tm 3x: \na|.nr a 1D|.tm 1D: \na|.nr a 1s|.tm 1s: \na|.nr a -%7C5|.tm -%7C5: \na|.nr a %7C1i|.tm %7C1i: \na|.nr a 1/0|.tm 1/0: \na|.nr a 5%250|.tm 5%250: \na|.nr a (1+2|.tm (1+2: \na|.nr a 1+2)|.tm 1+2): \na|.nr a x|.tm x: \na|.nr a 3000000000|.tm 3e9: \na|.nr a 2147483647+1|.tm max+1: \na|.nr a 99999999999*99999999999|.tm big: \na|.nr a 1 2|.nr a +5|.tm +5: \na \n+a|.nr a -3|.tm -3: \na|.nr a 2 x|.tm 2 x: \na \n+a|.nr a 5i z|.tm 5i z: \na \n+a|.nr b 1e2|.tm 1e2: \nb|.nr b 5 3|.tm inc: \n+b \n+b \n-b|.nr b 7 -2|.tm inc-: \n+b|.nr b -(4)|.tm -(4): \nb|.nr b 2-(1+(2*3))|.tm nested: \nb|.nr b 1+|.tm 1+: \nb|.nr b \}|.tm brace: \nb|.nr b 1 \}|.nr b 3;|.tm 3;: \nb|.nr|.nr c|.tm c: \nc|.nr c 3 %C3%A9|.nr c 4%C3%A9|.tm c: \nc|.nr c (0-9223372036854775807-1)/(0-1)|.tm minll: \nc|");
  Ma.AddRequest("de", Cp.CaseDe);
  Ma.AddRequest("nr", N.CaseNr); Ma.AddRequest("nrf", N.CaseNrf);
  Ma.AddRequest("lnr", N.CaseLnr); Ma.AddRequest("lnrf", N.CaseLnrf);
  Ma.AddRequest("rr", N.CaseRr); Ma.AddRequest("rnn", N.CaseRnn);
  Ma.AddRequest("af", N.CaseAf); Ma.AddRequest("aln", N.CaseAln);
  Ma.AddRequest("watchn", N.CaseWatchn);
  Ma.AddRequest("unwatchn", N.CaseUnwatchn);
  Ma.AddRequest("warn", N.CaseWarn);
  Ma.AddRequest("tm", Tm); Ma.AddRequest("xflag", Xflag);
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.done := Done; I.realpage := RealPage; Cp.other := Other;
  I.AddFile("n2.tr"); I.AddFile("n3.tr"); I.AddFile("n1.tr");
  I.Init("ps");
  E.env.lss := 12000;  (* devps's 12 points, as the layers above set it *)
  Loop;
  Out.String("status "); Out.Int(status, 0); Out.Ln;
  Remove("n1.tr"); Remove("n2.tr"); Remove("n3.tr")
END TroffNumTest.

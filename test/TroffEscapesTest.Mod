MODULE TroffEscapesTest;
(* Tests of TroffEscapes: the escapes getch does out of copy mode, \h,
   \v, \u, \d, \r, \|, \^, \x, \k, \z and their limits under -x; \B,
   \I; the undefined ones, with and without -x, \@, and \F, \m and \M
   under groff's ways; and \X, \Y, \j, \J, \@{, \@}, \U and \p, which
   are read here and give what the layers above use.

   It writes the documents e1.tr and e0.tr below and reads them as
   troff -z e1.tr e0.tr does, with troff's main loop much simplified,
   as in TroffNumTest, and a \w for these tests: as the C's setwd, but
   that a character is 0 wide and a non-motion counts no em in st. So
   the widths put are of motions alone; where a \w holds characters
   its width isn't put. \(xx is a character of its own (setch's hook).
   A unit's size is devps's (an em 10000 basic units at 10 points).
   Its expected messages are the reference troff's (191015-2e9b0c6, on
   atla, 2026-12-08), troff -z e1.tr e0.tr in C.UTF-8, which ends with
   status 0. After it, checks of what \j, \J, \@, \X, \Y and \U give,
   which are poroff's.

     e1.tr:
     .do warn 2147483647
     .nr a \w'\h'1m''
     .tm h: \na
     .nr a \w'\h'-2.5n'\h'3''
     .tm h2: \na
     .nr a \w'\h'0''
     .tm h0: \na
     .nr a \w'\v'1v'\v'-3p''
     .tm v: \na \n(st \n(sb
     .nr a \w'\u\u\d\r'
     .tm udr: \na \n(st \n(sb
     .nr a \w'\|\^\h'1'\|'
     .tm em6: \na
     .nr a \w'\h'1i'\kx\h'2i'\ky'
     .tm k: \na \nx \ny
     .nr a \w'\z\h'1i''
     .tm z: \na
     .nr a \w'\x'3''
     .tm x: \na \n(sb
     .nr a \w'\x'-1v'\v'1''
     .tm x2: \na \n(sb
     .nr a \w'\h'1m|\h'2m''
     .tm nodelim: \na
     .nr a \w'\v'1v
     .tm nodelim2: \na
     .nr a \w'\h'100000i''
     .tm big: \na
     .nr a \w'\h'-100000i''
     .tm big-: \na
     .nr a \w'\v'100000i''
     .tm bigv: \na \n(sb
     .nr a \w'\h'1'\h'''
     .tm empty: \na
     .nr a \B'3+4'
     .tm B: \na
     .nr a \B'x'
     .tm Bx: \na
     .nr a \B'1'\B'2 '
     .tm B2: \na
     .nr a 1\I'abc'\I'a b'\I'a\h'1'b'\I'a\(emb'
     .tm I: \na
     .nr a 1\I'ab
     .tm I2: \na
     .nr z \w'\q'
     .nr z \w'\@x'
     .nr a \w'\@{\@}\@}'
     .tm @: \na
     .nr z \w'\/\,\;'
     .nr z \w'\F[foo]\m[red]\M(xy'
     .nr .g 1
     .nr z \w'\/\,\F[foo]\m[red]\M(xy\F[]'
     .nr .g 0
     .nr a \w'\X'a b'\h'1''
     .tm X: \na
     .nr a \w'\Y(xx\h'2''
     .tm Y: \na
     .nr a \w'\j'5'\J'3'\h'3''
     .tm j: \na
     .nr z \w'\j'x'\J'7\h'4''
     .nr z \w'\U'2d'\U'zz'\h'5''
     .nr a \w'\p\h'6''
     .tm p: \na
     .nr a \w'\R'r 5'\h'\nr''
     .tm R: \na


     e0.tr:
     .do xflag 0
     .nr z \w"\B\I\j\J\@\T\W\Z\Y\U\;\E\R\A\[em]\h'1'"
     .nr a \w"\h'100000i'"
     .tm big0: \na

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, UnixFiles, UnixErrors, C := TroffChars,
  I := TroffInput, Ma := TroffMacros, M := TroffMsg, E := TroffEnv,
  Cp := TroffCopy, N := TroffNum, R := TroffRegs, Es := TroffEscapes;

VAR
  status: INTEGER;  (* what done was given *)
  xflag0: INTEGER;  (* the C's _xflag *)
  started: BOOLEAN;  (* a text line was read: page 1 *)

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
  IF started THEN RETURN 1 END;
  RETURN 0
END RealPage;

PROCEDURE Done(code: INTEGER);
BEGIN
  status := code
END Done;

(* \(xx, \[xx] and \Cxx: the C's setch, but that every name is the one
   character 500 *)
PROCEDURE SetCh(k: INTEGER): C.Tchar;
VAR c: C.Tchar;
BEGIN
  IF k = ORD("(") THEN c := I.Getch(); c := I.Getch()
  ELSE
    REPEAT c := I.Getch()
    UNTIL (C.Cbits(c) = ORD("]")) OR (C.Cbits(c) = 0AH) OR (c = 0)
  END;
  RETURN 500
END SetCh;

(* A width as the C's width gives it, a character's 0 *)
PROCEDURE Width(i: C.Tchar): INTEGER;
VAR k: INTEGER;
BEGIN
  IF C.Without(i, C.ZBit) # i THEN RETURN 0 END;
  IF ~C.IsMot(i) OR C.IsVMot(i) THEN RETURN 0 END;
  k := C.AbsMot(i);
  IF C.IsNMot(i) THEN k := -k END;
  RETURN k
END Width;

(* \w: setwd, its width pushed back as setn1 puts it *)
PROCEDURE SetWd;
VAR i, delim: C.Tchar; base, wid, k, emsz, n, savhp, savlgf: INTEGER;
  hp, st, sb: R.Reg; s: ARRAY 16 OF CHAR; d: ARRAY 12 OF CHAR;
BEGIN
  hp := R.Get(R.HP); st := R.Get(R.ST); sb := R.Get(R.SB);
  base := 0; wid := 0; sb.val := 0; st.val := 0;
  hp := R.Get(R.CT); hp.val := 0; hp := R.Get(R.HP);
  i := I.Getch();
  IF C.IsMot(i) THEN RETURN END;
  delim := i;
  n := I.noschr; I.noschr := 0;
  savhp := hp.val; hp.val := 0;
  savlgf := I.lgf; I.lgf := 0;
  LOOP
    i := I.Getch();
    IF Es.IsSame(i, delim) OR I.nlflg THEN EXIT END;
    k := Width(i);
    INC(wid, k); INC(hp.val, k);
    IF ~C.IsMot(i) THEN emsz := 0
    ELSIF C.IsVMot(i) THEN
      k := C.AbsMot(i);
      IF C.IsNMot(i) THEN k := -k END;
      DEC(base, k); emsz := 0
    END;
    IF ~C.IsMot(i) OR C.IsVMot(i) THEN
      IF base < sb.val THEN sb.val := base END;
      IF base + emsz > st.val THEN st.val := base + emsz END
    END
  END;
  IF ~Es.IsSame(i, delim) THEN I.NoDelim(SHORT(delim MOD 100H)) END;
  I.noschr := n;
  k := 0; n := ABS(wid);
  REPEAT d[k] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(k) UNTIL n = 0;
  n := 0;
  IF wid < 0 THEN s[0] := "-"; n := 1 END;
  WHILE k > 0 DO DEC(k); s[n] := d[k]; INC(n) END;
  s[n] := 0X;
  I.CPushback(s);
  hp.val := savhp; I.lgf := savlgf
END SetWd;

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
      started := TRUE; I.ch := i; I.Flushi
    END;
    IF I.abandoned THEN EXIT END
  END
END Loop;

(* The checks *)

PROCEDURE Check(name: ARRAY OF CHAR; ok: BOOLEAN);
BEGIN
  IF ok THEN Out.String("ok   - ") ELSE Out.String("FAIL - ") END;
  Out.String(name); Out.Ln
END Check;

(* What the escapes of s give, to the end of the input pushed back, in
   t, n of them *)
PROCEDURE Read(s: ARRAY OF CHAR; VAR t: ARRAY OF C.Tchar; VAR n: INTEGER);
VAR c: C.Tchar;
BEGIN
  I.CPushback("|"); I.CPushback(s);
  n := 0;
  LOOP
    c := I.Getch();
    IF (C.Cbits(c) = ORD("|")) & ~C.IsMot(c) OR (n = LEN(t)) THEN EXIT END;
    t[n] := c; INC(n)
  END
END Read;

PROCEDURE Checks;
VAR t: ARRAY 10 OF C.Tchar; n: INTEGER;
BEGIN
  N.vflag := 1;
  Check("makem -5 v", Es.Makem(-5)
    = C.With(C.With(C.With(C.SAbsMot(5), C.Mot), C.NMot), C.VMot));
  N.vflag := 0;
  Check("makem 7", Es.Makem(7) = C.With(C.SAbsMot(7), C.Mot));
  I.xflag := 1;
  Check("makem big", Es.Makem(C.MaxMot + 1)
    = C.With(C.SAbsMot(C.MaxMot), C.Mot));
  Read("\j'5'", t, n);
  Check("\j", (n = 1) & (t[0] = Es.MkXFunc(C.Penalty, 1000006)));
  Read("\j'-2000000'", t, n);
  Check("\j min", (n = 1) & (t[0] = Es.MkXFunc(C.Penalty, 1)));
  Read("\@{\J'3'\j'+1'\@}x\@}", t, n);
  Check("\@ \J", (n = 4) & (t[0] = Es.MkXFunc(C.DPenal, 1000004))
    & (t[1] = Es.MkXFunc(C.Penalty, 1000005))
    & (t[2] = Es.MkXFunc(C.DPenal, 0)) & (C.Cbits(t[3]) = ORD("x"))
    & (E.env.dpenal = 0) & (E.env.ninlev = 0));
  Read("\X'a b'", t, n);
  Check("\X", (n = 5) & (t[0] = C.XOn) & (t[1] = C.With(ORD("a"), C.ZBit))
    & (t[2] = C.With(C.Unpad, C.ZBit)) & (t[3] = C.With(ORD("b"), C.ZBit))
    & (t[4] = C.XOff));
  Read("\Y(xx", t, n);
  Check("\Y", (n = 2) & (t[0] = Es.MkXFunc(C.YOn, 0))
    & (Es.FetchRq(t[1]) = C.Pair(ORD("x"), ORD("x"))));
  Read("\U'2d'\U'zz'\U'0x2D'\U'-1'x", t, n);
  Check("\U", (n = 3) & (t[0] = Ma.minus) & (t[1] = Ma.minus)
    & (C.Cbits(t[2]) = ORD("x")));
  Read("\z\h'1'\za", t, n);
  Check("\z", (n = 2) & C.IsMot(t[0]) & (t[0] = C.Without(t[0], C.ZBit))
    & (t[1] = C.With(ORD("a"), C.ZBit)))
END Checks;

BEGIN
  RoffDiag.SetName("troff");
  status := -1; xflag0 := 1; started := FALSE;
  Write("e1.tr",
    ".do warn 2147483647|.nr a \w'\h'1m''|.tm h: \na|.nr a \w'\h'-2.5n'\h'3''|.tm h2: \na|.nr a \w'\h'0''|.tm h0: \na|.nr a \w'\v'1v'\v'-3p''|.tm v: \na \n(st \n(sb|.nr a \w'\u\u\d\r'|.tm udr: \na \n(st \n(sb|.nr a \w'\%7C\^\h'1'\%7C'|.tm em6: \na|.nr a \w'\h'1i'\kx\h'2i'\ky'|.tm k: \na \nx \ny|.nr a \w'\z\h'1i''|.tm z: \na|.nr a \w'\x'3''|.tm x: \na \n(sb|.nr a \w'\x'-1v'\v'1''|.tm x2: \na \n(sb|.nr a \w'\h'1m%7C\h'2m''|.tm nodelim: \na|.nr a \w'\v'1v|.tm nodelim2: \na|.nr a \w'\h'100000i''|.tm big: \na|.nr a \w'\h'-100000i''|.tm big-: \na|.nr a \w'\v'100000i''|.tm bigv: \na \n(sb|.nr a \w'\h'1'\h'''|.tm empty: \na|.nr a \B'3+4'|.tm B: \na|.nr a \B'x'|.tm Bx: \na|.nr a \B'1'\B'2 '|.tm B2: \na|.nr a 1\I'abc'\I'a b'\I'a\h'1'b'\I'a\(emb'|.tm I: \na|.nr a 1\I'ab|.tm I2: \na|.nr z \w'\q'|.nr z \w'\@x'|.nr a \w'\@{\@}\@}'|.tm @: \na|.nr z \w'\/\,\;'|.nr z \w'\F[foo]\m[red]\M(xy'|.nr .g 1|.nr z \w'\/\,\F[foo]\m[red]\M(xy\F[]'|.nr .g 0|.nr a \w'\X'a b'\h'1''|.tm X: \na|.nr a \w'\Y(xx\h'2''|.tm Y: \na|.nr a \w'\j'5'\J'3'\h'3''|.tm j: \na|.nr z \w'\j'x'\J'7\h'4''|.nr z \w'\U'2d'\U'zz'\h'5''|.nr a \w'\p\h'6''|.tm p: \na|.nr a \w'\R'r 5'\h'\nr''|.tm R: \na|");
  Write("e0.tr",
    ".do xflag 0|.nr z \w%22\B\I\j\J\@\T\W\Z\Y\U\;\E\R\A\[em]\h'1'%22|.nr a \w%22\h'100000i'%22|.tm big0: \na|");
  Ma.AddRequest("nr", N.CaseNr); Ma.AddRequest("warn", N.CaseWarn);
  Ma.AddRequest("tm", Tm); Ma.AddRequest("xflag", Xflag);
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.done := Done; I.realpage := RealPage;
  Es.setwd := SetWd; Es.setch := SetCh;
  I.AddFile("e1.tr"); I.AddFile("e0.tr");
  I.Init("ps");
  E.env.lss := 12000;  (* devps's 12 points, as the layers above set it *)
  Checks;
  Loop;
  Out.String("status "); Out.Int(status, 0); Out.Ln;
  Remove("e1.tr"); Remove("e0.tr")
END TroffEscapesTest.

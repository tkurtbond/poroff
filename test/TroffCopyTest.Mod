MODULE TroffCopyTest;
(* Tests of TroffCopy: copy mode's escapes, the arguments of a macro
   and of \*[...], \$ in its forms with .shift, \n, \g and \V, the
   definitions of .de, .am, .ds, .as, .lds and .ig, with an end macro,
   the escape character's .ec, .eo, .ecs, .ecr, .escoff and .escon, and
   a macro's last line with a comment.

   It writes the documents c1.tr to c4.tr below and reads them as troff
   -z c1.tr c2.tr c3.tr c4.tr does, with troff's main loop and the few
   requests TroffCopy does not give done here, much simplified: .nr
   (a value and an increment of digits alone), .af, .warn and .xflag,
   and .tm, as the C's tmtmcwr writes it (.do is the main loop's). A
   text line is dropped, but the page it would begin is given in the
   messages after it.
   Its expected messages are the reference troff's (191015-2e9b0c6, on
   atla, 2026-12-07), troff -z c1.tr c2.tr c3.tr c4.tr in C.UTF-8,
   which ends with status 0, but where poroff does as groff 1.25 does,
   checked by hand (PLAN.md, Phase 7.3, chunk 2): the .de y in c4.tr,
   which the C's .lds with no name makes local, and refuses (decision
   11); \V(LC, the variable LC (#2a); \*[t a ], one argument (#3a);
   .shift 20, none left (#4a); the n, n2, N, a1, a2 and a3 lines,
   groff's errors and nothing interpolated (#5a); and .escoff's
   messages, on one line (#6a).

     c1.tr:
     .do xflag 3
     .warn 41472
     .tm escapes: \{ \} \e \  \~ \& \) \c \! [\t] [\a] \% \: \' \` \_ \- \. \\ x
     .tm comment \" gone
     .tm hash \# gone
     .tm concealed\
     newline
     .nr a 5 2
     .tm n: \na \n+a \n-a \n(.$ \n[a] [\n x] \n(xx \n[yy]
     .tm n2: [\n
     .af a i
     .tm g: \ga \na \gb \g(zz
     .ds s string
     .tm s: \*s \*(ss \*[s] \*[s  ] \*[nosuch a] \*q
     .tm V: [\V[NOSUCHVAR]] [\V(LC] [\VQ] [\V[LC_ALL]]
     .tm E: \E \z

     c2.tr:
     .de M
     .tm M: \\n(.$ [\\$1] [\\$2] [\\$3] all=\\$* at=\\$@ name=\\$0
     .shift
     .tm shifted: \\n(.$ [\\$1] [\\$2]
     ..
     .M a "b c" "d""e" f
     .M "" x
     .M "unterminated
     .M a \} b
     .M \}
     .M "q"r s
     .ds t T[\\$1,\\$2,\\n(.$]
     .tm t: \*[t a b] \*[t a ] \*[t "x y" z] \*[t] \*[t ]
     .tm t2: \*[t a
     .de N
     .tm N: \\$(01 \\$(10 \\$[11] \\$[1x] \\$[] \\$(1
     .tm a1: [\\$x] [\\$(1x] [\\$[ 1]] [\\$(x1] [\\$ ]
     .tm a2: [\\$[1
     .tm a3: [\\$( ] [\\$[01]]
     .shift 3
     .tm N: \\n(.$ \\$1 \\$8
     .shift 20
     .tm N: \\n(.$ \\$1
     ..
     .N 1 2 3 4 5 6 7 8 9 10 11 12

     c3.tr:
     .de XX
     .tm XX called \\$1
     ..
     .ig
     .tm not seen \n+a
     ..
     .tm a=\na
     .ig XX
     .tm not seen
     .XX
     .de A EN
     .tm A one
     . .
     ..x
     .EN
     .A
     .am A
     .tm A two
     ..
     .A
     .as s " more
     .tm s: \*s
     .ec !
     .tm ec: !na \na
     .ec
     .eo
     .tm eo: \na
     .ec
     .ecs
     .ec #
     .ecr
     .tm ecr: \na
     .escoff n
     .tm escoff: \na \*s
     .escon n
     .tm escon: \na
     .escoff \e \% \{
     .de T
     .tm tail \" comment
     ..
     .T
     .tm after T

     c4.tr:
     .de L
     .lds
     .de y
     .tm y
     \\..
     .y
     .lds l loc
     .tm l: \\*l
     ..
     .L
     .tm l outside: \*l
     .tm end

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, UnixFiles, UnixErrors, C := TroffChars,
  I := TroffInput, Ma := TroffMacros, M := TroffMsg, E := TroffEnv,
  R := TroffRegs, Cp := TroffCopy;

VAR
  status: INTEGER;  (* what done was given *)
  page: INTEGER;  (* 1 once a text line has begun the page, for the
    messages' "; page 1" *)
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
  RETURN page
END RealPage;

PROCEDURE Done(code: INTEGER);
BEGIN
  status := code
END Done;

(* a number of digits alone; FALSE, with nothing read, if there are
   none *)
PROCEDURE Number(VAR n: INTEGER): BOOLEAN;
VAR i: C.Tchar; any: BOOLEAN;
BEGIN
  n := 0; any := FALSE; i := I.Getch();
  WHILE (C.Cbits(i) >= ORD("0")) & (C.Cbits(i) <= ORD("9")) DO
    n := n * 10 + C.Cbits(i) - ORD("0"); any := TRUE; i := I.Getch()
  END;
  I.ch := i;
  RETURN any
END Number;

PROCEDURE Hatoi(): INTEGER;
VAR n: INTEGER;
BEGIN
  IF Number(n) THEN END;
  RETURN n
END Hatoi;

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

(* .nr name value [increment] *)
PROCEDURE Nr;
VAR i: INTEGER; p: R.Reg;
BEGIN
  INC(I.lgf);
  IF ~I.Skip(TRUE) THEN
    i := I.Getrq({0, 1});
    IF (i # 0) & ~I.Skip(TRUE) THEN
      p := R.NrReg(i, FALSE);
      R.SetValue(p, Hatoi(), 0, FALSE);
      IF ~I.Skip(FALSE) THEN R.SetInc(p, Hatoi(), 0, FALSE) END
    END
  END;
  DEC(I.lgf)
END Nr;

(* .af name c *)
PROCEDURE Af;
VAR i: INTEGER;
BEGIN
  INC(I.lgf);
  IF ~I.Skip(TRUE) THEN
    i := I.Getrq({0, 1});
    IF (i # 0) & ~I.Skip(TRUE) THEN R.SetFormat(i, I.Getach()) END
  END;
  DEC(I.lgf)
END Af;

PROCEDURE Warn;
BEGIN
  IF ~I.Skip(FALSE) THEN M.warn := Hatoi() END
END Warn;

PROCEDURE Xflag;
BEGIN
  IF ~I.Skip(TRUE) THEN xflag0 := Hatoi() MOD 4; I.xflag := xflag0 END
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
      I.noschr := TRUE; b := I.Control(j, TRUE); I.noschr := FALSE;
      I.Flushi
    ELSE
      I.ch := i; I.Flushi; page := 1
    END;
    IF I.abandoned THEN EXIT END
  END
END Loop;

BEGIN
  RoffDiag.SetName("troff");
  status := -1; xflag0 := 1; page := 0;
  Write("c1.tr",
    ".do xflag 3|.warn 41472|.tm escapes: \{ \} \e \  \~ \& \) \c \! [\t] [\a] \%25 \: \' \` \_ \- \. \\ x|.tm comment \%22 gone|.tm hash \# gone|.tm concealed\|newline|.nr a 5 2|.tm n: \na \n+a \n-a \n(.$ \n[a] [\n x] \n(xx \n[yy]|.tm n2: [\n|.af a i|.tm g: \ga \na \gb \g(zz|.ds s string|.tm s: \*s \*(ss \*[s] \*[s  ] \*[nosuch a] \*q|.tm V: [\V[NOSUCHVAR]] [\V(LC] [\VQ] [\V[LC_ALL]]|.tm E: \E \z|");
  Write("c2.tr",
    ".de M|.tm M: \\n(.$ [\\$1] [\\$2] [\\$3] all=\\$* at=\\$@ name=\\$0|.shift|.tm shifted: \\n(.$ [\\$1] [\\$2]|..|.M a %22b c%22 %22d%22%22e%22 f|.M %22%22 x|.M %22unterminated|.M a \} b|.M \}|.M %22q%22r s|.ds t T[\\$1,\\$2,\\n(.$]|.tm t: \*[t a b] \*[t a ] \*[t %22x y%22 z] \*[t] \*[t ]|.tm t2: \*[t a|.de N|.tm N: \\$(01 \\$(10 \\$[11] \\$[1x] \\$[] \\$(1|.tm a1: [\\$x] [\\$(1x] [\\$[ 1]] [\\$(x1] [\\$ ]|.tm a2: [\\$[1|.tm a3: [\\$( ] [\\$[01]]|.shift 3|.tm N: \\n(.$ \\$1 \\$8|.shift 20|.tm N: \\n(.$ \\$1|..|.N 1 2 3 4 5 6 7 8 9 10 11 12|");
  Write("c3.tr",
    ".de XX|.tm XX called \\$1|..|.ig|.tm not seen \n+a|..|.tm a=\na|.ig XX|.tm not seen|.XX|.de A EN|.tm A one|. .|..x|.EN|.A|.am A|.tm A two|..|.A|.as s %22 more|.tm s: \*s|.ec !|.tm ec: !na \na|.ec|.eo|.tm eo: \na|.ec|.ecs|.ec #|.ecr|.tm ecr: \na|.escoff n|.tm escoff: \na \*s|.escon n|.tm escon: \na|.escoff \e \%25 \{|.de T|.tm tail \%22 comment|..|.T|.tm after T|");
  Write("c4.tr",
    ".de L|.lds|.de y|.tm y|\\..|.y|.lds l loc|.tm l: \\*l|..|.L|.tm l outside: \*l|.tm end|");
  Ma.AddRequest("de", Cp.CaseDe); Ma.AddRequest("am", Cp.CaseAm);
  Ma.AddRequest("ds", Cp.CaseDs); Ma.AddRequest("as", Cp.CaseAs);
  Ma.AddRequest("lds", Cp.CaseLds); Ma.AddRequest("ig", Cp.CaseIg);
  Ma.AddRequest("ec", Cp.CaseEc); Ma.AddRequest("eo", Cp.CaseEo);
  Ma.AddRequest("ecs", Cp.CaseEcs); Ma.AddRequest("ecr", Cp.CaseEcr);
  Ma.AddRequest("escoff", Cp.CaseEscoff);
  Ma.AddRequest("escon", Cp.CaseEscon);
  Ma.AddRequest("shift", Cp.CaseShift);
  Ma.AddRequest("tm", Tm); Ma.AddRequest("nr", Nr);
  Ma.AddRequest("af", Af); Ma.AddRequest("warn", Warn);
  Ma.AddRequest("xflag", Xflag);
  (* \-, \', \` and \_ give characters of a font, none here *)
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.done := Done; I.realpage := RealPage; I.hatoi := Hatoi; Cp.number := Number;
  I.AddFile("c1.tr"); I.AddFile("c2.tr"); I.AddFile("c3.tr");
  I.AddFile("c4.tr");
  I.Init("ps");
  Loop;
  Out.String("status "); Out.Int(status, 0); Out.Ln;
  Remove("c1.tr"); Remove("c2.tr"); Remove("c3.tr"); Remove("c4.tr")
END TroffCopyTest.

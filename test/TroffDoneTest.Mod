MODULE TroffDoneTest;
(* Tests of how troff ends, and of the requests that end or change its
   input: TroffInput's EndInput, EndLastPage, EndOutput, Exit and
   AbortInput (the C's done, done1, done2, done3 and edone), with Resume
   in place of the C's longjmp to mainloop; .ex, .nx, .pso and .em;
   and control's limits, .recursionlimit's, on a macro's recursion.

   Since troff exits there, each scenario is run as a child: run with
   no argument, it writes the documents below and runs itself once for
   each scenario, with the scenario's number as its argument, putting
   on standard output the scenario's files and the child's exit
   status. A child reads its files as troff -z does, with troff's main
   loop much simplified, as in TroffNumTest, and exits with troff's
   error. Its expected messages, and the statuses, are the reference
   troff's (191015-2e9b0c6, on Fedora, 2026-12-08), troff -z with each
   scenario's files in C.UTF-8. .pso and .recursionlimit are reached
   through .do, as their names have more than two characters.
   The scenarios: a1.tr; b1.tr b2.tr; b2.tr b3.tr b4.tr; c1.tr; c2.tr; c3.tr; p.tr; e1.tr; e2.tr f2.tr; f1.tr f2.tr.

     a1.tr:
     .tm a1
     .de M
     .tm in M
     .ex
     .tm not M
     ..
     .so a2.tr
     .tm not a1

     a2.tr:
     .tm a2
     .M
     .tm not a2

     b1.tr:
     .tm b1
     .nx b3.tr
     .tm not b1

     b2.tr:
     .tm b2

     b3.tr:
     .tm b3
     .de N
     .tm in N
     .nx
     .tm not N
     ..
     .N
     .tm not b3

     b4.tr:
     .tm b4
     .do pso echo .tm $0
     .do pso printf '.do warn 2147483647\\n.tm in pso\\n.nr a x\\n'
     .tm after pso
     .do pso exit 3
     .tm after exit
     .do pso
     .tm not b4

     c1.tr:
     .de R
     .R
     .nr z 1
     ..
     .tm c1
     .do recursionlimit 5
     .R
     .tm not c1

     c2.tr:
     .de T
     .tm T
     .T
     ..
     .do recursionlimit 0 3
     .T
     .tm not c2

     c3.tr:
     .de R
     .R
     .nr z 1
     ..
     .R

     p.tr:
     .tm pso \n(.c
     .do pso cat p.tr
     .tm not p

     e1.tr:
     .de E
     .tm in E
     .tm still E
     ..
     .em E
     .tm e1
     .ex
     .tm not e1

     e2.tr:
     .de E
     .tm in E
     .ex
     .tm not E
     ..
     .em E
     .tm e2

     f1.tr:
     .tm f1
     .nx nosuch.tr
     .tm not f1

     f2.tr:
     .tm f2

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, Cp := TroffCopy, N := TroffNum;

CONST Scenarios = 10;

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

(* No escape out of copy mode here *)
PROCEDURE Other(k: INTEGER; j: C.Tchar; VAR i: C.Tchar): BOOLEAN;
BEGIN
  i := j; RETURN TRUE
END Other;

(* The requests *)

(* .em: caseem *)
PROCEDURE Em;
BEGIN
  INC(I.lgf); IF I.Skip(TRUE) THEN END;
  I.em := I.Getrq({0})
END Em;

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

(* troff's main loop, for requests and macros; a text line is read and
   dropped *)
PROCEDURE Loop;
VAR i: C.Tchar; j: INTEGER; b: BOOLEAN;
BEGIN
  LOOP
    I.xflag := 1;
    I.charf := FALSE; I.copyf := 0; I.lgf := 0; I.nflush := FALSE;
    I.nlflg := FALSE;
    I.bol := TRUE; i := I.Getch(); I.bol := FALSE;
    IF I.abandoned & ~I.Resume() THEN EXIT END;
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
    IF I.abandoned & ~I.Resume() THEN EXIT END
  END
END Loop;

(* The scenario k's files, each followed by a space *)
PROCEDURE Files(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("a1.tr ", s)
  | 2: COPY("b1.tr b2.tr ", s)
  | 3: COPY("b2.tr b3.tr b4.tr ", s)
  | 4: COPY("c1.tr ", s)
  | 5: COPY("c2.tr ", s)
  | 6: COPY("c3.tr ", s)
  | 7: COPY("p.tr ", s)
  | 8: COPY("e1.tr ", s)
  | 9: COPY("e2.tr f2.tr ", s)
  | 10: COPY("f1.tr f2.tr ", s)
  END
END Files;

(* A child: troff -z over scenario k's files *)
PROCEDURE Child(k: INTEGER);
VAR s: ARRAY 64 OF CHAR; name: ARRAY 16 OF CHAR; i, j: INTEGER;
BEGIN
  Files(k, s);
  i := 0;
  WHILE s[i] # 0X DO
    j := 0;
    WHILE s[i] # " " DO name[j] := s[i]; INC(i); INC(j) END;
    name[j] := 0X; INC(i);
    I.AddFile(name)
  END;
  Ma.AddRequest("de", Cp.CaseDe); Ma.AddRequest("nr", N.CaseNr);
  Ma.AddRequest("warn", N.CaseWarn);
  Ma.AddRequest("recursionlimit", N.CaseRecursionLimit);
  Ma.AddRequest("so", I.CaseSo); Ma.AddRequest("nx", I.CaseNx);
  Ma.AddRequest("pso", I.CasePso); Ma.AddRequest("ex", I.CaseEx);
  Ma.AddRequest("em", Em); Ma.AddRequest("tm", Tm);
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.Init("ps");
  E.env.lss := 12000;  (* devps's 12 points, as the layers above set it *)
  Loop;
  RoffDiag.Exit(I.error)
END Child;

(* The parent: each scenario run as a child, in turn *)
PROCEDURE Parent;
VAR k: INTEGER; s: ARRAY 64 OF CHAR; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  Write("a1.tr",
    ".tm a1|.de M|.tm in M|.ex|.tm not M|..|.so a2.tr|.tm not a1|");
  Write("a2.tr",
    ".tm a2|.M|.tm not a2|");
  Write("b1.tr",
    ".tm b1|.nx b3.tr|.tm not b1|");
  Write("b2.tr",
    ".tm b2|");
  Write("b3.tr",
    ".tm b3|.de N|.tm in N|.nx|.tm not N|..|.N|.tm not b3|");
  Write("b4.tr",
    ".tm b4|.do pso echo .tm $0|.do pso printf '.do warn 2147483647\\n.tm in pso\\n.nr a x\\n'|.tm after pso|.do pso exit 3|.tm after exit|.do pso|.tm not b4|");
  Write("c1.tr",
    ".de R|.R|.nr z 1|..|.tm c1|.do recursionlimit 5|.R|.tm not c1|");
  Write("c2.tr",
    ".de T|.tm T|.T|..|.do recursionlimit 0 3|.T|.tm not c2|");
  Write("c3.tr",
    ".de R|.R|.nr z 1|..|.R|");
  Write("p.tr",
    ".tm pso \n(.c|.do pso cat p.tr|.tm not p|");
  Write("e1.tr",
    ".de E|.tm in E|.tm still E|..|.em E|.tm e1|.ex|.tm not e1|");
  Write("e2.tr",
    ".de E|.tm in E|.ex|.tm not E|..|.em E|.tm e2|");
  Write("f1.tr",
    ".tm f1|.nx nosuch.tr|.tm not f1|");
  Write("f2.tr",
    ".tm f2|");
  self := RoffArgs.Get(0);
  FOR k := 1 TO Scenarios DO
    Files(k, s);
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    Out.String(s);
    IF UnixProcesses.Start(cmd, p, err) & UnixProcesses.Wait(p, err) THEN
      IF p.exited THEN Out.String("status ") ELSE Out.String("signal ") END;
      Out.Int(p.status, 0)
    ELSE Out.String(err.text)
    END;
    Out.Ln
  END;
  Remove("a1.tr");
  Remove("a2.tr");
  Remove("b1.tr");
  Remove("b2.tr");
  Remove("b3.tr");
  Remove("b4.tr");
  Remove("c1.tr");
  Remove("c2.tr");
  Remove("c3.tr");
  Remove("p.tr");
  Remove("e1.tr");
  Remove("e2.tr");
  Remove("f1.tr");
  Remove("f2.tr");
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("troff");
  I.realpage := RealPage; Cp.other := Other;
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffDoneTest.

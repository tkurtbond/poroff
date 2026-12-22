MODULE TroffLoopTest;
(* Tests of troff's loops, TroffCond: .while on one line and with a
   block, .break and .continue in one loop and in nested ones, with a
   count, outside a loop and with more levels than there are, .return
   out of a loop in a macro and at the top, \$1 in a loop in a macro,
   a false condition at once, a bare .while, braces on the .while's
   line, excess \}, .while nested on one line, .chomp's line, and a
   loop's block that the input's end ends. Every document sets xflag
   3, or 2 in u.tr: below 2, .while is .wh, as the C reads two
   characters of a request's name.

   As in TroffCondTest, each scenario is run as a child: run with no
   argument, it writes the documents below and runs itself once for
   each scenario, with the scenario's number as its argument, putting
   on standard output the scenario's file and the child's exit status.
   A child reads its file as troff -z does, through TroffMain.Run,
   with its own .tm (TroffCondTest's). Its expected messages, and the
   statuses, are the reference troff's (191015-2e9b0c6, on Fedora,
   2026-12-09), troff -z with each scenario's file in C.UTF-8. The
   text lines, on standard output, were checked against the C's calls
   of text() in a debug build of the reference: a line of \} alone is
   text, its RIGHT dropped by the line builder, once for each time
   round the loop it is in (lines 9, 16, 26, 36 and 59, the last in
   M), and line 79's \}\} too. The C's first call only begins page 1
   and is made again for the same line.

   Where poroff differs from the reference by the user's choice
   (PLAN.md, Phase 7.4, chunk 3; docs/user/differences.md), the
   expected messages are poroff's, checked by hand:
   - #1b: a bare .while says "while: missing argument" under .warn,
     where the C names its request with a control-K, and does nothing,
     where the C's eats the next line: w1.tr's "after bare while", and
     u.tr's, are said.

   What .chomp does to the line it ends is Phase 7.5's.

   The documents:

     w1.tr:
     .do xflag 3
     .tm w1
     .nr i 0 1
     .while \n+i<4 .tm loop \ni
     .nr i 0 1
     .while \n+i<4 \{\
     .tm block \ni
     .if \ni=2 .tm two
     \}
     .tm after block
     .nr i 0 1
     .while \n+i<10 \{\
     .if \ni=3 .continue
     .if \ni=5 .break
     .tm cb \ni
     \}
     .nr i 0
     .while \n[i]<3 \{\
     .nr i +1
     .nr j 0
     .while \n[j]<3 \{\
     .nr j +1
     .if \n[j]=2 .continue 2
     .tm nest \n[i] \n[j]
     \}
     \}
     .nr i 0
     .while \n[i]<3 \{\
     .nr i +1
     .nr j 0
     .while \n[j]<3 \{\
     .nr j +1
     .if \n[j]=2 .break 2
     .tm nb \n[i] \n[j]
     \}
     \}
     .tm after nb
     .break
     .continue
     .warn
     .break
     .continue
     .nr i 0
     .while \n[i]<2 \{\
     .nr i +1
     .break 3
     .tm not
     \}
     .tm after break 3
     .de M
     .tm M \\$1
     .nr k 0 1
     .while \\n+k<5 \{\
     .if \\nk=2 .return
     .tm Mk \\nk \\$1
     \}
     .tm not M
     ..
     .M arg
     .tm after M
     .de A
     .tm A \\$1 \\$2
     ..
     .nr i 0 1
     .while \n+i<3 .A x \ni
     .while 0 .tm not
     .while 0 \{\
     .tm not 0
     \}
     .tm after 0
     .return
     .tm after top return
     .chomp .tm chomp
     .while
     .tm after bare while
     .nr i 0 1
     .while \n+i<3 \{ .tm brace \ni \}
     .nr i 0 1
     .while \n+i<2 \}\}
     .tm excess
     .nr i 0 1
     .while \n+i<3 .while \n+i<2 .tm inner \ni
     .tm end \ni

     u.tr:
     .do xflag 2
     .tm u
     .while
     .tm after bare while
     .nr i 0 1
     .while \n+i<3 .tm xflag 2 \ni
     .while 1 \{\
     .tm never

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, Names := TroffNames, T := TroffMain,
  Cond := TroffCond;

CONST
  Scenarios = 2;
  Max = 16384;  (* a document's bytes *)

VAR
  started: BOOLEAN;  (* a text line has begun the first page *)
  buf: ARRAY Max OF CHAR;  (* the document being made *)
  len: INTEGER;

PROCEDURE Begin;
BEGIN
  len := 0
END Begin;

(* Adds a line to the document: %XX a byte *)
PROCEDURE Add(s: ARRAY OF CHAR);
VAR k: INTEGER;

  PROCEDURE Hex(c: CHAR): INTEGER;
  BEGIN
    IF c <= "9" THEN RETURN ORD(c) - ORD("0") END;
    RETURN ORD(c) - ORD("A") + 10
  END Hex;

BEGIN
  k := 0;
  WHILE s[k] # 0X DO
    IF s[k] = "%" THEN
      buf[len] := CHR(Hex(s[k + 1]) * 16 + Hex(s[k + 2])); INC(k, 2);
      INC(len)
    ELSE buf[len] := s[k]; INC(len)
    END;
    INC(k)
  END;
  buf[len] := 0AX; INC(len)
END Add;

PROCEDURE Save(name: ARRAY OF CHAR);
VAR fd, done: LONGINT; err: UnixErrors.Error; ok: BOOLEAN;
BEGIN
  ok := UnixFiles.OpenWrite(name, {UnixFiles.create, UnixFiles.truncate},
    1A4H, fd, err);
  ASSERT(ok);
  ok := UnixFiles.Write(fd, buf, 0, len, done, err);
  ASSERT(ok & (done = len));
  UnixFiles.Close(fd)
END Save;

PROCEDURE Remove(name: ARRAY OF CHAR);
VAR err: UnixErrors.Error;
BEGIN
  IF ~UnixFiles.Remove(name, err) THEN
    RoffOut.String(err.text); RoffOut.Ln
  END
END Remove;

(* A character of a line: printable ASCII as itself, else ? *)
PROCEDURE Put(i: C.Tchar);
VAR j: INTEGER;
BEGIN
  j := C.Cbits(i);
  IF (j >= 20H) & (j < 7FH) & ~C.IsMot(i) THEN RoffOut.Char(CHR(j))
  ELSE RoffOut.Char("?")
  END
END Put;

(* The hooks *)

PROCEDURE RealPage(): INTEGER;
BEGIN
  IF started THEN RETURN 1 END;
  RETURN 0
END RealPage;

(* text: the line from TroffInput.ch to its newline *)
PROCEDURE Text;
VAR i: C.Tchar;
BEGIN
  started := TRUE;
  RoffOut.String("text: ");
  i := I.Getch();
  WHILE C.Cbits(i) # 0AH DO Put(i); i := I.Getch() END;
  RoffOut.Ln;
  I.nlflg := TRUE;
  E.SetNel  (* the line begun anew, as the line builder will *)
END Text;

(* findft(name, 0) # -1, for devps's R, B and the font at 1 *)
PROCEDURE FontExists(name: INTEGER): BOOLEAN;
VAR s: RoffStrings.String;
BEGIN
  s := Names.Name(name);
  RETURN (s^ = "R") OR (s^ = "B") OR (s^ = "1")
END FontExists;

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

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("w1.tr", s)
  | 2: COPY("u.tr", s)
  END
END File;

(* A child: troff -z over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  T.Set("tm", Tm);
  T.text := Text; Cond.fontExists := FontExists;
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.Init("ps");
  E.env.lss := 12000;  (* devps's 12 points, as the layers above set it *)
  E.env.ll := 468000;  (* devps's 6.5i, as the layers above set it *)
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffDiag.Exit(I.error)
END Child;

(* The documents *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".tm w1");
  Add(".nr i 0 1");
  Add(".while \n+i<4 .tm loop \ni");
  Add(".nr i 0 1");
  Add(".while \n+i<4 \{\");
  Add(".tm block \ni");
  Add(".if \ni=2 .tm two");
  Add("\}");
  Add(".tm after block");
  Add(".nr i 0 1");
  Add(".while \n+i<10 \{\");
  Add(".if \ni=3 .continue");
  Add(".if \ni=5 .break");
  Add(".tm cb \ni");
  Add("\}");
  Add(".nr i 0");
  Add(".while \n[i]<3 \{\");
  Add(".nr i +1");
  Add(".nr j 0");
  Add(".while \n[j]<3 \{\");
  Add(".nr j +1");
  Add(".if \n[j]=2 .continue 2");
  Add(".tm nest \n[i] \n[j]");
  Add("\}");
  Add("\}");
  Add(".nr i 0");
  Add(".while \n[i]<3 \{\");
  Add(".nr i +1");
  Add(".nr j 0");
  Add(".while \n[j]<3 \{\");
  Add(".nr j +1");
  Add(".if \n[j]=2 .break 2");
  Add(".tm nb \n[i] \n[j]");
  Add("\}");
  Add("\}");
  Add(".tm after nb");
  Add(".break");
  Add(".continue");
  Add(".warn");
  Add(".break");
  Add(".continue");
  Add(".nr i 0");
  Add(".while \n[i]<2 \{\");
  Add(".nr i +1");
  Add(".break 3");
  Add(".tm not");
  Add("\}");
  Add(".tm after break 3");
  Add(".de M");
  Add(".tm M \\$1");
  Add(".nr k 0 1");
  Add(".while \\n+k<5 \{\");
  Add(".if \\nk=2 .return");
  Add(".tm Mk \\nk \\$1");
  Add("\}");
  Add(".tm not M");
  Add("..");
  Add(".M arg");
  Add(".tm after M");
  Add(".de A");
  Add(".tm A \\$1 \\$2");
  Add("..");
  Add(".nr i 0 1");
  Add(".while \n+i<3 .A x \ni");
  Add(".while 0 .tm not");
  Add(".while 0 \{\");
  Add(".tm not 0");
  Add("\}");
  Add(".tm after 0");
  Add(".return");
  Add(".tm after top return");
  Add(".chomp .tm chomp");
  Add(".while");
  Add(".tm after bare while");
  Add(".nr i 0 1");
  Add(".while \n+i<3 \{ .tm brace \ni \}");
  Add(".nr i 0 1");
  Add(".while \n+i<2 \}\}");
  Add(".tm excess");
  Add(".nr i 0 1");
  Add(".while \n+i<3 .while \n+i<2 .tm inner \ni");
  Add(".tm end \ni");
  Save("w1.tr");
  Begin;
  Add(".do xflag 2");
  Add(".tm u");
  Add(".while");
  Add(".tm after bare while");
  Add(".nr i 0 1");
  Add(".while \n+i<3 .tm xflag 2 \ni");
  Add(".while 1 \{\");
  Add(".tm never");
  Save("u.tr")
END Documents;

(* The parent: each scenario run as a child, in turn *)
PROCEDURE Parent;
VAR k: INTEGER; s: ARRAY 16 OF CHAR; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  Documents;
  self := RoffArgs.Get(0);
  FOR k := 1 TO Scenarios DO
    File(k, s);
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    RoffOut.String(s); RoffOut.Ln; RoffOut.Flush;
    IF UnixProcesses.Start(cmd, p, err) & UnixProcesses.Wait(p, err) THEN
      IF p.exited THEN RoffOut.String("status ")
      ELSE RoffOut.String("signal ")
      END;
      RoffOut.Int(p.status)
    ELSE RoffOut.String(err.text)
    END;
    RoffOut.Ln
  END;
  FOR k := 1 TO Scenarios DO File(k, s); Remove(s) END;
  RoffOut.Flush
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("troff");
  I.realpage := RealPage; started := FALSE;
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffLoopTest.

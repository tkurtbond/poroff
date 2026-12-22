MODULE TroffMainTest;
(* Tests of troff's main loop and request table, TroffMain: the control
   characters (.cc, .c2), .do, .nop, .xflag and .cp, .ev and .evc by
   number and by name, .em, requests not yet ported doing nothing, text
   and transparent lines through the hooks, "job looping", and Run's
   Resume after troff's ending.

   As in TroffDoneTest, each scenario is run as a child: run with no
   argument, it writes the documents below and runs itself once for
   each scenario, with the scenario's number as its argument, putting
   on standard output the scenario's file and the child's exit status.
   A child reads its file as troff -z does, through TroffMain.Run, with
   its own .tm (TroffDoneTest's) set in the table with TroffMain.Set.
   Its expected messages, and the statuses, are the reference troff's
   (191015-2e9b0c6, on Fedora, 2026-12-09), troff -z with each scenario's
   file in C.UTF-8, but for "environment stack underflow" (m1.tr, line
   38, and v3.tr, line 3), where the reference is silent and poroff
   says what groff does (the user's #3b, PLAN.md, Phase 7.2, chunk 3),
   and for j.tr's, which no document of the reference made the same
   way: its "job looping", on the 22nd eject in a row, and the stack
   dump under it, are checked by hand against n1.c's mainloop.

   A child's text hook puts each text line on standard output after
   "text: ", its transparent hook each \! line after "transparent: ",
   and its .nb, which the reference doesn't have, the env's nb (which
   c2 sets): checked by hand against the reference's troff -a, which
   gives m1.tr's text lines as "text line one", " text 19" and
   "transparent 20", and a blank line for the .do nop with nothing
   after it, which poroff doesn't give, as groff doesn't (the user's
   #1b, PLAN.md, Phase 7.4, chunk 1). The scenarios: m1.tr; e.tr; v1.tr; v2.tr; v3.tr; j.tr.

     m1.tr:
     .tm m1
     .cc #
     #tm cc is #
     .tm not a request
     #cc
     .tm cc back
     .c2 !
     !tm c2 is !
     !nb
     .nb
     .c2
     'tm c2 back
     .do nop .tm nop
     .do nop
     .do nop    \{\{.tm nop braces
     .nop .tm not nop
     .  tm spaces
     .<tab>tm tab
     text line one
       text \n(.c
     \!transparent \n(.c
     .ft B
     .sp 3
     .do box
     .do tm via do
     .tm \n(.g \n(.C \n(.x
     .do xflag 3
     .nop .tm nop at 3
     .ev 1
     .cc #
     #tm ev \n[.ev]
     #ev foo
     .tm ev \n[.ev]
     .ev
     #tm ev \n[.ev]
     #ev
     .tm ev \n[.ev]
     .ev
     .tm ev \n[.ev]
     .evc foo
     .evc
     .evc 2
     .tm \n(.g \n(.C \n(.x
     .cp
     .tm cp: \n(.g \n(.C \n(.x
     .cp 0
     .tm cp 0: \n(.g \n(.C \n(.x
     .xflag 2
     .tm xflag: \n(.g \n(.C \n(.x
     .cp 1
     .tm cp 1: \n(.g \n(.C \n(.x
     .do tm cp do
     .do xflag 0
     .do tm not do
     .tm xflag 0
     .ev 2
     .tm ev 2
     .ev
     .tm end

     e.tr:
     .de E
     .tm in E
     ..
     .em E
     .tm e

     v1.tr:
     .tm ev
     .do xflag 0
     .ev 3
     .tm not ev

     v2.tr:
     .tm ev
     .ev (0-1)
     .tm not ev

     v3.tr:
     .tm ev
     .do xflag 0
     .ev x
     .tm ev x
     .ev -1
     .tm not ev

     j.tr (its ejectDue TRUE until "job looping"):
     .de M
     .tm in M
     ..
     .M
     .tm after M

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain;

CONST Scenarios = 6;

VAR
  atStart: BOOLEAN;  (* the transparent hook is at a line's start *)
  looping: BOOLEAN;  (* j.tr's ejectDue still TRUE *)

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
  RETURN 0
END RealPage;

(* text: the line from TroffInput.ch to its newline *)
PROCEDURE Text;
VAR i: C.Tchar;
BEGIN
  RoffOut.String("text: ");
  i := I.Getch();
  WHILE C.Cbits(i) # 0AH DO Put(i); i := I.Getch() END;
  RoffOut.Ln;
  I.nlflg := TRUE;
  E.SetNel  (* the line begun anew, as the line builder will *)
END Text;

PROCEDURE Transparent(i: C.Tchar);
BEGIN
  IF atStart THEN RoffOut.String("transparent: "); atStart := FALSE END;
  IF C.Cbits(i) = 0AH THEN RoffOut.Ln; atStart := TRUE ELSE Put(i) END
END Transparent;

PROCEDURE EjectDue(tailCnt: INTEGER): BOOLEAN;
BEGIN
  RETURN looping
END EjectDue;

PROCEDURE Eject;
BEGIN
  RoffOut.String("eject"); RoffOut.Ln
END Eject;

PROCEDURE NoEject;
BEGIN
  looping := FALSE
END NoEject;

(* The requests *)

(* .nb: the env's nb, which the main loop's c2 sets *)
PROCEDURE Nb;
BEGIN
  RoffOut.String("nb "); RoffOut.Int(E.env.nb); RoffOut.Ln
END Nb;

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
    1: COPY("m1.tr", s)
  | 2: COPY("e.tr", s)
  | 3: COPY("v1.tr", s)
  | 4: COPY("v2.tr", s)
  | 5: COPY("v3.tr", s)
  | 6: COPY("j.tr", s)
  END
END File;

(* A child: troff -z over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  T.Set("tm", Tm); Ma.AddRequest("nb", Nb);
  T.text := Text; T.transparent := Transparent; atStart := TRUE;
  IF k = 6 THEN
    looping := TRUE;
    T.ejectDue := EjectDue; T.eject := Eject; T.noEject := NoEject
  END;
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.Init("ps");
  E.env.lss := 12000;  (* devps's 12 points, as the layers above set it *)
  E.env.ll := 468000;  (* devps's 6.5i, as the layers above set it *)
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffDiag.Exit(I.error)
END Child;

(* The parent: each scenario run as a child, in turn *)
PROCEDURE Parent;
VAR k: INTEGER; s: ARRAY 16 OF CHAR; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  Write("m1.tr",
    ".tm m1|.cc #|#tm cc is #|.tm not a request|#cc|.tm cc back|.c2 !|!tm c2 is !|!nb|.nb|.c2|'tm c2 back|.do nop .tm nop|.do nop|.do nop    \{\{.tm nop braces|.nop .tm not nop|.  tm spaces|.%09tm tab|text line one|  text \n(.c|\!transparent \n(.c|.ft B|.sp 3|.do box|.do tm via do|.tm \n(.g \n(.C \n(.x|.do xflag 3|.nop .tm nop at 3|.ev 1|.cc #|#tm ev \n[.ev]|#ev foo|.tm ev \n[.ev]|.ev|#tm ev \n[.ev]|#ev|.tm ev \n[.ev]|.ev|.tm ev \n[.ev]|.evc foo|.evc|.evc 2|.tm \n(.g \n(.C \n(.x|.cp|.tm cp: \n(.g \n(.C \n(.x|.cp 0|.tm cp 0: \n(.g \n(.C \n(.x|.xflag 2|.tm xflag: \n(.g \n(.C \n(.x|.cp 1|.tm cp 1: \n(.g \n(.C \n(.x|.do tm cp do|.do xflag 0|.do tm not do|.tm xflag 0|.ev 2|.tm ev 2|.ev|.tm end|");
  Write("e.tr",
    ".de E|.tm in E|..|.em E|.tm e|");
  Write("v1.tr",
    ".tm ev|.do xflag 0|.ev 3|.tm not ev|");
  Write("v2.tr",
    ".tm ev|.ev (0-1)|.tm not ev|");
  Write("v3.tr",
    ".tm ev|.do xflag 0|.ev x|.tm ev x|.ev -1|.tm not ev|");
  Write("j.tr",
    ".de M|.tm in M|..|.M|.tm after M|");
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
  Remove("m1.tr");
  Remove("e.tr");
  Remove("v1.tr");
  Remove("v2.tr");
  Remove("v3.tr");
  Remove("j.tr");
  RoffOut.Flush
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("troff");
  I.realpage := RealPage;
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffMainTest.

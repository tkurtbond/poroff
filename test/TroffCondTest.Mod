MODULE TroffCondTest;
(* Tests of troff's conditionals, TroffCond: .if, .ie and .el, with
   numbers, !, e and o, t and n, v, string comparisons, conditional
   blocks eaten or read, escaped newlines in a false branch, \n+ not
   stepping there, and the extensions under .do xflag 3: c, d, r, F
   and f, the warnings that d, r and c turn off, a missing delimiter,
   a false block that the input's end ends, and strings of 1279
   characters and more.

   As in TroffMainTest, each scenario is run as a child: run with no
   argument, it writes the documents below and runs itself once for
   each scenario, with the scenario's number as its argument, putting
   on standard output the scenario's file, its text lines, and the
   child's exit status. A child reads its file as troff -z does,
   through TroffMain.Run, with its own .tm (TroffMainTest's). Its
   expected messages, and the statuses, are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-09), troff -z with each
   scenario's file in C.UTF-8. The text lines, on standard output, are
   checked by hand against the C: c1.tr's bare .if 1 gives a blank
   one, and c2.tr's .if !f 0.5 reads " 0.5 .tm not !f" as text, and
   with it begins page 1, which the reference's later messages name.

   Where poroff differs from the reference by the user's choice
   (PLAN.md, Phase 7.4, chunk 2; docs/user/differences.md), the
   expected messages are poroff's, checked by hand:
   - #1b: .if f compares a floating-point expression, as the manual
     says, where the C's is always false: c2.tr's f0.5, !f0.5-0.6, f1
     and f0.3+0.3>0.5 are true, and its !f0.5 and f0.5-0.6 false, as
     they were.
   - #2b: strings have no bound, where the C's stop at 1279
     characters: in l.tr, '~a'~a' is equal, and nothing is said of a
     missing delimiter.
   - #3b: .el pops the .ie's stack, as groff's does, where the C's
     takes what the last .ie left: c2.tr's el of P and el of R.

   The child's fontExists, for F, knows the fonts R, B and 1, which
   the reference's devps has; the fonts themselves are Phase 7.7's,
   and so is c of a special character (\(xx, \[name]), which needs
   the characters' table (TroffEscapes.setch).

   The documents, ~ standing for 1279 a's:

     c1.tr:
     .tm c1
     .if 1 .tm if 1
     .if 0 .tm not if 0
     .if !0 .tm if !0
     .if !1 .tm not if !1
     .if 2-3 .tm not neg
     .if (1+1)*2>3 .tm expr
     .if 1.5 .tm frac
     .if 0.4 .tm 0.4
     .if e .tm e
     .if o .tm o
     .if !e .tm !e
     .if t .tm t
     .if n .tm not n
     .if v .tm not v
     .if !n .tm !n
     .if 'abc'abc' .tm str eq
     .if 'abc'abd' .tm not str ne
     .if 'abc'ab' .tm not short
     .if 'ab'abc' .tm not long
     .if ''' .tm empty
     .if "a"a" .tm quote delim
     .if |x|y| .tm not bar
     .if !'a'a' .tm not !str
     .if !'a'b' .tm !str
     .if 'a'b .tm not missing
     .tm next 1
     .if 'ab .tm not first missing
     .tm next 2
     .if 'a .tm 
     .tm next 3
     .ie 1 .tm ie 1
     .el .tm not el
     .ie 0 .tm not ie 0
     .el .tm el
     .el .tm el again
     .if 1 \{\
     .tm block 1
     .tm block 2
     .\}
     .if 0 \{\
     .tm not block
     .if 1 \{ .tm not nested \}
     .\}
     .tm after
     .if 0 .tm not \
     .tm continued
     .tm after continued
     .ie 0 \{ .tm not
     .tm not \}
     .el \{ .tm el block
     .tm el block 2 \}
     .nr a 5
     .if \na=5 .tm na 5
     .nr x 1 1
     .if 0 \n+x
     .tm x \nx
     .if 1 .tm x \n+x
     .if 1 \{\{ .tm double brace
     .if 0 \\{ .tm not esc esc
     .tm after esc esc
     .if
     .tm after empty if
     .if 1
     .tm after if 1 bare
     .if 0
     .tm after if 0 bare
     .if 1 .if 1 .tm nested
     .if 1 .if 0 .tm not nested 0
     .if 0 \{ .if 1 \{ .tm not \} .tm not \}
     .tm after blocks
     .if 0 \{ a \} .tm not after close
     .tm end

     c2.tr:
     .tm c2
     .do xflag 3
     .if c a .tm c a
     .if c \ .tm not c space
     .if !c a .tm not !c
     .if !c \ .tm !c space
     .if c
     .tm after c bare
     .de M
     ..
     .if d M .tm d M
     .if d N .tm not d N
     .if d longname .tm not d long
     .de longname
     ..
     .if d longname .tm d long
     .if d tm .tm d tm
     .if !d N .tm !d N
     .nr r 1
     .if r r .tm r r
     .if r q .tm not r q
     .if !r q .tm !r q
     .if r M .tm not r M
     .if d r .tm not d r
     .if F R .tm F R
     .if F B .tm F B
     .if !F R .tm not !F R
     .if F 1 .tm F 1
     .if f 0.5 .tm f 0.5
     .if !f 0.5 .tm not !f
     .if !f 0.5-0.6 .tm !f neg
     .if f 0.5-0.6 .tm not f neg
     .if 0.5 .tm not 0.5
     .if d
     .tm after d bare
     .if r
     .tm after r bare
     .if F
     .tm after F bare
     .ie 1 .ie 0 .tm not inner
     .el .tm el of inner
     .el .tm not el again
     .if f0.5 .tm f0.5
     .if !f0.5 .tm !f0.5
     .if f0.5-0.6 .tm not f0.5-0.6
     .if !f0.5-0.6 .tm !f0.5-0.6
     .if f 0.5 .tm f space
     .tm next f
     .if f1 .tm f1
     .tm next f1
     .if f0.3+0.3>0.5 .tm f sum
     .if 0.3+0.3>0.5 .tm not int sum
     .ie 0 .tm not P
     .ie 1 .tm Q
     .el .tm not el of Q
     .el .tm el of P
     .de I
     .ie 1 .tm I true
     .el .tm not I else
     ..
     .ie 0 .tm not R
     .I
     .el .tm el of R
     .if fx .tm not fx
     .tm not next fx
     .warn
     .if d undefined .tm not d warn
     .if r undefined .tm not r warn
     .if \n[undefined] .tm not n undefined
     .if 'a'b .tm not delim
     .tm next
     .if 'a .tm not delim 2
     .tm next 2
     .if d undefinedlongname .tm not d long warn
     .if 0 \{ .tm in
     .tm still in
     .tm end

     l.tr:
     .do xflag 3
     .warn
     .if '~'~' .tm eq
     .tm next
     .if '~b'~' .tm eq b
     .tm next
     .if '~b'~c' .tm eq b c
     .tm next
     .if '~bc'~c' .tm eq bc c
     .tm next
     .if '~a'~a' .tm eq 1280
     .tm next
     .tm end

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, Names := TroffNames, T := TroffMain,
  Cond := TroffCond;

CONST
  Scenarios = 3;
  Max = 16384;  (* a document's bytes *)
  Long = 1279;  (* the a's ~ stands for *)

VAR
  started: BOOLEAN;  (* a text line has begun the first page *)
  buf: ARRAY Max OF CHAR;  (* the document being made *)
  len: INTEGER;

PROCEDURE Begin;
BEGIN
  len := 0
END Begin;

(* Adds a line to the document: %XX a byte, ~ 1279 a's *)
PROCEDURE Add(s: ARRAY OF CHAR);
VAR k, j: INTEGER;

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
    ELSIF s[k] = "~" THEN
      FOR j := 1 TO Long DO buf[len] := "a"; INC(len) END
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
    1: COPY("c1.tr", s)
  | 2: COPY("c2.tr", s)
  | 3: COPY("l.tr", s)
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
  Add(".tm c1");
  Add(".if 1 .tm if 1");
  Add(".if 0 .tm not if 0");
  Add(".if !0 .tm if !0");
  Add(".if !1 .tm not if !1");
  Add(".if 2-3 .tm not neg");
  Add(".if (1+1)*2>3 .tm expr");
  Add(".if 1.5 .tm frac");
  Add(".if 0.4 .tm 0.4");
  Add(".if e .tm e");
  Add(".if o .tm o");
  Add(".if !e .tm !e");
  Add(".if t .tm t");
  Add(".if n .tm not n");
  Add(".if v .tm not v");
  Add(".if !n .tm !n");
  Add(".if 'abc'abc' .tm str eq");
  Add(".if 'abc'abd' .tm not str ne");
  Add(".if 'abc'ab' .tm not short");
  Add(".if 'ab'abc' .tm not long");
  Add(".if ''' .tm empty");
  Add(".if %22a%22a%22 .tm quote delim");
  Add(".if %7Cx%7Cy%7C .tm not bar");
  Add(".if !'a'a' .tm not !str");
  Add(".if !'a'b' .tm !str");
  Add(".if 'a'b .tm not missing");
  Add(".tm next 1");
  Add(".if 'ab .tm not first missing");
  Add(".tm next 2");
  Add(".if 'a .tm ");
  Add(".tm next 3");
  Add(".ie 1 .tm ie 1");
  Add(".el .tm not el");
  Add(".ie 0 .tm not ie 0");
  Add(".el .tm el");
  Add(".el .tm el again");
  Add(".if 1 \{\");
  Add(".tm block 1");
  Add(".tm block 2");
  Add(".\}");
  Add(".if 0 \{\");
  Add(".tm not block");
  Add(".if 1 \{ .tm not nested \}");
  Add(".\}");
  Add(".tm after");
  Add(".if 0 .tm not \");
  Add(".tm continued");
  Add(".tm after continued");
  Add(".ie 0 \{ .tm not");
  Add(".tm not \}");
  Add(".el \{ .tm el block");
  Add(".tm el block 2 \}");
  Add(".nr a 5");
  Add(".if \na=5 .tm na 5");
  Add(".nr x 1 1");
  Add(".if 0 \n+x");
  Add(".tm x \nx");
  Add(".if 1 .tm x \n+x");
  Add(".if 1 \{\{ .tm double brace");
  Add(".if 0 \\{ .tm not esc esc");
  Add(".tm after esc esc");
  Add(".if");
  Add(".tm after empty if");
  Add(".if 1");
  Add(".tm after if 1 bare");
  Add(".if 0");
  Add(".tm after if 0 bare");
  Add(".if 1 .if 1 .tm nested");
  Add(".if 1 .if 0 .tm not nested 0");
  Add(".if 0 \{ .if 1 \{ .tm not \} .tm not \}");
  Add(".tm after blocks");
  Add(".if 0 \{ a \} .tm not after close");
  Add(".tm end");
  Save("c1.tr");
  Begin;
  Add(".tm c2");
  Add(".do xflag 3");
  Add(".if c a .tm c a");
  Add(".if c \ .tm not c space");
  Add(".if !c a .tm not !c");
  Add(".if !c \ .tm !c space");
  Add(".if c");
  Add(".tm after c bare");
  Add(".de M");
  Add("..");
  Add(".if d M .tm d M");
  Add(".if d N .tm not d N");
  Add(".if d longname .tm not d long");
  Add(".de longname");
  Add("..");
  Add(".if d longname .tm d long");
  Add(".if d tm .tm d tm");
  Add(".if !d N .tm !d N");
  Add(".nr r 1");
  Add(".if r r .tm r r");
  Add(".if r q .tm not r q");
  Add(".if !r q .tm !r q");
  Add(".if r M .tm not r M");
  Add(".if d r .tm not d r");
  Add(".if F R .tm F R");
  Add(".if F B .tm F B");
  Add(".if !F R .tm not !F R");
  Add(".if F 1 .tm F 1");
  Add(".if f 0.5 .tm f 0.5");
  Add(".if !f 0.5 .tm not !f");
  Add(".if !f 0.5-0.6 .tm !f neg");
  Add(".if f 0.5-0.6 .tm not f neg");
  Add(".if 0.5 .tm not 0.5");
  Add(".if d");
  Add(".tm after d bare");
  Add(".if r");
  Add(".tm after r bare");
  Add(".if F");
  Add(".tm after F bare");
  Add(".ie 1 .ie 0 .tm not inner");
  Add(".el .tm el of inner");
  Add(".el .tm not el again");
  Add(".if f0.5 .tm f0.5");
  Add(".if !f0.5 .tm !f0.5");
  Add(".if f0.5-0.6 .tm not f0.5-0.6");
  Add(".if !f0.5-0.6 .tm !f0.5-0.6");
  Add(".if f 0.5 .tm f space");
  Add(".tm next f");
  Add(".if f1 .tm f1");
  Add(".tm next f1");
  Add(".if f0.3+0.3>0.5 .tm f sum");
  Add(".if 0.3+0.3>0.5 .tm not int sum");
  Add(".ie 0 .tm not P");
  Add(".ie 1 .tm Q");
  Add(".el .tm not el of Q");
  Add(".el .tm el of P");
  Add(".de I");
  Add(".ie 1 .tm I true");
  Add(".el .tm not I else");
  Add("..");
  Add(".ie 0 .tm not R");
  Add(".I");
  Add(".el .tm el of R");
  Add(".if fx .tm not fx");
  Add(".tm not next fx");
  Add(".warn");
  Add(".if d undefined .tm not d warn");
  Add(".if r undefined .tm not r warn");
  Add(".if \n[undefined] .tm not n undefined");
  Add(".if 'a'b .tm not delim");
  Add(".tm next");
  Add(".if 'a .tm not delim 2");
  Add(".tm next 2");
  Add(".if d undefinedlongname .tm not d long warn");
  Add(".if 0 \{ .tm in");
  Add(".tm still in");
  Add(".tm end");
  Save("c2.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn");
  Add(".if '~'~' .tm eq");
  Add(".tm next");
  Add(".if '~b'~' .tm eq b");
  Add(".tm next");
  Add(".if '~b'~c' .tm eq b c");
  Add(".tm next");
  Add(".if '~bc'~c' .tm eq bc c");
  Add(".tm next");
  Add(".if '~a'~a' .tm eq 1280");
  Add(".tm next");
  Add(".tm end");
  Save("l.tr");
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
END TroffCondTest.

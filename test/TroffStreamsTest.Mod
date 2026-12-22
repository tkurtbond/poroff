MODULE TroffStreamsTest;
(* Tests of troff's messages and streams, TroffStreams: .tm, .tmc and
   .errprint with the escapes .tm writes back and UTF-8; .open, .opena,
   .write, .writec, .writem, .close, with a stream named twice, one
   that isn't there, and a file that can't be opened; .ab with and
   without a message; .sy, with standard error and an exit status;
   .rd from standard input, at the top and in a macro, and with a
   byte that isn't UTF-8; .pm; and a .tm and a .sy longer than their
   buffers.

   As in TroffLoopTest, each scenario is run as a child: run with no
   argument, it writes the documents below and runs itself once for
   each scenario, with the scenario's number as its argument, giving
   it the scenario's standard input (or /dev/null), and putting on
   standard output the scenario's file, the child's exit status, and
   the files s.tr writes. A child reads its file as troff -z does,
   through TroffMain.Run. Its expected messages, the statuses and the
   files written are the reference troff's (191015-2e9b0c6, on Fedora,
   2026-12-09), troff -z with each scenario's file in C.UTF-8, and so
   is what .sy's commands write, apart from the user's choices
   (PLAN.md, Phase 7.4, chunk 4; docs/user/differences.md): .ab exits
   with 1 and a bare one writes nothing (#1b), .rd in a macro goes on
   with the macro (#3b) and decodes its input as a file's is (#4b),
   and .sy and .pso give the shell UTF-8 (#5b). The text lines, which
   troff -z
   doesn't write, are the lines .rd reads and those the long lines
   leave, checked by hand. The C flushes the rest of a .tm or .sy line
   too long for its buffer, as it does after every request, so big.tr
   has none; s.tr's empty one is the newline after the .open whose file
   can't be opened: the C's done, after its message, ends troff in
   tbreak, which the line builder's layer will do (Phase 7.5), and the
   main loop reads on here. .rm is Phase 7.4, chunk 5's.

   The documents (big.tr is .tm, and .sy echo, with Long a's and b's,
   then .tm end):

     t.tr:
     .do xflag 3
     .tm plain
     .tm    leading spaces
     .tm
     .tmc no newline
     .tm |after tmc
     .errprint errprint text
     .tm next
     .errprint
     .tm after bare errprint
     .do xflag 3
     .tm esc \& \{ \} \e \% \c \~ \- \' \` \_ \:
     .tmc
     .tm after bare tmc
     .tm é ü

     s.tr:
     .do xflag 3
     .open s out1.txt
     .write s first line
     .writec s no newline
     .write s |after writec
     .write s    spaces \& \{ é
     .de M
     .tm in M
     .  nr x 1
     line \\n(x \$1
     ..
     .writem s M
     .ds S string
     .writem s S
     .writem s nosuch
     .writem s tm
     .write nosuch text
     .writec s
     .write s
     .writem s
     .write
     .open
     .open t
     .tm opened
     .opena s out1.txt
     .write s second stream s
     .close s
     .write s after close
     .close s
     .write s after second close
     .close s
     .close nosuch
     .opena a out2.txt
     .write a appended
     .close a
     .opena a out2.txt
     .write a appended again
     .open x /nonexistent/dir/f
     .tm after open fail

     ab.tr:
     .tm before
     .ab stop here
     .tm not

     ab2.tr:
     .tm x
     .ab
     .tm not

     y.tr:
     .tm before
     .sy echo from sy >&2; echo to err >&2
     .tm between
     .sy    echo spaces \n(.c \\ done >&2
     .sy
     .tm after bare
     .sy exit 3
     .sy echo AéB >&2
     .do pso echo .tm pso AéB
     .tm end

     r.tr:
     .tm start
     .rd
     .tm after rd
     .rd prompt
     .tm after rd 2
     .de M
     .tm M begins \\$1
     .rd mac
     .tm M after rd
     ..
     .M arg
     .tm after M
     .rd
     .tm end

     its standard input:
     rd text one
     .tm rd request
     
     after blank
     
     .tm in M rd
     

     r2.tr:
     .do xflag 3
     .warn
     .rd
     .tm after
     .tm A\xffabcdefgh
     .tm C\xc3x
     .tm D\xc3\xc3x

     its standard input:
     .tm A\xffabcdefgh
     .tm Béx
     .tm C\xc3x
     .tm D\xc3\xc3x
     

     p.tr:
     .de AA
     one
     two
     ..
     .de BB
     ..
     .ds SS a string
     .als CC AA
     .do xflag 3
     .de longmacro
     x
     ..
     .pm
     .tm --
     .pm t

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain;

CONST
  Scenarios = 9;
  Max = 16384;  (* a document's bytes *)
  Long = 5000;  (* big.tr's lines' a's and b's *)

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

(* Adds a line of n c's, between before and after *)
PROCEDURE Line(before: ARRAY OF CHAR; c: CHAR; n: INTEGER;
  after: ARRAY OF CHAR);
VAR k: INTEGER;
BEGIN
  k := 0; WHILE before[k] # 0X DO buf[len] := before[k]; INC(len); INC(k) END;
  FOR k := 1 TO n DO buf[len] := c; INC(len) END;
  k := 0; WHILE after[k] # 0X DO buf[len] := after[k]; INC(len); INC(k) END;
  buf[len] := 0AX; INC(len)
END Line;

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("t.tr", s)
  | 2: COPY("s.tr", s)
  | 3: COPY("ab.tr", s)
  | 4: COPY("ab2.tr", s)
  | 5: COPY("y.tr", s)
  | 6: COPY("r.tr", s)
  | 7: COPY("r2.tr", s)
  | 8: COPY("p.tr", s)
  | 9: COPY("big.tr", s)
  END
END File;

(* A child: troff -z over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  T.text := Text;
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
  Add(".tm plain");
  Add(".tm    leading spaces");
  Add(".tm");
  Add(".tmc no newline");
  Add(".tm |after tmc");
  Add(".errprint errprint text");
  Add(".tm next");
  Add(".errprint");
  Add(".tm after bare errprint");
  Add(".do xflag 3");
  Add(".tm esc \& \{ \} \e \%25 \c \~ \- \' \` \_ \:");
  Add(".tmc");
  Add(".tm after bare tmc");
  Add(".tm %C3%A9 %C3%BC");
  Save("t.tr");
  Begin;
  Add(".do xflag 3");
  Add(".open s out1.txt");
  Add(".write s first line");
  Add(".writec s no newline");
  Add(".write s |after writec");
  Add(".write s    spaces \& \{ %C3%A9");
  Add(".de M");
  Add(".tm in M");
  Add(".  nr x 1");
  Add("line \\n(x \$1");
  Add("..");
  Add(".writem s M");
  Add(".ds S string");
  Add(".writem s S");
  Add(".writem s nosuch");
  Add(".writem s tm");
  Add(".write nosuch text");
  Add(".writec s");
  Add(".write s");
  Add(".writem s");
  Add(".write");
  Add(".open");
  Add(".open t");
  Add(".tm opened");
  Add(".opena s out1.txt");
  Add(".write s second stream s");
  Add(".close s");
  Add(".write s after close");
  Add(".close s");
  Add(".write s after second close");
  Add(".close s");
  Add(".close nosuch");
  Add(".opena a out2.txt");
  Add(".write a appended");
  Add(".close a");
  Add(".opena a out2.txt");
  Add(".write a appended again");
  Add(".open x /nonexistent/dir/f");
  Add(".tm after open fail");
  Save("s.tr");
  Begin;
  Add(".tm before");
  Add(".ab stop here");
  Add(".tm not");
  Save("ab.tr");
  Begin;
  Add(".tm x");
  Add(".ab");
  Add(".tm not");
  Save("ab2.tr");
  Begin;
  Add(".tm before");
  Add(".sy echo from sy >&2; echo to err >&2");
  Add(".tm between");
  Add(".sy    echo spaces \n(.c \\ done >&2");
  Add(".sy");
  Add(".tm after bare");
  Add(".sy exit 3");
  Add(".sy echo A%C3%A9B >&2");
  Add(".do pso echo .tm pso A%C3%A9B");
  Add(".tm end");
  Save("y.tr");
  Begin;
  Add(".tm start");
  Add(".rd");
  Add(".tm after rd");
  Add(".rd prompt");
  Add(".tm after rd 2");
  Add(".de M");
  Add(".tm M begins \\$1");
  Add(".rd mac");
  Add(".tm M after rd");
  Add("..");
  Add(".M arg");
  Add(".tm after M");
  Add(".rd");
  Add(".tm end");
  Save("r.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn");
  Add(".rd");
  Add(".tm after");
  Add(".tm A%FFabcdefgh");
  Add(".tm C%C3x");
  Add(".tm D%C3%C3x");
  Save("r2.tr");
  Begin;
  Add(".de AA");
  Add("one");
  Add("two");
  Add("..");
  Add(".de BB");
  Add("..");
  Add(".ds SS a string");
  Add(".als CC AA");
  Add(".do xflag 3");
  Add(".de longmacro");
  Add("x");
  Add("..");
  Add(".pm");
  Add(".tm --");
  Add(".pm t");
  Save("p.tr");
  Begin;
  Line(".tm ", "a", Long, ""); Line(".sy echo ", "b", Long, " >&2");
  Add(".tm end");
  Save("big.tr")
END Documents;

(* Scenario k's standard input, into buf; FALSE if it has none *)
PROCEDURE Input(k: INTEGER): BOOLEAN;
BEGIN
  Begin;
  CASE k OF
    6:
      Add("rd text one");
      Add(".tm rd request");
      Add("");
      Add("after blank");
      Add("");
      Add(".tm in M rd");
      Add("");
  | 7:
      Add(".tm A%FFabcdefgh");
      Add(".tm B%C3%A9x");
      Add(".tm C%C3x");
      Add(".tm D%C3%C3x");
      Add("");
  ELSE RETURN FALSE
  END;
  RETURN TRUE
END Input;

(* Puts the file name on standard output, and removes it *)
PROCEDURE Show(name: ARRAY OF CHAR);
VAR fd, n: LONGINT; err: UnixErrors.Error; b: ARRAY 4096 OF CHAR;
BEGIN
  IF UnixFiles.OpenRead(name, {}, fd, err) THEN
    RoffOut.String("-- "); RoffOut.String(name); RoffOut.Ln;
    WHILE UnixFiles.Read(fd, b, 0, LEN(b), n, err) & (n > 0) DO
      RoffOut.Bytes(b, n)
    END;
    UnixFiles.Close(fd);
    Remove(name)
  END
END Show;

(* The parent: each scenario run as a child, in turn *)
PROCEDURE Parent;
VAR k: INTEGER; s: ARRAY 16 OF CHAR; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error; n: LONGINT;
  in, ok: BOOLEAN;
BEGIN
  Documents;
  self := RoffArgs.Get(0);
  FOR k := 1 TO Scenarios DO
    File(k, s);
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    in := Input(k);
    IF in THEN UnixProcesses.SetInput(cmd, UnixProcesses.pipe)
    ELSE UnixProcesses.SetInput(cmd, UnixProcesses.null)
    END;
    RoffOut.String(s); RoffOut.Ln; RoffOut.Flush;
    IF UnixProcesses.Start(cmd, p, err) THEN
      IF in THEN
        ok := UnixFiles.Write(p.in, buf, 0, len, n, err);
        ASSERT(ok & (n = len));
        UnixProcesses.CloseInput(p)
      END;
      IF UnixProcesses.Wait(p, err) THEN
        IF p.exited THEN RoffOut.String("status ")
        ELSE RoffOut.String("signal ")
        END;
        RoffOut.Int(p.status)
      ELSE RoffOut.String(err.text)
      END
    ELSE RoffOut.String(err.text)
    END;
    RoffOut.Ln;
    Show("out1.txt"); Show("out2.txt")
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
END TroffStreamsTest.

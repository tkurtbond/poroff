MODULE TroffTerminalTest;
(* Tests of nroff's terminal device, TroffTerminal (n6.c and n10.c
   under NROFF), through its tables in the build tree: \w of letters,
   names (\(, \[, \C, \N, \[uXXXX], \[charNNN], UTF-8 text), motions
   and changes of size and font within it; \u, \d, \r, \/, \,, \| and
   \^ in a width; .ft by name, by position, BI, P and a font not
   there; \f in its forms; .fp; .bd; .vs; .ps and .ss, which set
   nothing a terminal shows; the registers of sizes and fonts (.s,
   .ps, .sr, .psr, .f, .b, .w, .ss, .sss, .v, .H, .V); and the missing
   glyph warnings. The one document is read on three terminals: 37,
   locale (utf8, in a UTF-8 locale, where a character from the table
   of names is as wide as its Unicode width) and lp.

   As in TroffWidthTest, each scenario is run as a child, which reads
   the file as nroff -z does, through TroffMain.Run. Its expected
   messages and statuses are the reference nroff's (191015-2e9b0c6, on
   atla, 2026-12-12), nroff -z -T37, -Tlocale and -Tlp with the file in
   C.UTF-8, the program's name in its messages "nroff".

   b.tr, read on 37, has the user's choices (docs/user/differences.md;
   PLAN.md, Phase 9.1, chunk 3), its expected messages poroff's,
   checked by hand. \[] is a missing glyph and reads nothing, so the
   width is a's and b's (#1b); the reference reads b' as its name, and
   then the line's newline, which takes the .tm after it. \[em and \[x
   with no ] before the blank warn of it (#2b). \w starts sb at 0, so
   the second \w's is 0, not the first's -40 (#3b). #4b, a non-ASCII
   character's font, shows only in the output (chunk 4). \N with a
   negative code is an error and sets nothing (#5b), so the width is
   x's and y's; the reference's \N'-5' is # on 37, a cell more.

   a.tr's \w'\[u00E9]' and \w'\[char233]' (i and j, the ninth and
   tenth widths on its "w" lines) are a cell, 24, not the reference's
   0: the reference reads \[uXXXX] and \[charNNN] only under .nr .g 1,
   poroff always, as groff does (the user's choice #2b, PLAN.md,
   Phase 9.1, chunk 5).

   c.tr, read on 37 and locale, has .char under xflag 3 (n1.c's
   casechar under NROFF): \[foo], a name the table hasn't, is made by
   addch, and \[em] is the table's own, through the device's CharCode.
   In a request's \w, nroff's setwd leaves noschr as it is, so no
   .char's text is set there: each width is the character's own, a
   cell for a name addch made (0 on locale, where a code past the
   table's names takes wcwidth's width), as the reference nroff's
   are; its messages are the reference's.

   The documents, a.tr:

     .do xflag 3
     .nr a \w'a'
     .nr b \w'abc'
     .nr c \w'\(hy'
     .nr d \w'\[em]'
     .nr e \w'\C'em''
     .nr f \w'\N'65''
     .nr g \w'\0'
     .nr h \w'\h'1i''
     .nr i \w'\[u00E9]'
     .nr j \w'\[char233]'
     .nr k \w'é'
     .nr l \w'\s+2x\fBy\fP'
     .nr m \w'\(bu\(co\(rg'
     .tm w \na \nb \nc \nd \ne \nf \ng \nh \ni \nj \nk \nl \nm
     .tm s=\n(.s ps=\n[.ps] f=\n(.f b=\n(.b w=\n(.w ss=\n[.ss] sss=\n[.sss] v=\n(.v H=\n(.H V=\n(.V
     .ft B
     .tm f=\n(.f
     .ft 3
     .tm f=\n(.f
     .ft I
     .tm f=\n(.f
     .ft BI
     .tm f=\n(.f
     .ft P
     .tm f=\n(.f
     .ft X
     .tm f=\n(.f
     .warn +char +font
     .ft X
     .nr n \w'\[nosuch]'
     .nr n \w'\C'nosuch''
     .vs 2v
     .tm v=\n(.v
     .ps 20
     .tm s=\n(.s
     .ss 30
     .tm ss=\n[.ss]
     .fp 6 Q
     .ft Q
     .tm f=\n(.f
     .bd 3 4
     .bd S 3 4
     .ft B
     .tm b=\n(.b
     .bd 3
     .tm b=\n(.b
     .ft R
     .nr a \w'\fBx\f2y\f(BIz\f[R]w\fP'
     .tm fw=\na f=\n(.f
     .ps +2
     .vs
     .tm s=\n(.s v=\n(.v sr=\n[.sr] psr=\n[.psr]
     .nr a \w'\u\d\r\/\,\|\^'
     .tm u=\na

     b.tr:
     .do xflag 3
     .warn +char +delim
     .nr a \w'a\[]b'
     .tm empty=\na
     .nr a \w'\[em d'
     .tm em=\na
     .nr a \w'\[x d'
     .tm x=\na
     .nr a \w'\v'1v'x'
     .tm sb=\n[sb] st=\n[st]
     .nr a \w'x'
     .tm sb=\n[sb] st=\n[st]

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, I := TroffInput, E := TroffEnv,
  T := TroffMain, N := TroffNum, R := TroffRegs,
  Terminal := TroffTerminal, CR := TroffCharReqs;

CONST
  Scenarios = 6;
  Max = 4096;  (* a document's bytes *)
  Tables = "../lib/poroff/doctools/nterm/tab.";  (* from build/test *)

VAR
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

(* The scenario k's terminal *)
PROCEDURE Name(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1, 4, 5: COPY("37", s)
  | 2, 6: COPY("locale", s)
  | 3: COPY("lp", s)
  END
END Name;

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  IF k = 4 THEN COPY("b.tr", s)
  ELSIF k >= 5 THEN COPY("c.tr", s)
  ELSE COPY("a.tr", s)
  END
END File;

(* .v, .H and .V, as TroffLine and TroffDevice give them, whose Inits
   do more than this test wants *)
PROCEDURE RegV(VAR v: R.Value); BEGIN v.i := E.env.lss END RegV;
PROCEDURE RegHor(VAR v: R.Value); BEGIN v.i := N.hor END RegHor;
PROCEDURE RegVert(VAR v: R.Value); BEGIN v.i := N.vert END RegVert;

(* A child: nroff -z -T over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name, file: ARRAY 16 OF CHAR; status: INTEGER;
BEGIN
  Name(k, name); File(k, file);
  I.AddFile(file);
  I.Init(name);
  status := Terminal.Init(Tables, name, TRUE, TRUE, FALSE);
  IF status # 0 THEN RoffDiag.Exit(status) END;
  CR.Init;
  R.Enter(".v", RegV); R.Enter(".H", RegHor); R.Enter(".V", RegVert);
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The document *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".nr a \w'a'");
  Add(".nr b \w'abc'");
  Add(".nr c \w'\(hy'");
  Add(".nr d \w'\[em]'");
  Add(".nr e \w'\C'em''");
  Add(".nr f \w'\N'65''");
  Add(".nr g \w'\0'");
  Add(".nr h \w'\h'1i''");
  Add(".nr i \w'\[u00E9]'");
  Add(".nr j \w'\[char233]'");
  Add(".nr k \w'%C3%A9'");
  Add(".nr l \w'\s+2x\fBy\fP'");
  Add(".nr m \w'\(bu\(co\(rg'");
  Add(".tm w \na \nb \nc \nd \ne \nf \ng \nh \ni \nj \nk \nl \nm");
  Add(".tm s=\n(.s ps=\n[.ps] f=\n(.f b=\n(.b w=\n(.w ss=\n[.ss] sss=\n[.sss] v=\n(.v H=\n(.H V=\n(.V");
  Add(".ft B");
  Add(".tm f=\n(.f");
  Add(".ft 3");
  Add(".tm f=\n(.f");
  Add(".ft I");
  Add(".tm f=\n(.f");
  Add(".ft BI");
  Add(".tm f=\n(.f");
  Add(".ft P");
  Add(".tm f=\n(.f");
  Add(".ft X");
  Add(".tm f=\n(.f");
  Add(".warn +char +font");
  Add(".ft X");
  Add(".nr n \w'\[nosuch]'");
  Add(".nr n \w'\C'nosuch''");
  Add(".vs 2v");
  Add(".tm v=\n(.v");
  Add(".ps 20");
  Add(".tm s=\n(.s");
  Add(".ss 30");
  Add(".tm ss=\n[.ss]");
  Add(".fp 6 Q");
  Add(".ft Q");
  Add(".tm f=\n(.f");
  Add(".bd 3 4");
  Add(".bd S 3 4");
  Add(".ft B");
  Add(".tm b=\n(.b");
  Add(".bd 3");
  Add(".tm b=\n(.b");
  Add(".ft R");
  Add(".nr a \w'\fBx\f2y\f(BIz\f[R]w\fP'");
  Add(".tm fw=\na f=\n(.f");
  Add(".ps +2");
  Add(".vs");
  Add(".tm s=\n(.s v=\n(.v sr=\n[.sr] psr=\n[.psr]");
  Add(".nr a \w'\u\d\r\/\,\|\^'");
  Add(".tm u=\na");
  Save("a.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char +delim");
  Add(".nr a \w'a\[]b'");
  Add(".tm empty=\na");
  Add(".nr a \w'\[em d'");
  Add(".tm em=\na");
  Add(".nr a \w'\[x d'");
  Add(".tm x=\na");
  Add(".nr a \w'\v'1v'x'");
  Add(".tm sb=\n[sb] st=\n[st]");
  Add(".nr a \w'x'");
  Add(".tm sb=\n[sb] st=\n[st]");
  Add(".nr a \w'x\N'-5'y'");
  Add(".tm neg=\na");
  Save("b.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +char");
  Add(".char \[foo] abc");
  Add(".char \[em] XYZ");
  Add(".char a ZZ");
  Add(".char \[bar] \[foo]\[foo]");
  Add(".nr a \w'\[foo]'");
  Add(".nr b \w'\[em]'");
  Add(".nr c \w'a'");
  Add(".nr d \w'\[bar]'");
  Add(".nr e \w'\[baz]'");
  Add(".tm foo=\na em=\nb a=\nc bar=\nd baz=\ne");
  Add(".rchar \[foo]");
  Add(".nr a \w'\[foo]'");
  Add(".tm foo=\na");
  Save("c.tr")
END Documents;

(* The parent: each scenario run as a child, in turn *)
PROCEDURE Parent;
VAR k: INTEGER; s, file: ARRAY 16 OF CHAR; num: ARRAY 4 OF CHAR;
  self: RoffStrings.String; cmd: UnixProcesses.Command;
  p: UnixProcesses.Process; err: UnixErrors.Error;
BEGIN
  Documents;
  self := RoffArgs.Get(0);
  FOR k := 1 TO Scenarios DO
    Name(k, s); File(k, file);
    num[0] := CHR(ORD("0") + k DIV 10); num[1] := CHR(ORD("0") + k MOD 10);
    num[2] := 0X;
    cmd := UnixProcesses.NewCommand(self^); UnixProcesses.Add(cmd, num);
    UnixProcesses.SetInput(cmd, UnixProcesses.null);
    RoffOut.String(file); RoffOut.String(" "); RoffOut.String(s);
    RoffOut.Ln; RoffOut.Flush;
    IF UnixProcesses.Start(cmd, p, err) THEN
      IF UnixProcesses.Wait(p, err) THEN
        IF p.exited THEN RoffOut.String("status ")
        ELSE RoffOut.String("signal ")
        END;
        RoffOut.Int(p.status)
      ELSE RoffOut.String(err.text)
      END
    ELSE RoffOut.String(err.text)
    END;
    RoffOut.Ln
  END;
  Remove("a.tr"); Remove("b.tr"); Remove("c.tr");
  RoffOut.Flush
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("nroff");
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffTerminalTest.

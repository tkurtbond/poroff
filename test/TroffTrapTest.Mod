MODULE TroffTrapTest;
(* Tests of troff's page traps: TroffPage's .wh, .ch and .vpt, and
   TroffLine's newline, findt, findn and findn1 with them. Traps at the
   page's top and from its foot, sprung by text, by .sp and by .bp; .ch
   moving one past the place on the page, and removing one; .wh moving a
   trap's macro and removing it, at a place not a number, and of a macro
   not defined; more traps than there is room for; .ch of a macro with
   no trap; .vpt off over a page's end, and on again; and .hy 2, which
   hyphenates no line before a trap.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-10), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's.

   Their words avoid the ligatures (fi, fl, ff), which are Phase 7.7's.
   "%22" is a double quote, "%25" a percent sign:
     t.tr:
     .do xflag 3
     .nh
     .pl 3i
     .ll 2i
     .de hd
     .tm hd at \\n(nl on \\n%25
     'sp 0.5i
     ..
     .de fo
     .tm fo at \\n(nl
     'bp
     ..
     .de mid
     .tm mid at \\n(nl
     ..
     .wh 0 hd
     .wh -0.5i fo
     .nr n 0 1
     .while \n+n<20 \{\
     line \nn of the text
     .\}
     .ch fo -1i
     .tm t=\n(.t nl=\n(nl
     .while \n+n<40 \{\
     line \nn of the text
     .\}
     .br
     .ch fo
     .tm removed t=\n(.t nl=\n(nl
     .wh -0.5i fo
     .wh 1i mid
     .wh 1.5i mid
     .tm t=\n(.t nl=\n(nl
     .while \n+n<60 \{\
     line \nn of the text
     .\}
     .wh 1i
     .wh 1.5i
     .br
     .tm t=\n(.t nl=\n(nl
     .ch nosuch 2i
     .wh x hd
     .tm vpt=\n[.vpt]
     .vpt 0
     .tm vpt=\n[.vpt]
     .while \n+n<80 \{\
     line \nn of the text
     .\}
     .br
     .tm nl=\n(nl %25=\n%25
     .vpt 1
     .wh 2i nomacro
     .sp 1i
     .tm nl=\n(nl
     .vpt
     .tm vpt=\n[.vpt]
     .wh 0 hd
     .wh 0
     .tm t=\n(.t
     .wh 0 hd
     .nr i 0 1
     .while \n+i<=21 .wh \niu x
     .tm t=\n(.t
     .ch hd 0.1i
     .ch x
     .tm t=\n(.t
     .bp
     .tm nl=\n(nl %25=\n%25
     end
     h.tr:
     .do xflag 3
     .pl 1.5i
     .ll 1.2i
     .hy 2
     .wh 0 hd
     .de hd
     'sp 0.2i
     ..
     .wh -0.2i fo
     .de fo
     'bp
     ..
     Remarkably unreasonably extraordinary typesetting considerations
     characteristically demonstrate unquestionably complicated
     hyphenation, unquestionably remarkable, as uncharacteristically
     representational interpretations demonstrate.
     .br
     .hy 1
     .bp
     Remarkably unreasonably extraordinary typesetting considerations
     characteristically demonstrate unquestionably complicated
     hyphenation, unquestionably remarkable, as uncharacteristically
     representational interpretations demonstrate.
     .br

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs;

CONST
  Scenarios = 2;
  Max = 8192;  (* a document's bytes *)
  FontDir = "../lib/poroff/doctools/font";  (* from build/test *)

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

(* Adds s with no newline after it *)
PROCEDURE Add0(s: ARRAY OF CHAR);
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE s[k] # 0X DO buf[len] := s[k]; INC(len); INC(k) END
END Add0;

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

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("t.tr", s)
  | 2: COPY("h.tr", s)
  END
END File;

(* A child: troff over scenario k's file *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  I.Init("ps");
  TroffTypeset.Init;
  IF ~W.Init(RoffStrings.New(FontDir), "ps") THEN RoffDiag.Exit(1) END;
  O.Init; Dt.Init; L.Init; Fi.Init; Tb.Init; Hy.Init; Pg.Init; G.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents, written to the working directory *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".pl 3i");
  Add(".ll 2i");
  Add(".de hd");
  Add(".tm hd at \\n(nl on \\n%25");
  Add("'sp 0.5i");
  Add("..");
  Add(".de fo");
  Add(".tm fo at \\n(nl");
  Add("'bp");
  Add("..");
  Add(".de mid");
  Add(".tm mid at \\n(nl");
  Add("..");
  Add(".wh 0 hd");
  Add(".wh -0.5i fo");
  Add(".nr n 0 1");
  Add(".while \n+n<20 \{\");
  Add("line \nn of the text");
  Add(".\}");
  Add(".ch fo -1i");
  Add(".tm t=\n(.t nl=\n(nl");
  Add(".while \n+n<40 \{\");
  Add("line \nn of the text");
  Add(".\}");
  Add(".br");
  Add(".ch fo");
  Add(".tm removed t=\n(.t nl=\n(nl");
  Add(".wh -0.5i fo");
  Add(".wh 1i mid");
  Add(".wh 1.5i mid");
  Add(".tm t=\n(.t nl=\n(nl");
  Add(".while \n+n<60 \{\");
  Add("line \nn of the text");
  Add(".\}");
  Add(".wh 1i");
  Add(".wh 1.5i");
  Add(".br");
  Add(".tm t=\n(.t nl=\n(nl");
  Add(".ch nosuch 2i");
  Add(".wh x hd");
  Add(".tm vpt=\n[.vpt]");
  Add(".vpt 0");
  Add(".tm vpt=\n[.vpt]");
  Add(".while \n+n<80 \{\");
  Add("line \nn of the text");
  Add(".\}");
  Add(".br");
  Add(".tm nl=\n(nl %25=\n%25");
  Add(".vpt 1");
  Add(".wh 2i nomacro");
  Add(".sp 1i");
  Add(".tm nl=\n(nl");
  Add(".vpt");
  Add(".tm vpt=\n[.vpt]");
  Add(".wh 0 hd");
  Add(".wh 0");
  Add(".tm t=\n(.t");
  Add(".wh 0 hd");
  Add(".nr i 0 1");
  Add(".while \n+i<=21 .wh \niu x");
  Add(".tm t=\n(.t");
  Add(".ch hd 0.1i");
  Add(".ch x");
  Add(".tm t=\n(.t");
  Add(".bp");
  Add(".tm nl=\n(nl %25=\n%25");
  Add("end");
  Save("t.tr");
  Begin;
  Add(".do xflag 3");
  Add(".pl 1.5i");
  Add(".ll 1.2i");
  Add(".hy 2");
  Add(".wh 0 hd");
  Add(".de hd");
  Add("'sp 0.2i");
  Add("..");
  Add(".wh -0.2i fo");
  Add(".de fo");
  Add("'bp");
  Add("..");
  Add("Remarkably unreasonably extraordinary typesetting considerations");
  Add("characteristically demonstrate unquestionably complicated");
  Add("hyphenation, unquestionably remarkable, as uncharacteristically");
  Add("representational interpretations demonstrate.");
  Add(".br");
  Add(".hy 1");
  Add(".bp");
  Add("Remarkably unreasonably extraordinary typesetting considerations");
  Add("characteristically demonstrate unquestionably complicated");
  Add("hyphenation, unquestionably remarkable, as uncharacteristically");
  Add("representational interpretations demonstrate.");
  Add(".br");
  Save("h.tr");
END Documents;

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
    UnixProcesses.SetInput(cmd, UnixProcesses.null);
    RoffOut.String(s); RoffOut.Ln; RoffOut.Flush;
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
  FOR k := 1 TO Scenarios DO File(k, s); Remove(s) END;
  RoffOut.Flush
END Parent;

VAR arg: RoffStrings.String;

BEGIN
  RoffDiag.SetName("troff");
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffTrapTest.

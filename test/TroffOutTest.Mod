MODULE TroffOutTest;
(* Tests of troff's output and its lines without filling, TroffOut and
   TroffLine: the ditroff header, pages and trailer (ptinit, newpage,
   pttrailer), characters and motions (pchar, pchar1, ptout), newline
   with no traps, and no-fill text with .br, .sp (with negative and
   absolute distances), .ls, .fl, .nf and .fi, \! (transparent text),
   \x (extra line space), \c (before a word with no ligature: ligatures are Phase 7.7's),
   font and size changes, .ls out of its bounds, a document with no
   text, and the registers of the page and the line (.v .p .t .o .l .i .n .d .h .u .L .P .vpt
   .pn .int .ns .a nl).

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-09), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's.

   The documents (b.tr is .nf and the 70 lines "line 1" to "line 70",
   past the page's foot, where with no traps nothing ends the page until
   a line's baseline is past it):

     a.tr:
     .do xflag 3
     .nf
     Hello world
       leading spaces
     .tm v=\n(.v p=\n(.p t=\n(.t o=\n(.o l=\n(.l i=\n(.i n=\n(.n d=\n(.d h=\n(.h u=\n(.u L=\n(.L P=\n(.P vpt=\n[.vpt] pn=\n[.pn] int=\n[.int] ns=\n[.ns] a=\n(.a nl=\n(nl
     .sp
     after sp
     .sp 2
     .sp -1v
     up
     .sp -10i
     top
     .ls 2
     double
     spaced
     .ls
     single
     .ft B
     bold \s12big\s0 text
     \!transparent line
     .fl
     AV To Wa kerned
     x\x'-6p'y
     a\x'6p'b
     .sp |3i
     at 3i
     .br
     .tm end d=\n(.d n=\n(.n h=\n(.h a=\n(.a t=\n(.t
     last

     c.tr:
     .do xflag 3
     .nf
     one
     .fi
     .tm u=\n(.u
     .nf
     .ls 3
     two
     three
     .tm int=\n[.int]
     four\c
     .tm int=\n[.int]
     seven

     d.tr:
     .nf
     one
     .sp 2i
     .fl
     .ls 2
     two

     e.tr (%C3%A9 the two bytes of e acute in UTF-8, only in \!'s
     text: in a text line it is un2tr's, TroffGlyphsTest's):
     .nf
     cafe
     \!caf%C3%A9 \(em x
     \!a\%25b\&c\e
     .ls 0
     zero
     .ls 11
     eleven
     .ls -1
     neg
     .sp 0
     .sp 1u
     end

     f.tr:
     .tm empty

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, G := TroffGlyphs;

CONST
  Scenarios = 6;
  Max = 4096;  (* a document's bytes *)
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
    1: COPY("a.tr", s)
  | 2: COPY("b.tr", s)
  | 3: COPY("c.tr", s)
  | 4: COPY("d.tr", s)
  | 5: COPY("e.tr", s)
  | 6: COPY("f.tr", s)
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
  O.Init; Dt.Init; L.Init; G.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents *)
PROCEDURE Documents;
VAR k: INTEGER; line: ARRAY 16 OF CHAR;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".nf");
  Add("Hello world");
  Add("  leading spaces");
  Add(".tm v=\n(.v p=\n(.p t=\n(.t o=\n(.o l=\n(.l i=\n(.i n=\n(.n d=\n(.d h=\n(.h u=\n(.u L=\n(.L P=\n(.P vpt=\n[.vpt] pn=\n[.pn] int=\n[.int] ns=\n[.ns] a=\n(.a nl=\n(nl");
  Add(".sp");
  Add("after sp");
  Add(".sp 2");
  Add(".sp -1v");
  Add("up");
  Add(".sp -10i");
  Add("top");
  Add(".ls 2");
  Add("double");
  Add("spaced");
  Add(".ls");
  Add("single");
  Add(".ft B");
  Add("bold \s12big\s0 text");
  Add("\!transparent line");
  Add(".fl");
  Add("AV To Wa kerned");
  Add("x\x'-6p'y");
  Add("a\x'6p'b");
  Add(".sp |3i");
  Add("at 3i");
  Add(".br");
  Add(".tm end d=\n(.d n=\n(.n h=\n(.h a=\n(.a t=\n(.t");
  Add("last");
  Save("a.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nf");
  Add("one");
  Add(".fi");
  Add(".tm u=\n(.u");
  Add(".nf");
  Add(".ls 3");
  Add("two");
  Add("three");
  Add(".tm int=\n[.int]");
  Add("four\c");
  Add(".tm int=\n[.int]");
  Add("seven");
  Save("c.tr");
  Begin;
  Add(".nf");
  Add("one");
  Add(".sp 2i");
  Add(".fl");
  Add(".ls 2");
  Add("two");
  Save("d.tr");
  Begin;
  Add(".nf");
  Add("cafe");
  Add("\!caf%C3%A9 \(em x");
  Add("\!a\%25b\&c\e");
  Add(".ls 0");
  Add("zero");
  Add(".ls 11");
  Add("eleven");
  Add(".ls -1");
  Add("neg");
  Add(".sp 0");
  Add(".sp 1u");
  Add("end");
  Save("e.tr");
  Begin;
  Add(".tm empty");
  Save("f.tr");
  Begin;
  Add(".nf");
  FOR k := 1 TO 70 DO
    line := "line 00";
    IF k < 10 THEN line[5] := CHR(ORD("0") + k); line[6] := 0X
    ELSE line[5] := CHR(ORD("0") + k DIV 10); line[6] := CHR(ORD("0") + k MOD 10)
    END;
    Add(line)
  END;
  Save("b.tr")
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
END TroffOutTest.

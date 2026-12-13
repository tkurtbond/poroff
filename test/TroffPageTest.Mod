MODULE TroffPageTest;
(* Tests of troff's page requests: TroffPage's .pl, .pn, .bp, .ne, .sv,
   .os, .mk, .rt, .ns and .rs, TroffOut's .po and TroffWidth's .vs. .po
   absolute, relative, alone and negative; .vs in points, alone, at 0,
   negative and not a number; .bp with a number, none, one not a number
   and a negative one, after .ns and after .rs; .pn set, negative and
   not a number; .pl shorter than the place on the page, and 0; .ne
   within the page and past it, and alone; .sv that fits and that does
   not, then .os on a new page; .mk alone and into a register, .rt to
   it, to a place, past the place, and with a line pending; .sp after
   .ns and after .rs; .sv negative and not a number.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-10), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's.

   Their words avoid the ligatures (fi, fl, ff), which are Phase 7.7's.
   "%22" is a double quote, "%25" a percent sign:
     p.tr:
     .do xflag 3
     .nh
     .pl 3i
     .po 0.5i
     .vs 14
     .tm vs=\n(.v pl=\n(.p o=\n(.o
     one
     .br
     .po +0.25i
     two
     .br
     .po
     .tm o=\n(.o
     three
     .br
     .po -1i
     .tm o=\n(.o
     .po 1i
     .vs
     .tm vs=\n(.v
     .vs 0
     .tm vs=\n(.v
     .vs -2
     .tm vs=\n(.v
     .vs x
     .tm vs=\n(.v
     .vs 12
     .bp
     .tm nl=\n(nl %25=\n%25 pn=\n[.pn]
     page two
     .pn 7
     .tm pn=\n[.pn]
     .bp
     .tm %25=\n%25
     seven
     .bp 3
     .tm %25=\n%25
     three
     .bp x
     .tm %25=\n%25
     .pn -2
     .tm pn=\n[.pn]
     .pn x
     .bp -4
     .tm %25=\n%25
     .pl 1i
     .tm nl=\n(nl t=\n(.t
     .sp 2i
     .tm nl=\n(nl t=\n(.t
     .pl 0
     .tm pl=\n(.p
     .pl 4i
     .ns
     .bp
     .tm ns bp %25=\n%25
     .rs
     .bp
     .tm rs bp %25=\n%25
     last
     s.tr:
     .do xflag 3
     .pl 2i
     .vs 12
     line one
     .br
     .ne 1i
     .tm nl=\n(nl
     .ne 2i
     .tm after ne nl=\n(nl %25=\n%25
     .ne
     .tm ne nl=\n(nl
     .sv 0.5i
     .tm sv nl=\n(nl
     .sv 5i
     .tm sv big nl=\n(nl
     .bp
     .tm nl=\n(nl %25=\n%25
     .os
     .tm os nl=\n(nl
     .mk
     .tm mk nl=\n(nl
     a
     .br
     b
     .br
     .rt
     .tm rt nl=\n(nl
     c
     .br
     .mk r
     .tm r=\nr
     d
     .br
     .rt \nru
     .tm rt nl=\n(nl
     .rt 5i
     .tm rt nl=\n(nl
     e
     .rt
     .tm rt pending nl=\n(nl
     f
     .br
     .ns
     .sp 1
     .tm ns sp nl=\n(nl ns=\n[.ns]
     .rs
     .sp 1
     .tm rs sp nl=\n(nl ns=\n[.ns]
     .sv -1
     .sv x
     .tm sv nl=\n(nl
     end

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
    1: COPY("p.tr", s)
  | 2: COPY("s.tr", s)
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
  Add(".po 0.5i");
  Add(".vs 14");
  Add(".tm vs=\n(.v pl=\n(.p o=\n(.o");
  Add("one");
  Add(".br");
  Add(".po +0.25i");
  Add("two");
  Add(".br");
  Add(".po");
  Add(".tm o=\n(.o");
  Add("three");
  Add(".br");
  Add(".po -1i");
  Add(".tm o=\n(.o");
  Add(".po 1i");
  Add(".vs");
  Add(".tm vs=\n(.v");
  Add(".vs 0");
  Add(".tm vs=\n(.v");
  Add(".vs -2");
  Add(".tm vs=\n(.v");
  Add(".vs x");
  Add(".tm vs=\n(.v");
  Add(".vs 12");
  Add(".bp");
  Add(".tm nl=\n(nl %25=\n%25 pn=\n[.pn]");
  Add("page two");
  Add(".pn 7");
  Add(".tm pn=\n[.pn]");
  Add(".bp");
  Add(".tm %25=\n%25");
  Add("seven");
  Add(".bp 3");
  Add(".tm %25=\n%25");
  Add("three");
  Add(".bp x");
  Add(".tm %25=\n%25");
  Add(".pn -2");
  Add(".tm pn=\n[.pn]");
  Add(".pn x");
  Add(".bp -4");
  Add(".tm %25=\n%25");
  Add(".pl 1i");
  Add(".tm nl=\n(nl t=\n(.t");
  Add(".sp 2i");
  Add(".tm nl=\n(nl t=\n(.t");
  Add(".pl 0");
  Add(".tm pl=\n(.p");
  Add(".pl 4i");
  Add(".ns");
  Add(".bp");
  Add(".tm ns bp %25=\n%25");
  Add(".rs");
  Add(".bp");
  Add(".tm rs bp %25=\n%25");
  Add("last");
  Save("p.tr");
  Begin;
  Add(".do xflag 3");
  Add(".pl 2i");
  Add(".vs 12");
  Add("line one");
  Add(".br");
  Add(".ne 1i");
  Add(".tm nl=\n(nl");
  Add(".ne 2i");
  Add(".tm after ne nl=\n(nl %25=\n%25");
  Add(".ne");
  Add(".tm ne nl=\n(nl");
  Add(".sv 0.5i");
  Add(".tm sv nl=\n(nl");
  Add(".sv 5i");
  Add(".tm sv big nl=\n(nl");
  Add(".bp");
  Add(".tm nl=\n(nl %25=\n%25");
  Add(".os");
  Add(".tm os nl=\n(nl");
  Add(".mk");
  Add(".tm mk nl=\n(nl");
  Add("a");
  Add(".br");
  Add("b");
  Add(".br");
  Add(".rt");
  Add(".tm rt nl=\n(nl");
  Add("c");
  Add(".br");
  Add(".mk r");
  Add(".tm r=\nr");
  Add("d");
  Add(".br");
  Add(".rt \nru");
  Add(".tm rt nl=\n(nl");
  Add(".rt 5i");
  Add(".tm rt nl=\n(nl");
  Add("e");
  Add(".rt");
  Add(".tm rt pending nl=\n(nl");
  Add("f");
  Add(".br");
  Add(".ns");
  Add(".sp 1");
  Add(".tm ns sp nl=\n(nl ns=\n[.ns]");
  Add(".rs");
  Add(".sp 1");
  Add(".tm rs sp nl=\n(nl ns=\n[.ns]");
  Add(".sv -1");
  Add(".sv x");
  Add(".tm sv nl=\n(nl");
  Add("end");
  Save("s.tr");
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
END TroffPageTest.

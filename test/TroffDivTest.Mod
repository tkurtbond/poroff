MODULE TroffDivTest;
(* Tests of TroffPage's diversions (.di, .da, .box, .boxa, .dt, .dwh,
   .dch, .z, dn, dl, .dilev) and of the output into them (TroffOut's
   pchar1, TroffLine's newline): troff's ditroff, its messages and its
   exit status, compared byte for byte with the reference troff's.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-10), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's.

   Their words avoid the ligatures (fi, fl, ff), which are Phase 7.7's.
   "%22" is a double quote, "%25" a percent sign:
     d.tr:
     .pl 4i
     .ll 2.5i
     .nh
     .tm z=[\n(.z] d=\n(.d
     .di AA
     Some words for the diversion, set in
     \fBbold\fP and at \s+2size\s0 too.
     .tm in z=[\n(.z] d=\n(.d h=\n(.h dilev=\n[.dilev]
     .sp 0.3i
     A line with extra\x'6p' space after it.
     .br
     .di
     .tm out dn=\n(dn dl=\n(dl z=[\n(.z] d=\n(.d
     .da AA
     More appended words.
     .br
     .da
     .tm da dn=\n(dn dl=\n(dl
     Text before.
     .br
     .AA
     Text after.
     .br
     .di BB
     Outer words.
     .br
     .di CC
     Inner words, \n(.z.
     .br
     .tm inner dilev=\n[.dilev] z=\n(.z
     .di
     .tm back z=\n(.z dn=\n(dn
     Outer again.
     .br
     .di
     .tm outer dn=\n(dn dl=\n(dl
     .BB
     .CC
     .warn 256
     .di
     .warn 0
     .di
     .tm end
     dt.tr:
     .do xflag 3
     .pl 4i
     .ll 2i
     .nh
     .de TT
     .tm dt trap at dn=\\n(dn d=\\n(.d z=\\n(.z
     ..
     .de WW
     .tm dwh trap at d=\\n(.d
     ..
     .di XX
     .dt 0.5i TT
     .dwh 0.3i WW
     .tm t=\n(.t
     .nr n 0 1
     .while \n+n<8 \{\
     line \nn of the text
     .br
     .\}
     .dch WW 1i
     .while \n+n<14 \{\
     line \nn of the text
     .br
     .\}
     .mk M
     .sp 0.2i
     marked
     .br
     .rt
     back
     .br
     .rt \nMu
     again
     .br
     .ne 3i
     needed
     .br
     .bp
     .tm after bp d=\n(.d
     .dt
     .di
     .tm dn=\n(dn
     .XX
     .tm nl=\n(nl
     bx.tr:
     .do xflag 3
     .pl 4i
     .ll 3i
     .nh
     Half a line of text
     .box BX
     .ll 1.5i
     .in 0.2i
     Words in the box, in a narrower measure than outside it.
     .br
     .tm box dilev=\n[.dilev] ll=\n(.l in=\n(.i
     .box
     .tm after ll=\n(.l in=\n(.i
     and the rest of the line outside.
     .br
     .boxa BX
     .ce
     centred too
     .boxa
     .BX
     .nf
     .di NF
     a	tab  and   spaces
     \!transparent \fBline\fP
     .di
     .fi
     .NF
     .de MM
     .tm in MM
     ..
     .di Q
     .MM
     \\n(.z and \\\\ in copy
     .ds S x\\y
     .tm S=\*S
     .di
     .Q
     .pm Q
     d3.tr:
     .do xflag 3
     .ll 2.5i
     .tm dilev=\n[.dilev]
     .di A1
     .di A2
     .tm dilev=\n[.dilev] z=\n(.z
     .box A3
     .tm dilev=\n[.dilev] z=\n(.z
     .box
     .di
     .tm dilev=\n[.dilev] z=\n(.z
     .di
     .tm dilev=\n[.dilev] z=[\n(.z]
     .di
     .tm dilev=\n[.dilev]
     .warn 256
     .di

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs;

CONST
  Scenarios = 4;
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
    1: COPY("d.tr", s)
  | 2: COPY("dt.tr", s)
  | 3: COPY("bx.tr", s)
  | 4: COPY("d3.tr", s)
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
  Add(".pl 4i");
  Add(".ll 2.5i");
  Add(".nh");
  Add(".tm z=[\n(.z] d=\n(.d");
  Add(".di AA");
  Add("Some words for the diversion, set in");
  Add("\fBbold\fP and at \s+2size\s0 too.");
  Add(".tm in z=[\n(.z] d=\n(.d h=\n(.h dilev=\n[.dilev]");
  Add(".sp 0.3i");
  Add("A line with extra\x'6p' space after it.");
  Add(".br");
  Add(".di");
  Add(".tm out dn=\n(dn dl=\n(dl z=[\n(.z] d=\n(.d");
  Add(".da AA");
  Add("More appended words.");
  Add(".br");
  Add(".da");
  Add(".tm da dn=\n(dn dl=\n(dl");
  Add("Text before.");
  Add(".br");
  Add(".AA");
  Add("Text after.");
  Add(".br");
  Add(".di BB");
  Add("Outer words.");
  Add(".br");
  Add(".di CC");
  Add("Inner words, \n(.z.");
  Add(".br");
  Add(".tm inner dilev=\n[.dilev] z=\n(.z");
  Add(".di");
  Add(".tm back z=\n(.z dn=\n(dn");
  Add("Outer again.");
  Add(".br");
  Add(".di");
  Add(".tm outer dn=\n(dn dl=\n(dl");
  Add(".BB");
  Add(".CC");
  Add(".warn 256");
  Add(".di");
  Add(".warn 0");
  Add(".di");
  Add(".tm end");
  Save("d.tr");
  Begin;
  Add(".do xflag 3");
  Add(".pl 4i");
  Add(".ll 2i");
  Add(".nh");
  Add(".de TT");
  Add(".tm dt trap at dn=\\n(dn d=\\n(.d z=\\n(.z");
  Add("..");
  Add(".de WW");
  Add(".tm dwh trap at d=\\n(.d");
  Add("..");
  Add(".di XX");
  Add(".dt 0.5i TT");
  Add(".dwh 0.3i WW");
  Add(".tm t=\n(.t");
  Add(".nr n 0 1");
  Add(".while \n+n<8 \{\");
  Add("line \nn of the text");
  Add(".br");
  Add(".\}");
  Add(".dch WW 1i");
  Add(".while \n+n<14 \{\");
  Add("line \nn of the text");
  Add(".br");
  Add(".\}");
  Add(".mk M");
  Add(".sp 0.2i");
  Add("marked");
  Add(".br");
  Add(".rt");
  Add("back");
  Add(".br");
  Add(".rt \nMu");
  Add("again");
  Add(".br");
  Add(".ne 3i");
  Add("needed");
  Add(".br");
  Add(".bp");
  Add(".tm after bp d=\n(.d");
  Add(".dt");
  Add(".di");
  Add(".tm dn=\n(dn");
  Add(".XX");
  Add(".tm nl=\n(nl");
  Save("dt.tr");
  Begin;
  Add(".do xflag 3");
  Add(".pl 4i");
  Add(".ll 3i");
  Add(".nh");
  Add("Half a line of text");
  Add(".box BX");
  Add(".ll 1.5i");
  Add(".in 0.2i");
  Add("Words in the box, in a narrower measure than outside it.");
  Add(".br");
  Add(".tm box dilev=\n[.dilev] ll=\n(.l in=\n(.i");
  Add(".box");
  Add(".tm after ll=\n(.l in=\n(.i");
  Add("and the rest of the line outside.");
  Add(".br");
  Add(".boxa BX");
  Add(".ce");
  Add("centred too");
  Add(".boxa");
  Add(".BX");
  Add(".nf");
  Add(".di NF");
  Add("a	tab  and   spaces");
  Add("\!transparent \fBline\fP");
  Add(".di");
  Add(".fi");
  Add(".NF");
  Add(".de MM");
  Add(".tm in MM");
  Add("..");
  Add(".di Q");
  Add(".MM");
  Add("\\n(.z and \\\\ in copy");
  Add(".ds S x\\y");
  Add(".tm S=\*S");
  Add(".di");
  Add(".Q");
  Add(".pm Q");
  Save("bx.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 2.5i");
  Add(".tm dilev=\n[.dilev]");
  Add(".di A1");
  Add(".di A2");
  Add(".tm dilev=\n[.dilev] z=\n(.z");
  Add(".box A3");
  Add(".tm dilev=\n[.dilev] z=\n(.z");
  Add(".box");
  Add(".di");
  Add(".tm dilev=\n[.dilev] z=\n(.z");
  Add(".di");
  Add(".tm dilev=\n[.dilev] z=[\n(.z]");
  Add(".di");
  Add(".tm dilev=\n[.dilev]");
  Add(".warn 256");
  Add(".di");
  Save("d3.tr");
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
END TroffDivTest.

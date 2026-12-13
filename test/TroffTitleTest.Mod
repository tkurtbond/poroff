MODULE TroffTitleTest;
(* Tests of TroffPage's titles (.tl, .pc's character in them), .unformat
   and .asciify, of TroffLine's blank-line macro (.blm), and of the end
   of the input (.em, .ex, a diversion left open, a last line with no
   newline): troff's ditroff, its messages and its exit status, compared
   byte for byte with the reference troff's.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-10), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's. A file marked "(no newline)" has none
   after its last line: there the reference loses the last word or
   request, and poroff ends the line as groff does (PLAN.md, Phase 7.6,
   chunk 4, #1b), so the expected output is the reference's for the
   file with a newline added.

   Their words avoid the ligatures (fi, fl, ff), which are Phase 7.7's.
   "%22" is a double quote, "%25" a percent sign:
     tl.tr:
     .pl 3i
     .ll 4i
     .lt 3.5i
     .de HD
     'sp 0.3i
     .tl 'Left'Page %25'Right'
     'sp 0.2i
     ..
     .de FO
     'sp 0.2i
     .tl ''- %25 -''
     'bp
     ..
     .wh 0 HD
     .wh -0.6i FO
     .tl 'one'
     .tl 'left only''
     .tl ''centre only'
     .tl '''right only'
     .tl /a/b/c/d/e/
     .tl \fBbold\fP
     .tl x\fIleft\fPx\s+2mid\s0xrightx
     .tl 'width \w'abc' here'%25%25'
     .af %25 i
     .pc #
     .tl '#'%25'#'
     .pc
     .tl '%25'pc off'%25'
     .pc %25
     .nf
     .tm hp=\n(hp
     .di D
     .tl 'in a'diversion'%25'
     .di
     .tm dn=\n(dn dl=\n(dl
     .D
     Some text to cover the page.
     .sp 1i
     More text, over the page.
     .tl 'last'
     uf.tr:
     .do xflag 3
     .ll 2i
     .hy 1
     .di A
     Some words to divert, with \fBbold\fP and \s+2larger\s0 type, and
     an escape \e here, with the hyphenation of extraordinary words like
     international representatives.
     .br
     .di
     .di B
     \fIItalic words\fP set and adjusted across the measure for asciify.
     .br
     .di
     .unformat A
     .asciify B
     .pm A
     .pm B
     .ll 3.5i
     .A
     .br
     .B
     .br
     .unformat NOSUCH
     .asciify
     .tm done
     bl.tr:
     .do xflag 3
     .ll 3i
     .de BL
     .tm BL called nl=\\n(nl
     .sp 0.5
     ..
     First paragraph.
     
     Second paragraph after an empty line.
     .blm BL
     Third.
     
     Fourth, after .blm's macro.
     .nf
     .di D
     one
     
     two
     .di
     .fi
     .D
     .br
     .nf
     .D
     .fi
     .di E
     \!
     .di
     .blm BL
     .tm nf E
     .nf
     .E
     .fi
     .tm fi E
     .E
     .blm
     Fifth.
     
     Sixth, with .blm off again.
     .blm NOSUCH
     
     Seventh.
     en1.tr:
     .pl 3i
     .ll 3i
     .de HD
     'sp 0.3i
     .tl 'Head'%25''
     'sp 0.2i
     ..
     .de FO
     'sp 0.2i
     .tl ''- %25 -''
     'bp
     ..
     .wh 0 HD
     .wh -0.6i FO
     .de EM
     .tm EM nl=\\n(nl dn=\\n(dn z=[\\n(.z]
     .br
     .di
     .OPEN
     Text from the end macro.
     ..
     .em EM
     Some text on the opening page, then a diversion left open.
     .di OPEN
     Words in the open diversion,
     .br
     with \\\\ two backslashes.
     en2.tr:
     .pl 2i
     .ll 3i
     .de FO
     .tm FO at nl=\\n(nl pn=\\n%25
     'bp
     ..
     .wh -0.5i FO
     .de EM
     .tm EM nl=\\n(nl
     \c
     .sp 3
     .tm EM after nl=\\n(nl
     ..
     .em EM
     Text that ends part way down the page
     .sp 0.8i
     and more.
     en3.tr:
     .pl 2i
     .de FO
     .tm FO at nl=\\n(nl
     'bp
     ..
     .wh -0.5i FO
     .de EM
     .tm EM
     .ex
     ..
     .em EM
     A line
     .ex
     Not read.
     en4.tr:
     One line with no traps and no newline at the end   (no newline)
     en5.tr:
     One line
     en6.tr:
     One line   (no newline)
     en7.tr:
     .pl 2i
     .wh -0.5i FO
     .de FO
     .tm FO
     ..
     One line   (no newline)
     en8.tr:
     Text, then a request with no newline.
     .tm last request   (no newline)

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs;

CONST
  Scenarios = 11;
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
    1: COPY("tl.tr", s)
  | 2: COPY("uf.tr", s)
  | 3: COPY("bl.tr", s)
  | 4: COPY("en1.tr", s)
  | 5: COPY("en2.tr", s)
  | 6: COPY("en3.tr", s)
  | 7: COPY("en4.tr", s)
  | 8: COPY("en5.tr", s)
  | 9: COPY("en6.tr", s)
  | 10: COPY("en7.tr", s)
  | 11: COPY("en8.tr", s)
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
  Add(".pl 3i");
  Add(".ll 4i");
  Add(".lt 3.5i");
  Add(".de HD");
  Add("'sp 0.3i");
  Add(".tl 'Left'Page %25'Right'");
  Add("'sp 0.2i");
  Add("..");
  Add(".de FO");
  Add("'sp 0.2i");
  Add(".tl ''- %25 -''");
  Add("'bp");
  Add("..");
  Add(".wh 0 HD");
  Add(".wh -0.6i FO");
  Add(".tl 'one'");
  Add(".tl 'left only''");
  Add(".tl ''centre only'");
  Add(".tl '''right only'");
  Add(".tl /a/b/c/d/e/");
  Add(".tl \fBbold\fP");
  Add(".tl x\fIleft\fPx\s+2mid\s0xrightx");
  Add(".tl 'width \w'abc' here'%25%25'");
  Add(".af %25 i");
  Add(".pc #");
  Add(".tl '#'%25'#'");
  Add(".pc");
  Add(".tl '%25'pc off'%25'");
  Add(".pc %25");
  Add(".nf");
  Add(".tm hp=\n(hp");
  Add(".di D");
  Add(".tl 'in a'diversion'%25'");
  Add(".di");
  Add(".tm dn=\n(dn dl=\n(dl");
  Add(".D");
  Add("Some text to cover the page.");
  Add(".sp 1i");
  Add("More text, over the page.");
  Add(".tl 'last'");
  Save("tl.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 2i");
  Add(".hy 1");
  Add(".di A");
  Add("Some words to divert, with \fBbold\fP and \s+2larger\s0 type, and");
  Add("an escape \e here, with the hyphenation of extraordinary words like");
  Add("international representatives.");
  Add(".br");
  Add(".di");
  Add(".di B");
  Add("\fIItalic words\fP set and adjusted across the measure for asciify.");
  Add(".br");
  Add(".di");
  Add(".unformat A");
  Add(".asciify B");
  Add(".pm A");
  Add(".pm B");
  Add(".ll 3.5i");
  Add(".A");
  Add(".br");
  Add(".B");
  Add(".br");
  Add(".unformat NOSUCH");
  Add(".asciify");
  Add(".tm done");
  Save("uf.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 3i");
  Add(".de BL");
  Add(".tm BL called nl=\\n(nl");
  Add(".sp 0.5");
  Add("..");
  Add("First paragraph.");
  Add("");
  Add("Second paragraph after an empty line.");
  Add(".blm BL");
  Add("Third.");
  Add("");
  Add("Fourth, after .blm's macro.");
  Add(".nf");
  Add(".di D");
  Add("one");
  Add("");
  Add("two");
  Add(".di");
  Add(".fi");
  Add(".D");
  Add(".br");
  Add(".nf");
  Add(".D");
  Add(".fi");
  Add(".di E");
  Add("\!");
  Add(".di");
  Add(".blm BL");
  Add(".tm nf E");
  Add(".nf");
  Add(".E");
  Add(".fi");
  Add(".tm fi E");
  Add(".E");
  Add(".blm");
  Add("Fifth.");
  Add("");
  Add("Sixth, with .blm off again.");
  Add(".blm NOSUCH");
  Add("");
  Add("Seventh.");
  Save("bl.tr");
  Begin;
  Add(".pl 3i");
  Add(".ll 3i");
  Add(".de HD");
  Add("'sp 0.3i");
  Add(".tl 'Head'%25''");
  Add("'sp 0.2i");
  Add("..");
  Add(".de FO");
  Add("'sp 0.2i");
  Add(".tl ''- %25 -''");
  Add("'bp");
  Add("..");
  Add(".wh 0 HD");
  Add(".wh -0.6i FO");
  Add(".de EM");
  Add(".tm EM nl=\\n(nl dn=\\n(dn z=[\\n(.z]");
  Add(".br");
  Add(".di");
  Add(".OPEN");
  Add("Text from the end macro.");
  Add("..");
  Add(".em EM");
  Add("Some text on the opening page, then a diversion left open.");
  Add(".di OPEN");
  Add("Words in the open diversion,");
  Add(".br");
  Add("with \\\\ two backslashes.");
  Save("en1.tr");
  Begin;
  Add(".pl 2i");
  Add(".ll 3i");
  Add(".de FO");
  Add(".tm FO at nl=\\n(nl pn=\\n%25");
  Add("'bp");
  Add("..");
  Add(".wh -0.5i FO");
  Add(".de EM");
  Add(".tm EM nl=\\n(nl");
  Add("\c");
  Add(".sp 3");
  Add(".tm EM after nl=\\n(nl");
  Add("..");
  Add(".em EM");
  Add("Text that ends part way down the page");
  Add(".sp 0.8i");
  Add("and more.");
  Save("en2.tr");
  Begin;
  Add(".pl 2i");
  Add(".de FO");
  Add(".tm FO at nl=\\n(nl");
  Add("'bp");
  Add("..");
  Add(".wh -0.5i FO");
  Add(".de EM");
  Add(".tm EM");
  Add(".ex");
  Add("..");
  Add(".em EM");
  Add("A line");
  Add(".ex");
  Add("Not read.");
  Save("en3.tr");
  Begin;
  Add0("One line with no traps and no newline at the end");
  Save("en4.tr");
  Begin;
  Add("One line");
  Save("en5.tr");
  Begin;
  Add0("One line");
  Save("en6.tr");
  Begin;
  Add(".pl 2i");
  Add(".wh -0.5i FO");
  Add(".de FO");
  Add(".tm FO");
  Add("..");
  Add0("One line");
  Save("en7.tr");
  Begin;
  Add("Text, then a request with no newline.");
  Add0(".tm last request");
  Save("en8.tr");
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
END TroffTitleTest.

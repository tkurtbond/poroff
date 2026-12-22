MODULE TroffDeviceTest;
(* Tests of TroffDevice and the output of the device's commands: \A
   anchors (named, empty), \T and \W links (named, unnamed, running
   over lines, a \W in a \T's name, a \T in an \A's), \P's macros
   after the line (in a diversion, none such), \Y (a macro, a string,
   empty, only newlines, none such), .papersize (by name, by size,
   unknown, 0, an expression), .mediasize, .trimat, .bleedat and
   .cropat (before the first page, on it, too few arguments): troff's
   ditroff, its messages and its exit status, compared byte for byte
   with the reference troff's.

   An unterminated name of \A, \T or \W makes the C read newlines
   until it runs out of memory and dies; poroff ends the name at the
   newline, as \X does (decision 11): anchorbad.tr's, linkbad.tr's
   and anchorlink.tr's expected outputs are poroff's. A \W link
   running over a line is written by the C as a Link, named from the
   \T links; poroff writes a ULink of its own (PLAN.md, Phase 7.7,
   chunk 4, #2b): anchor.tr's, ulink.tr's and ulink2.tr's expected
   outputs are poroff's. The C warns of a name ended by an escape
   whatever .warn says, poroff only under .warn's input class (#3b):
   anchor.tr's expected messages are poroff's, none. The C's legal is
   992 points long, poroff's 1008 (Phase 17.18): paper.tr's expected
   output is poroff's.

     anchor.tr:
     .do xflag 3
     .ll 3i
     Some text \A'first'here and \A'sec ond'there.
     .br
     \A''Empty.
     .sp
     Link \T'http://a.example/'this link\T and \W'#sec'this one\W done.
     .br
     Unnamed \T''text\T end.
     .br
     A long \T'long'link that runs on and on across the line, so that it goes
     over the end of the line and on to the next\T and stops.
     .br
     In \T'one'a link \W'two'nested\W more\T end.
     anchorbad.tr:
     .do xflag 3
     Text \A'x
     more
     linkbad.tr:
     .do xflag 3
     Text \T'x
     more
     anchorlink.tr:
     .do xflag 3
     In \A'a\Tb' end.
     ulink.tr:
     .do xflag 3
     .ll 2i
     A \T'L1'plain link\T then \W'#u'a long ulink that runs on and on over
     the end of the line\W done.
     ulink2.tr:
     .do xflag 3
     .ll 2i
     A \W'#u'a long ulink that runs on and on over
     the end of the line\W done.
     olt.tr:
     .do xflag 3
     .de AA
     .tm AA called at \\n(nl
     ..
     .de BB
     .tm BB called at \\n(nl
     ..
     .ll 3i
     First line\P(AA with a trap.
     .br
     Second \P(BB and \P(AA both.
     .br
     .di X
     In a diversion \P(AA here.
     .br
     .di
     .X
     \P(NO no such macro.
     .br
     Done.
     yon.tr:
     .do xflag 3
     .de YY
     first line
     second line
     
     after blank
     ..
     .ds SS a string
     .de EE
     ..
     Text \Y(YY more \Y[SS] and \Y(EE and \Y(ZZ end.
     .br
     .de NL
     
     
     ..
     \Y(NL done.
     paper.tr:
     .do xflag 3
     .papersize a4
     .tm pl=\n(.l po=\n(.o pl=\n(.p
     Text on a4.
     .trimat 1 2 3 4
     .bleedat 1i 2i 3i 4i
     .cropat 10 20 30
     .bp
     .mediasize 8.5i 11i
     .tm pl=\n(.l po=\n(.o pl=\n(.p
     .papersize foo
     .papersize legal
     .papersize 0 5i
     .papersize (3i+1i) 5i
     .tm pl=\n(.l po=\n(.o pl=\n(.p
     More text.
     .bp
     .papersize c8
     .tm pl=\n(.l po=\n(.o pl=\n(.p
     .cropat 1 2 3 4
     Last.
     paper0.tr:
     .do xflag 3
     .trimat 0 0 100 200
     .mediasize letter
     .papersize ledger
     .tm pl=\n(.l po=\n(.o pl=\n(.p
     Text. *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs, FR := TroffFontReqs, Lg := TroffLig, Dr := TroffDraw,
  Dv := TroffDevice;

CONST
  Scenarios = 10;
  Max = 8192;  (* a document's bytes *)
  FontDir = "../share/poroff/font";  (* from build/test *)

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
    1: COPY("anchor.tr", s)
  | 2: COPY("anchorbad.tr", s)
  | 3: COPY("linkbad.tr", s)
  | 4: COPY("anchorlink.tr", s)
  | 5: COPY("ulink.tr", s)
  | 6: COPY("ulink2.tr", s)
  | 7: COPY("olt.tr", s)
  | 8: COPY("yon.tr", s)
  | 9: COPY("paper.tr", s)
  | 10: COPY("paper0.tr", s)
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
  Lg.Init; Dr.Init; Dv.Init;
  O.Init; Dt.Init; L.Init; Fi.Init; Tb.Init; Hy.Init; Pg.Init; G.Init; FR.Init;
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
  Add(".ll 3i");
  Add("Some text \A'first'here and \A'sec ond'there.");
  Add(".br");
  Add("\A''Empty.");
  Add(".sp");
  Add("Link \T'http://a.example/'this link\T and \W'#sec'this one\W done.");
  Add(".br");
  Add("Unnamed \T''text\T end.");
  Add(".br");
  Add("A long \T'long'link that runs on and on across the line, so that it goes");
  Add("over the end of the line and on to the next\T and stops.");
  Add(".br");
  Add("In \T'one'a link \W'two'nested\W more\T end.");
  Save("anchor.tr");
  Begin;
  Add(".do xflag 3");
  Add("Text \A'x");
  Add("more");
  Save("anchorbad.tr");
  Begin;
  Add(".do xflag 3");
  Add("Text \T'x");
  Add("more");
  Save("linkbad.tr");
  Begin;
  Add(".do xflag 3");
  Add("In \A'a\Tb' end.");
  Save("anchorlink.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 2i");
  Add("A \T'L1'plain link\T then \W'#u'a long ulink that runs on and on over");
  Add("the end of the line\W done.");
  Save("ulink.tr");
  Begin;
  Add(".do xflag 3");
  Add(".ll 2i");
  Add("A \W'#u'a long ulink that runs on and on over");
  Add("the end of the line\W done.");
  Save("ulink2.tr");
  Begin;
  Add(".do xflag 3");
  Add(".de AA");
  Add(".tm AA called at \\n(nl");
  Add("..");
  Add(".de BB");
  Add(".tm BB called at \\n(nl");
  Add("..");
  Add(".ll 3i");
  Add("First line\P(AA with a trap.");
  Add(".br");
  Add("Second \P(BB and \P(AA both.");
  Add(".br");
  Add(".di X");
  Add("In a diversion \P(AA here.");
  Add(".br");
  Add(".di");
  Add(".X");
  Add("\P(NO no such macro.");
  Add(".br");
  Add("Done.");
  Save("olt.tr");
  Begin;
  Add(".do xflag 3");
  Add(".de YY");
  Add("first line");
  Add("second line");
  Add("");
  Add("after blank");
  Add("..");
  Add(".ds SS a string");
  Add(".de EE");
  Add("..");
  Add("Text \Y(YY more \Y[SS] and \Y(EE and \Y(ZZ end.");
  Add(".br");
  Add(".de NL");
  Add("");
  Add("");
  Add("..");
  Add("\Y(NL done.");
  Save("yon.tr");
  Begin;
  Add(".do xflag 3");
  Add(".papersize a4");
  Add(".tm pl=\n(.l po=\n(.o pl=\n(.p");
  Add("Text on a4.");
  Add(".trimat 1 2 3 4");
  Add(".bleedat 1i 2i 3i 4i");
  Add(".cropat 10 20 30");
  Add(".bp");
  Add(".mediasize 8.5i 11i");
  Add(".tm pl=\n(.l po=\n(.o pl=\n(.p");
  Add(".papersize foo");
  Add(".papersize legal");
  Add(".papersize 0 5i");
  Add(".papersize (3i+1i) 5i");
  Add(".tm pl=\n(.l po=\n(.o pl=\n(.p");
  Add("More text.");
  Add(".bp");
  Add(".papersize c8");
  Add(".tm pl=\n(.l po=\n(.o pl=\n(.p");
  Add(".cropat 1 2 3 4");
  Add("Last.");
  Save("paper.tr");
  Begin;
  Add(".do xflag 3");
  Add(".trimat 0 0 100 200");
  Add(".mediasize letter");
  Add(".papersize ledger");
  Add(".tm pl=\n(.l po=\n(.o pl=\n(.p");
  Add("Text.");
  Save("paper0.tr");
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
END TroffDeviceTest.

MODULE TroffLigTest;
(* Tests of TroffLig, ligatures, and of what is made of them elsewhere:
   .lg (0, 2, on and an odd value), the ligatures of the font mounted
   (.fp moves them with the font), .flig (chains built step by step,
   a step missing, deleting, a deleted step cutting a chain, a short
   and a too long ligature, .flig with no font or an unknown one, the
   old numeric form, -12 adding a ligature as the C does, +),
   .fdeferlig, .asciify spelling a ligature out, and a hyphen point
   inside a ligature (.hw) splitting it at the end of a line, under
   .ad b, .ad l, .minss, in italic (which has no ffi) and in a
   diversion: troff's ditroff, its messages and its exit status,
   compared byte for byte with the reference troff's.

   hyph.tr runs at the default .xflag, where the reference hyphenates
   a word with a ligature; under .do xflag 3 it doesn't (hyph3.tr),
   which matches. A hyphen point can fall inside a ligature only
   through .hw until .hylang (Phase 8.1). devps's R has no ffi, so
   .flig makes ff and ffi, of \(Fi and \(Fl.

   .lg 2 sets two-character ligatures only, as the manual says and
   groff does, where the C lets ffi and the like through: chain.tr's
   expected output is poroff's (PLAN.md, Phase 7.7, chunk 3, #1b;
   differences.md).

     lg.tr:
     .nf
     fine flow office affix
     .lg 0
     fine flow office affix
     .lg 2
     fine flow office affix
     .lg
     fine flow office affix
     .lg 3
     fine office
     mount.tr:
     .nf
     fine flow
     .ft CW
     fine flow
     .fp 5 R
     .ft 5
     fine
     .fp 1 CW
     .ft 1
     fine
     flig.tr:
     .do xflag 3
     .nf
     .flig R abc X ab Y
     abcd abd abx
     .lg 2
     abcd abd
     .lg 1
     .flig R abcd Z
     abcde abcd abc
     .flig R -ab
     abcd abd
     .flig R -abc abc W
     abcd abd
     .flig R ffi \(Fi
     office ffl
     .flig R a
     .flig R abcdef Q
     .flig R pqr Q
     .flig R
     .flig XX ab Y
     fligw.tr:
     .do xflag 3
     .warn 0
     .flig R a
     .flig R pqr Q
     .flig R abcdef Q
     .warn
     .nf
     .flig R 0
     fine flow
     .flig R 6
     fine flow
     .flig R 6 xy
     fine flow xy
     .flig R -
     fine
     .flig R -12 x
     fine 12
     .flig R +ab Y
     abc
     defer.tr:
     .do xflag 3
     .nf
     .fdeferlig R fi
     fine flow
     .flig R fi \(fi
     fine flow
     .fdeferlig R f
     fine flow
     asc.tr:
     .do xflag 3
     .flig R ab X abc Y
     .di x
     fine flow ab abc
     .br
     .di
     .asciify x
     .nf
     .x
     .di y
     fine flow abc
     .br
     .di
     .unformat y
     .y
     .tm \*x
     chain.tr:
     .do xflag 3
     .nf
     .flig R ab Y abc X abcd Z
     abcde abcd abc abx ab
     .lg 2
     abcde abcd abc abx ab
     .lg 1
     .flig R ff \(Fi ffi \(Fl
     office offer off
     .lg 2
     office offer off
     .lg 1
     .flig R -abc
     abcde abcd abc
     .flig R -ab
     abcde abcd abc ab
     .flig R ab Y
     abcde abcd abc ab
     .di x
     abcd abc ab office
     .br
     .di
     .asciify x
     .tm \*x
     hyph.tr:
     .hy 1
     .flig R ff \(Fi ffi \(Fl
     .hw dif-fi-cult af-fir-ma-tion baf-fling of-fi-cial-ly suf-fice
     .ll 0.8i
     xx xx xx difficult
     .br
     xx xx affirmation
     .br
     xx xx xx xx baffling
     .br
     xx xx officially
     .br
     xx xx xx xx suffice
     .br
     .ll 0.7i
     xx xx xx difficult xx xx affirmation xx xx officially xx
     .br
     .ad l
     xx xx difficult xx xx affirmation xx
     .br
     .ad b
     .ll 1.3i
     .ss 12 0
     .minss 8
     xx xx xx difficult xx xx xx affirmation xx xx xx xx officially
     .br
     .ss 12
     .ll 0.8i
     .kern 1
     .ft I
     xx xx xx difficult xx xx affirmation xx
     .br
     .ft R
     .di d
     xx xx xx difficult
     .br
     .di
     .asciify d
     .tm \*d
     .ll 0.8i
     .lg 2
     xx xx xx difficult
     .br
     hyph3.tr:
     .do xflag 3
     .flig R ff \(Fi ffi \(Fl
     .hw dif-fi-cult
     .ll 0.8i
     xx xx xx difficult *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs, FR := TroffFontReqs, Lg := TroffLig;

CONST
  Scenarios = 9;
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
    1: COPY("lg.tr", s)
  | 2: COPY("mount.tr", s)
  | 3: COPY("flig.tr", s)
  | 4: COPY("fligw.tr", s)
  | 5: COPY("defer.tr", s)
  | 6: COPY("asc.tr", s)
  | 7: COPY("chain.tr", s)
  | 8: COPY("hyph.tr", s)
  | 9: COPY("hyph3.tr", s)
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
  Lg.Init;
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
  Add(".nf");
  Add("fine flow office affix");
  Add(".lg 0");
  Add("fine flow office affix");
  Add(".lg 2");
  Add("fine flow office affix");
  Add(".lg");
  Add("fine flow office affix");
  Add(".lg 3");
  Add("fine office");
  Save("lg.tr");
  Begin;
  Add(".nf");
  Add("fine flow");
  Add(".ft CW");
  Add("fine flow");
  Add(".fp 5 R");
  Add(".ft 5");
  Add("fine");
  Add(".fp 1 CW");
  Add(".ft 1");
  Add("fine");
  Save("mount.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nf");
  Add(".flig R abc X ab Y");
  Add("abcd abd abx");
  Add(".lg 2");
  Add("abcd abd");
  Add(".lg 1");
  Add(".flig R abcd Z");
  Add("abcde abcd abc");
  Add(".flig R -ab");
  Add("abcd abd");
  Add(".flig R -abc abc W");
  Add("abcd abd");
  Add(".flig R ffi \(Fi");
  Add("office ffl");
  Add(".flig R a");
  Add(".flig R abcdef Q");
  Add(".flig R pqr Q");
  Add(".flig R");
  Add(".flig XX ab Y");
  Save("flig.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn 0");
  Add(".flig R a");
  Add(".flig R pqr Q");
  Add(".flig R abcdef Q");
  Add(".warn");
  Add(".nf");
  Add(".flig R 0");
  Add("fine flow");
  Add(".flig R 6");
  Add("fine flow");
  Add(".flig R 6 xy");
  Add("fine flow xy");
  Add(".flig R -");
  Add("fine");
  Add(".flig R -12 x");
  Add("fine 12");
  Add(".flig R +ab Y");
  Add("abc");
  Save("fligw.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nf");
  Add(".fdeferlig R fi");
  Add("fine flow");
  Add(".flig R fi \(fi");
  Add("fine flow");
  Add(".fdeferlig R f");
  Add("fine flow");
  Save("defer.tr");
  Begin;
  Add(".do xflag 3");
  Add(".flig R ab X abc Y");
  Add(".di x");
  Add("fine flow ab abc");
  Add(".br");
  Add(".di");
  Add(".asciify x");
  Add(".nf");
  Add(".x");
  Add(".di y");
  Add("fine flow abc");
  Add(".br");
  Add(".di");
  Add(".unformat y");
  Add(".y");
  Add(".tm \*x");
  Save("asc.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nf");
  Add(".flig R ab Y abc X abcd Z");
  Add("abcde abcd abc abx ab");
  Add(".lg 2");
  Add("abcde abcd abc abx ab");
  Add(".lg 1");
  Add(".flig R ff \(Fi ffi \(Fl");
  Add("office offer off");
  Add(".lg 2");
  Add("office offer off");
  Add(".lg 1");
  Add(".flig R -abc");
  Add("abcde abcd abc");
  Add(".flig R -ab");
  Add("abcde abcd abc ab");
  Add(".flig R ab Y");
  Add("abcde abcd abc ab");
  Add(".di x");
  Add("abcd abc ab office");
  Add(".br");
  Add(".di");
  Add(".asciify x");
  Add(".tm \*x");
  Save("chain.tr");
  Begin;
  Add(".hy 1");
  Add(".flig R ff \(Fi ffi \(Fl");
  Add(".hw dif-fi-cult af-fir-ma-tion baf-fling of-fi-cial-ly suf-fice");
  Add(".ll 0.8i");
  Add("xx xx xx difficult");
  Add(".br");
  Add("xx xx affirmation");
  Add(".br");
  Add("xx xx xx xx baffling");
  Add(".br");
  Add("xx xx officially");
  Add(".br");
  Add("xx xx xx xx suffice");
  Add(".br");
  Add(".ll 0.7i");
  Add("xx xx xx difficult xx xx affirmation xx xx officially xx");
  Add(".br");
  Add(".ad l");
  Add("xx xx difficult xx xx affirmation xx");
  Add(".br");
  Add(".ad b");
  Add(".ll 1.3i");
  Add(".ss 12 0");
  Add(".minss 8");
  Add("xx xx xx difficult xx xx xx affirmation xx xx xx xx officially");
  Add(".br");
  Add(".ss 12");
  Add(".ll 0.8i");
  Add(".kern 1");
  Add(".ft I");
  Add("xx xx xx difficult xx xx affirmation xx");
  Add(".br");
  Add(".ft R");
  Add(".di d");
  Add("xx xx xx difficult");
  Add(".br");
  Add(".di");
  Add(".asciify d");
  Add(".tm \*d");
  Add(".ll 0.8i");
  Add(".lg 2");
  Add("xx xx xx difficult");
  Add(".br");
  Save("hyph.tr");
  Begin;
  Add(".do xflag 3");
  Add(".flig R ff \(Fi ffi \(Fl");
  Add(".hw dif-fi-cult");
  Add(".ll 0.8i");
  Add("xx xx xx difficult");
  Save("hyph3.tr");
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
END TroffLigTest.

MODULE TroffDrawTest;
(* Tests of TroffDraw, drawing: \l (lengths, characters, a part left
   over, .connectchar, |, 0), \L (the same down the page), \o, \b,
   \D (lines, circles, ellipses, arcs, splines, polygons, t, an
   unknown one, too long a line, a missing space) under fonts, sizes
   and .tr, and \X's copy through (motions and escapes in it, an
   unterminated one): troff's ditroff, its messages and its exit
   status, compared byte for byte with the reference troff's.

   \D with arguments missing reads past them in the C, writing what
   was left there; poroff reads them as 0, as groff does
   (decision 11): drawbad.tr's expected output is poroff's. \l of a
   zero-width character (a newline here) divides by 0 in the C, which
   dies; poroff draws nothing and says so (PLAN.md, Phase 7.7,
   chunk 4, #1b): lzero.tr's expected output and message are
   poroff's.

     line.tr:
     .ll 5i
     a\l'1i'b
     a\l'1i\(ul'b
     a\l'-1i'b
     a\l'0.3m'b
     a\l'1.05i'b
     a\l'1i\&x'b
     a\l'1i_'b
     a\l'2'b
     .connectchar x
     a\l'1.05ix'b
     \l'|2i'
     a\l'0'b
     vline.tr:
     .ll 5i
     a\L'1i'b
     a\L'-1i'b
     a\L'1i|'b
     a\L'0.4m'b
     a\L'-1.3m'b
     a\L'0'b
     a\L'1i|x'b
     ovbra.tr:
     .ll 5i
     \o'e\(aa'
     \o'mi'
     \o''x
     \o'abcdefghijklm'
     \o'abc
     \b'\(lt\(lk\(lb'
     \b'x'y
     \b''z
     \b'ab
     draw.tr:
     .ll 5i
     a\D'l 1i 0.5i'b
     a\D'c 0.5i'b
     a\D'C 0.5i'b
     a\D'e 1i 0.5i'b
     a\D'E 1i 0.5i'b
     a\D'a 0.5i 0 0.5i 0'b
     a\D'~ 0.2i 0.2i 0.2i -0.2i 0.2i 0.2i'b
     a\D'p 1i 0 0 1i'b
     a\D't 3'b
     a\D'l 99999i 0'b
     a\D'q 1 2 3 4 5'b
     a\D'l1i 2i'b
     .ps 14
     .ft B
     \D'l 1i 0'
     .tr .x
     \D'l 1i 0'
     drawbad.tr:
     a\D'c'b
     a\D'e'b
     a\D'l'b
     a\D'~'b
     a\D'a 1i'b
     a\D'l 1i
     c
     lzero.tr:
     .ll 5i
     a\l'1i
     xon.tr:
     .ll 5i
     a\X'hello world'b
     \X'ps: exec 1 2 \(em'
     \X'one\h'1i'two'
     \X'\D'l 1 1''
     \X'x
     .ft B
     .ps 12
     \X'abc' *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs, FR := TroffFontReqs, Lg := TroffLig, Dr := TroffDraw,
  Dv := TroffDevice;

CONST
  Scenarios = 7;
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
    1: COPY("line.tr", s)
  | 2: COPY("vline.tr", s)
  | 3: COPY("ovbra.tr", s)
  | 4: COPY("draw.tr", s)
  | 5: COPY("drawbad.tr", s)
  | 6: COPY("lzero.tr", s)
  | 7: COPY("xon.tr", s)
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
  Add(".ll 5i");
  Add("a\l'1i'b");
  Add("a\l'1i\(ul'b");
  Add("a\l'-1i'b");
  Add("a\l'0.3m'b");
  Add("a\l'1.05i'b");
  Add("a\l'1i\&x'b");
  Add("a\l'1i_'b");
  Add("a\l'2'b");
  Add(".connectchar x");
  Add("a\l'1.05ix'b");
  Add("\l'|2i'");
  Add("a\l'0'b");
  Save("line.tr");
  Begin;
  Add(".ll 5i");
  Add("a\L'1i'b");
  Add("a\L'-1i'b");
  Add("a\L'1i|'b");
  Add("a\L'0.4m'b");
  Add("a\L'-1.3m'b");
  Add("a\L'0'b");
  Add("a\L'1i|x'b");
  Save("vline.tr");
  Begin;
  Add(".ll 5i");
  Add("\o'e\(aa'");
  Add("\o'mi'");
  Add("\o''x");
  Add("\o'abcdefghijklm'");
  Add("\o'abc");
  Add("\b'\(lt\(lk\(lb'");
  Add("\b'x'y");
  Add("\b''z");
  Add("\b'ab");
  Save("ovbra.tr");
  Begin;
  Add(".ll 5i");
  Add("a\D'l 1i 0.5i'b");
  Add("a\D'c 0.5i'b");
  Add("a\D'C 0.5i'b");
  Add("a\D'e 1i 0.5i'b");
  Add("a\D'E 1i 0.5i'b");
  Add("a\D'a 0.5i 0 0.5i 0'b");
  Add("a\D'~ 0.2i 0.2i 0.2i -0.2i 0.2i 0.2i'b");
  Add("a\D'p 1i 0 0 1i'b");
  Add("a\D't 3'b");
  Add("a\D'l 99999i 0'b");
  Add("a\D'q 1 2 3 4 5'b");
  Add("a\D'l1i 2i'b");
  Add(".ps 14");
  Add(".ft B");
  Add("\D'l 1i 0'");
  Add(".tr .x");
  Add("\D'l 1i 0'");
  Save("draw.tr");
  Begin;
  Add("a\D'c'b");
  Add("a\D'e'b");
  Add("a\D'l'b");
  Add("a\D'~'b");
  Add("a\D'a 1i'b");
  Add("a\D'l 1i");
  Add("c");
  Save("drawbad.tr");
  Begin;
  Add(".ll 5i");
  Add("a\l'1i");
  Save("lzero.tr");
  Begin;
  Add(".ll 5i");
  Add("a\X'hello world'b");
  Add("\X'ps: exec 1 2 \(em'");
  Add("\X'one\h'1i'two'");
  Add("\X'\D'l 1 1''");
  Add("\X'x");
  Add(".ft B");
  Add(".ps 12");
  Add("\X'abc'");
  Save("xon.tr");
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
END TroffDrawTest.

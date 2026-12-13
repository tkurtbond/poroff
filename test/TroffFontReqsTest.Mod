MODULE TroffFontReqsTest;
(* Tests of TroffFontReqs, the requests that change how a font's
   characters are set: .tr (pairs, an odd one out, special characters,
   a newline, a motion, which ends it), .trin and .asciify, which gives
   .trin's characters back, .trnt and \!, .ftr, .bd (and .bd S1 F N,
   with F not found), .cs, .fzoom, .fspacewidth (and a negative width's
   warning) and .spacewidth: troff's ditroff, its messages and its exit
   status, compared byte for byte with the reference troff's. The
   long-named requests need .do xflag 3. devps's special fonts begin
   at S1 (smnt 9), not S.

   .spacewidth can show nothing on devps, where an AFM font's own space
   is its width table's (afm.c:1013); the test reaches its code, not an
   effect. .bd S1 F N emboldens a special character while F is current
   in every mode, as groff does, where the C does it only under
   .xflag 0 (the bdx scenario, which matches): bd.tr's expected output
   is poroff's (PLAN.md, Phase 7.7, chunk 2, #1b; differences.md).

     tr1.tr:
     .nf
     .tr ab
     abc
     .tr cdef
     abcdef
     .tr g
     fgh
     .tr \(emx
     \(em y
     .tr h\(em
     hi
     .tr i
     hij
     .tr
     aei
     .tr a\h|1m|b
     abc
     .tr k\h|1m|
     kl
     trin.tr:
     .do xflag 3
     .warn +range
     .nf
     .trin ab
     .tr cd
     .di X
     abcd
     .di
     .asciify X
     .tr ba
     .tr dc
     .X
     .trin ef
     .tr fe
     .di Y
     ef
     .di
     .trin e
     .asciify Y
     .Y
     trnt.tr:
     .do xflag 3
     .warn +range
     .nf
     .tr ab
     .trnt cd
     abcd
     \!abcd
     .di X
     \!abcd
     abcd
     .di
     .X
     ftr.tr:
     .do xflag 3
     .warn +range
     .nf
     .ftr R ab
     abc
     .ft B
     abc
     .ft R
     .ftr B cd
     .ft B
     acd
     .ftr B \(emx
     \(em
     .ftr Q ab
     .ftr R
     ab
     .ftr R b
     ab
     bd.tr:
     .nf
     .bd B 3
     .ft B
     abc
     .bd B
     abc
     .bd I 2u
     .ft I
     abc
     .bd S1 B 4
     .ft B
     \(%2Aa\(%2Ab
     .bd S1
     \(%2Aa
     .bd
     .bd S1 I
     .ft I
     \(%2Aa
     .bd S1 Q 5
     \(%2Aa
     .ft S
     .bd S1 S 4
     \(dg\(%2Aa
     .bd S1 3
     \(dg
     .ft R
     bdx.tr:
     .nf
     .do xflag 0
     .ft S
     .bd S1 S 400
     x\(dgx
     .bd S1 3
     x\(dgx
     .ft B
     .bd S1 B 4
     x\(dg\(%2Aa
     .ft R
     .bd S1 R 4
     x\(%2Aa\(dgx
     .ft S
     .bd S1 S 4
     x\(dgx
     .bd S1 R 4
     x\(dgx
     .ft R
     cs.tr:
     .nf
     .cs R 24
     abc
     .cs R 24 12
     abc
     .ps 20
     abc
     .cs R
     abc
     .cs
     .cs Q 12
     abc
     fzoom.tr:
     .do xflag 3
     .warn +range
     .nf
     ab
     .fzoom R 1.5
     ab
     .fzoom R -1
     ab
     .fzoom R 0
     ab
     .fzoom B 2
     .ft B
     ab
     .fzoom B
     ab
     .fzoom
     fsw.tr:
     .do xflag 3
     .warn +range
     .nf
     .fi
     a b c
     .br
     .fspacewidth R 500
     a b c
     .br
     .fspacewidth R
     a b c
     .br
     .fspacewidth R -5
     a b c
     .br
     .fspacewidth R 0
     a b c
     .br
     .fspacewidth
     sw.tr:
     .do xflag 3
     .warn +range
     .fi
     .ss 24
     a b c
     .br
     .spacewidth 1
     a b c
     .br
     .spacewidth 0
     a b c
     .br
     .spacewidth
     a b c
     .br
     .fspacewidth R 600
     .spacewidth 0
     a b c
     .br *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph,
  Pg := TroffPage, G := TroffGlyphs, FR := TroffFontReqs, Lg := TroffLig;

CONST
  Scenarios = 10;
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
    1: COPY("tr1.tr", s)
  | 2: COPY("trin.tr", s)
  | 3: COPY("trnt.tr", s)
  | 4: COPY("ftr.tr", s)
  | 5: COPY("bd.tr", s)
  | 6: COPY("bdx.tr", s)
  | 7: COPY("cs.tr", s)
  | 8: COPY("fzoom.tr", s)
  | 9: COPY("fsw.tr", s)
  | 10: COPY("sw.tr", s)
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
  Add(".tr ab");
  Add("abc");
  Add(".tr cdef");
  Add("abcdef");
  Add(".tr g");
  Add("fgh");
  Add(".tr \(emx");
  Add("\(em y");
  Add(".tr h\(em");
  Add("hi");
  Add(".tr i");
  Add("hij");
  Add(".tr");
  Add("aei");
  Add(".tr a\h|1m|b");
  Add("abc");
  Add(".tr k\h|1m|");
  Add("kl");
  Save("tr1.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +range");
  Add(".nf");
  Add(".trin ab");
  Add(".tr cd");
  Add(".di X");
  Add("abcd");
  Add(".di");
  Add(".asciify X");
  Add(".tr ba");
  Add(".tr dc");
  Add(".X");
  Add(".trin ef");
  Add(".tr fe");
  Add(".di Y");
  Add("ef");
  Add(".di");
  Add(".trin e");
  Add(".asciify Y");
  Add(".Y");
  Save("trin.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +range");
  Add(".nf");
  Add(".tr ab");
  Add(".trnt cd");
  Add("abcd");
  Add("\!abcd");
  Add(".di X");
  Add("\!abcd");
  Add("abcd");
  Add(".di");
  Add(".X");
  Save("trnt.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +range");
  Add(".nf");
  Add(".ftr R ab");
  Add("abc");
  Add(".ft B");
  Add("abc");
  Add(".ft R");
  Add(".ftr B cd");
  Add(".ft B");
  Add("acd");
  Add(".ftr B \(emx");
  Add("\(em");
  Add(".ftr Q ab");
  Add(".ftr R");
  Add("ab");
  Add(".ftr R b");
  Add("ab");
  Save("ftr.tr");
  Begin;
  Add(".nf");
  Add(".bd B 3");
  Add(".ft B");
  Add("abc");
  Add(".bd B");
  Add("abc");
  Add(".bd I 2u");
  Add(".ft I");
  Add("abc");
  Add(".bd S1 B 4");
  Add(".ft B");
  Add("\(*a\(*b");
  Add(".bd S1");
  Add("\(*a");
  Add(".bd");
  Add(".bd S1 I");
  Add(".ft I");
  Add("\(*a");
  Add(".bd S1 Q 5");
  Add("\(*a");
  Add(".ft S");
  Add(".bd S1 S 4");
  Add("\(dg\(*a");
  Add(".bd S1 3");
  Add("\(dg");
  Add(".ft R");
  Save("bd.tr");
  Begin;
  Add(".nf");
  Add(".do xflag 0");
  Add(".ft S");
  Add(".bd S1 S 400");
  Add("x\(dgx");
  Add(".bd S1 3");
  Add("x\(dgx");
  Add(".ft B");
  Add(".bd S1 B 4");
  Add("x\(dg\(*a");
  Add(".ft R");
  Add(".bd S1 R 4");
  Add("x\(*a\(dgx");
  Add(".ft S");
  Add(".bd S1 S 4");
  Add("x\(dgx");
  Add(".bd S1 R 4");
  Add("x\(dgx");
  Add(".ft R");
  Save("bdx.tr");
  Begin;
  Add(".nf");
  Add(".cs R 24");
  Add("abc");
  Add(".cs R 24 12");
  Add("abc");
  Add(".ps 20");
  Add("abc");
  Add(".cs R");
  Add("abc");
  Add(".cs");
  Add(".cs Q 12");
  Add("abc");
  Save("cs.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +range");
  Add(".nf");
  Add("ab");
  Add(".fzoom R 1.5");
  Add("ab");
  Add(".fzoom R -1");
  Add("ab");
  Add(".fzoom R 0");
  Add("ab");
  Add(".fzoom B 2");
  Add(".ft B");
  Add("ab");
  Add(".fzoom B");
  Add("ab");
  Add(".fzoom");
  Save("fzoom.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +range");
  Add(".nf");
  Add(".fi");
  Add("a b c");
  Add(".br");
  Add(".fspacewidth R 500");
  Add("a b c");
  Add(".br");
  Add(".fspacewidth R");
  Add("a b c");
  Add(".br");
  Add(".fspacewidth R -5");
  Add("a b c");
  Add(".br");
  Add(".fspacewidth R 0");
  Add("a b c");
  Add(".br");
  Add(".fspacewidth");
  Save("fsw.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn +range");
  Add(".fi");
  Add(".ss 24");
  Add("a b c");
  Add(".br");
  Add(".spacewidth 1");
  Add("a b c");
  Add(".br");
  Add(".spacewidth 0");
  Add("a b c");
  Add(".br");
  Add(".spacewidth");
  Add("a b c");
  Add(".br");
  Add(".fspacewidth R 600");
  Add(".spacewidth 0");
  Add("a b c");
  Add(".br");
  Save("sw.tr");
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
END TroffFontReqsTest.

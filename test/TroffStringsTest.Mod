MODULE TroffStringsTest;
(* Tests of the string and macro requests, TroffStrings: .rn, of a
   string, a name not there, onto a request and with no new name;
   .rm of several names, of a request, and of aliases; .als, with
   aliases of aliases; .watch and .unwatch, of a name there and one
   made by them, with what .ds, .rn, .als and .rm then tell; .chop, of
   a string, an empty one and a macro; .substring with each kind of
   range, and of an alias; .length, with a leading quote, escapes read
   in copy mode, and a line continued; .index, found, not found, with
   no string and an empty one; .watchlength; and .pc.

   As in TroffStreamsTest, each scenario is run as a child: run with
   no argument, it writes the documents below and runs itself once for
   each scenario, with the scenario's number as its argument, putting
   on standard output the scenario's file and the child's exit status.
   A child reads its file as troff -z does, through TroffMain.Run, and
   then writes the character .pc set. Its expected messages and
   statuses are the reference troff's (191015-2e9b0c6, on Fedora,
   2026-12-09), troff -z with each scenario's file in C.UTF-8, apart
   from .index's overlapping strings: aab in aaab is at 1 and abc in
   ababc at 2, where the C's table finds neither (PLAN.md, Phase 7.2,
   chunk 2, #1a); and B2, an alias of the alias B1, outlives .rm B1,
   as in groff, where the C loses it (Phase 7.4, chunk 5, #1b). The
   text lines, which troff -z doesn't write, are
   those troff -a writes, checked by hand, and so is .pc's character:
   % at first, the first character of its argument, and none (IMP) with
   no argument.

   The documents:

     a.tr:
     .do xflag 3
     .warn
     .de AA
     aa text
     ..
     .ds S1 one
     .rn S1 S2
     .tm S2=\*(S2 S1=\*(S1|
     .rn nosuch xx
     .rn
     .rn S2
     .tm S2 after bare rn=\*(S2|
     .ds X1 x1
     .ds X2 x2
     .ds X3 x3
     .rm X1 X2 nosuch X3
     .tm rm=\*(X1\*(X2\*(X3|
     .rm
     .de R1
     r1 text
     ..
     .rn R1 ft
     .ft
     .rm ft
     .ft
     .rn rm remove
     .remove S2
     .tm S2=\*(S2|
     .rn remove rm
     .rm S2
     .als B1 AA
     .als B2 B1
     .rm AA
     .B1
     .B2
     .rm B1
     .B2
     .rm B2
     .B2
     .als
     .als C1
     .als C1 nosuch
     .ds W1 w
     .watch W1 nosuchw
     .ds W1 w2
     .rn W1 W3
     .als W4 W3
     .rm W3
     .rm W4
     .ds nosuchw made
     .unwatch nosuchw
     .ds nosuchw again
     .watch
     .watch longname
     .ds longname x
     .tm end

     b.tr:
     .do xflag 3
     .warn
     .ds S abcdef
     .chop S
     .tm chop=\*S|
     .ds E
     .chop E
     .tm chop empty=\*E|
     .chop
     .chop nosuch
     .ds T abcdefgh
     .substring T 1 3
     .tm 1 3=\*T|
     .ds T abcdefgh
     .substring T 2
     .tm 2=\*T|
     .ds T abcdefgh
     .substring T -3
     .tm -3=\*T|
     .ds T abcdefgh
     .substring T 5 2
     .tm 5 2=\*T|
     .ds T abcdefgh
     .substring T -1 -2
     .tm -1 -2=\*T|
     .ds T abcdefgh
     .substring T 20
     .tm 20=\*T|
     .ds T abcdefgh
     .substring T -20 -30
     .tm -20 -30=\*T|
     .ds T abcdefgh
     .substring T 3 100
     .tm 3 100=\*T|
     .substring T
     .substring
     .substring nosuch 1
     .tm T=\*T|
     .ds T abcdefgh
     .als TA T
     .substring TA 1 2
     .tm T=\*T| TA=\*(TA|
     .de M
     line one
     line two
     ..
     .chop M
     .M
     next text
     .length L abcdef
     .tm L=\nL
     .length L "  quoted lead
     .tm L=\nL
     .length L ""
     .tm L=\nL
     .length L
     .tm L=\nL
     .length L \*S\nL\\x
     .tm L=\nL
     .length L a\
     .tm L=\nL
     .length
     .ds I hello world hello
     .index N I world
     .tm N=\nN
     .index N I hello
     .tm N=\nN
     .index N I nothere
     .tm N=\nN
     .nr N 5
     .index N I
     .tm N=\nN
     .nr N 5
     .index N I "
     .tm N=\nN
     .index N I "o w
     .tm N=\nN
     .ds K aaab
     .index N K aab
     .tm N=\nN
     .ds K ababc
     .index N K abc
     .tm N=\nN
     .nr N 5
     .index N nosuch abc
     .tm N=\nN
     .index N
     .index
     .tm N=\nN
     .ds Q abcdefgh
     .watch Q
     .watchlength 3
     .ds Q 123456789
     .chop Q
     .substring Q 1 3
     .watchlength -5
     .ds Q 12345
     .watchlength 20
     .ds Q 12345678901234567890123456789
     .watchlength x
     .ds Q 1234
     .watchlength
     .tm end

     c.tr:
     .pc ab
     .tm pc

     d.tr:
     .pc #
     .pc

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  UnixProcesses, C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, Str := TroffStrings;

CONST
  Scenarios = 4;
  Max = 4096;  (* a document's bytes *)

VAR
  started: BOOLEAN;  (* a text line has begun the first page *)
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

(* A character of a line: printable ASCII as itself, else ? *)
PROCEDURE Put(i: C.Tchar);
VAR j: INTEGER;
BEGIN
  j := C.Cbits(i);
  IF (j >= 20H) & (j < 7FH) & ~C.IsMot(i) THEN RoffOut.Char(CHR(j))
  ELSE RoffOut.Char("?")
  END
END Put;

(* The hooks *)

PROCEDURE RealPage(): INTEGER;
BEGIN
  IF started THEN RETURN 1 END;
  RETURN 0
END RealPage;

(* text: the line from TroffInput.ch to its newline *)
PROCEDURE Text;
VAR i: C.Tchar;
BEGIN
  started := TRUE;
  RoffOut.String("text: ");
  i := I.Getch();
  WHILE C.Cbits(i) # 0AH DO Put(i); i := I.Getch() END;
  RoffOut.Ln;
  I.nlflg := TRUE;
  E.SetNel  (* the line begun anew, as the line builder will *)
END Text;

(* The scenario k's file *)
PROCEDURE File(k: INTEGER; VAR s: ARRAY OF CHAR);
BEGIN
  CASE k OF
    1: COPY("a.tr", s)
  | 2: COPY("b.tr", s)
  | 3: COPY("c.tr", s)
  | 4: COPY("d.tr", s)
  END
END File;

(* A child: troff -z over scenario k's file, then .pc's character *)
PROCEDURE Child(k: INTEGER);
VAR name: ARRAY 16 OF CHAR;
BEGIN
  File(k, name);
  I.AddFile(name);
  T.text := Text;
  Ma.minus := 400; Ma.acute := 401; Ma.grave := 402; Ma.under := 403;
  I.Init("ps");
  E.env.lss := 12000;  (* devps's 12 points, as the layers above set it *)
  E.env.ll := 468000;  (* devps's 6.5i, as the layers above set it *)
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.String("pagech "); RoffOut.Int(Str.pagech); RoffOut.Ln;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".warn");
  Add(".de AA");
  Add("aa text");
  Add("..");
  Add(".ds S1 one");
  Add(".rn S1 S2");
  Add(".tm S2=\*(S2 S1=\*(S1|");
  Add(".rn nosuch xx");
  Add(".rn");
  Add(".rn S2");
  Add(".tm S2 after bare rn=\*(S2|");
  Add(".ds X1 x1");
  Add(".ds X2 x2");
  Add(".ds X3 x3");
  Add(".rm X1 X2 nosuch X3");
  Add(".tm rm=\*(X1\*(X2\*(X3|");
  Add(".rm");
  Add(".de R1");
  Add("r1 text");
  Add("..");
  Add(".rn R1 ft");
  Add(".ft");
  Add(".rm ft");
  Add(".ft");
  Add(".rn rm remove");
  Add(".remove S2");
  Add(".tm S2=\*(S2|");
  Add(".rn remove rm");
  Add(".rm S2");
  Add(".als B1 AA");
  Add(".als B2 B1");
  Add(".rm AA");
  Add(".B1");
  Add(".B2");
  Add(".rm B1");
  Add(".B2");
  Add(".rm B2");
  Add(".B2");
  Add(".als");
  Add(".als C1");
  Add(".als C1 nosuch");
  Add(".ds W1 w");
  Add(".watch W1 nosuchw");
  Add(".ds W1 w2");
  Add(".rn W1 W3");
  Add(".als W4 W3");
  Add(".rm W3");
  Add(".rm W4");
  Add(".ds nosuchw made");
  Add(".unwatch nosuchw");
  Add(".ds nosuchw again");
  Add(".watch");
  Add(".watch longname");
  Add(".ds longname x");
  Add(".tm end");
  Save("a.tr");
  Begin;
  Add(".do xflag 3");
  Add(".warn");
  Add(".ds S abcdef");
  Add(".chop S");
  Add(".tm chop=\*S|");
  Add(".ds E");
  Add(".chop E");
  Add(".tm chop empty=\*E|");
  Add(".chop");
  Add(".chop nosuch");
  Add(".ds T abcdefgh");
  Add(".substring T 1 3");
  Add(".tm 1 3=\*T|");
  Add(".ds T abcdefgh");
  Add(".substring T 2");
  Add(".tm 2=\*T|");
  Add(".ds T abcdefgh");
  Add(".substring T -3");
  Add(".tm -3=\*T|");
  Add(".ds T abcdefgh");
  Add(".substring T 5 2");
  Add(".tm 5 2=\*T|");
  Add(".ds T abcdefgh");
  Add(".substring T -1 -2");
  Add(".tm -1 -2=\*T|");
  Add(".ds T abcdefgh");
  Add(".substring T 20");
  Add(".tm 20=\*T|");
  Add(".ds T abcdefgh");
  Add(".substring T -20 -30");
  Add(".tm -20 -30=\*T|");
  Add(".ds T abcdefgh");
  Add(".substring T 3 100");
  Add(".tm 3 100=\*T|");
  Add(".substring T");
  Add(".substring");
  Add(".substring nosuch 1");
  Add(".tm T=\*T|");
  Add(".ds T abcdefgh");
  Add(".als TA T");
  Add(".substring TA 1 2");
  Add(".tm T=\*T| TA=\*(TA|");
  Add(".de M");
  Add("line one");
  Add("line two");
  Add("..");
  Add(".chop M");
  Add(".M");
  Add("next text");
  Add(".length L abcdef");
  Add(".tm L=\nL");
  Add(".length L %22  quoted lead");
  Add(".tm L=\nL");
  Add(".length L %22%22");
  Add(".tm L=\nL");
  Add(".length L");
  Add(".tm L=\nL");
  Add(".length L \*S\nL\\x");
  Add(".tm L=\nL");
  Add(".length L a\");
  Add(".tm L=\nL");
  Add(".length");
  Add(".ds I hello world hello");
  Add(".index N I world");
  Add(".tm N=\nN");
  Add(".index N I hello");
  Add(".tm N=\nN");
  Add(".index N I nothere");
  Add(".tm N=\nN");
  Add(".nr N 5");
  Add(".index N I");
  Add(".tm N=\nN");
  Add(".nr N 5");
  Add(".index N I %22");
  Add(".tm N=\nN");
  Add(".index N I %22o w");
  Add(".tm N=\nN");
  Add(".ds K aaab");
  Add(".index N K aab");
  Add(".tm N=\nN");
  Add(".ds K ababc");
  Add(".index N K abc");
  Add(".tm N=\nN");
  Add(".nr N 5");
  Add(".index N nosuch abc");
  Add(".tm N=\nN");
  Add(".index N");
  Add(".index");
  Add(".tm N=\nN");
  Add(".ds Q abcdefgh");
  Add(".watch Q");
  Add(".watchlength 3");
  Add(".ds Q 123456789");
  Add(".chop Q");
  Add(".substring Q 1 3");
  Add(".watchlength -5");
  Add(".ds Q 12345");
  Add(".watchlength 20");
  Add(".ds Q 12345678901234567890123456789");
  Add(".watchlength x");
  Add(".ds Q 1234");
  Add(".watchlength");
  Add(".tm end");
  Save("b.tr");
  Begin;
  Add(".pc ab");
  Add(".tm pc");
  Save("c.tr");
  Begin;
  Add(".pc #");
  Add(".pc");
  Save("d.tr")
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
  I.realpage := RealPage; started := FALSE;
  IF RoffArgs.count > 1 THEN
    arg := RoffArgs.Get(1);
    Child((ORD(arg[0]) - ORD("0")) * 10 + ORD(arg[1]) - ORD("0"))
  ELSE Parent
  END
END TroffStringsTest.

MODULE TroffTabsTest;
(* Tests of troff's tabs, leaders and fields, TroffTabs's setfield
   (through getch), .ta, .tc, .lc, .fc and the .tabs and .S registers:
   left, right and centred stops, relative stops and T's repeats,
   leaders with .lc and the fill characters of .tc (\( in their
   arguments is TroffGlyphsTest's), \t and \a, text past the last stop,
   tabs in no-fill text, in a macro, in another
   environment, at another size and font and in \w, fields with no
   pad, with one to eleven, with no end on the line and wider than
   their stop, "zero field width.", and a motion past 23 bits with -x.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-09), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's, with the reference's program name made
   "troff", apart from these, checked by hand:

   - a.tr: a relative stop after an R stop is taken from the stop's
     distance, where the C adds the R bit too and ends the table there
     (Phase 7.5, chunk 4, #1b); and .ta 1i T, a T with nothing after
     it, repeats nothing, where the C reads an array's entry it never
     set (decision 11).
   - f.tr and n.tr: a field has no bound on its pads or its length,
     where the C stops reading it at 9 pads or 512 tchars and sets the
     rest as text, with "zero field width." (#2b).
   - m.tr: the text set at the stops of .ta 1i 2iR +1i (#1b).
   - n.tr: a right or centred tab's text has no bound either, where
     the C aligns only its first 509 tchars and sets the rest after
     them as text (#3b).

   \t and \a in text are set as nothing, as in the C and groff: they
   are not tabs and leaders in the C, getch giving them raw (a.tr, "Lead").

   The documents begin with .nh, since hyphenation is Phase 7.5,
   chunk 5's, and their words avoid the ligatures (fi, fl, ff), which
   are Phase 7.7's. Shown here with <tab> a tab ("%09" in Add),
   <leader> a leader ("%01") and "%22" a double quote:
     a.tr:
     .do xflag 3
     .nh
     .ta 1i 2iR 3iC
     A<tab>B<tab>C<tab>D
     .br
     open<tab>right<tab>centre<tab>last
     .br
     .tm tabs=\n[.tabs] S=\n(.S
     .ta 0.5i +0.5i +1i
     .tm tabs=\n[.tabs]
     x<tab>y<tab>z
     .br
     .lc .
     .ta 2i
     Lead<leader>Done \a x\ty
     .br
     .tc -
     Tab<tab>Pad
     .br
     .tc
     .nf
     no<tab>pad<tab>here
     .fi
     .ta 1i 2iR +1i 4iC +1i
     .tm tabs=\n[.tabs]
     .ta 1i T 1i
     .tm tabs=\n[.tabs]
     .ta 1i 1.5i T 0.5i 1i
     .tm tabs=\n[.tabs]
     .ta 1i T
     .tm tabs=\n[.tabs]
     .ta 1i T 0 1i
     .tm tabs=\n[.tabs]
     .ta
     .tm tabs=\n[.tabs]
     .ta 1i 2i x 3i
     .tm tabs=\n[.tabs]

     f.tr:
     .nh
     .ll 5i
     .fc # ^
     .ta 2i 4i
     #^lent#<tab>next
     .br
     #right^#
     .br
     #^mid^#
     .br
     #a^b^c#x
     .br
     #a^b^c^d^e^f^g^h^i#
     .br
     #a^b^c^d^e^f^g^h^i^j#
     .br
     #a^b^c^d^e^f^g^h^i^j^k#
     .br
     #a long piece of text that is wider than the stop is, by far#
     .br
     #no end on this line
     next line
     .br
     .fc #
     #pad me out#
     .br
     .fc
     #not a mark#
     .br
     .ta
     .fc #
     #zero#
     .br

     l.tr:
     .nh
     .ll 6i
     .ta 3iR
     Chapter One<leader>iv
     .br
     .lc _
     .ta 1i 3iC 5iR
     Start<leader>Middle<leader>End
     .br
     .tc =
     Start<tab>Mid<tab>End
     .br
     .lc
     .tc
     .ta 1i
     too<tab>many<tab>tabs<tab>here
     .br
     Way past the stop for this text<tab>then
     .br
     .de XX
     A<tab>B<tab>C
     ..
     .ta 0.5i 1i
     .XX
     .br
     .ev 1
     .ll 6i
     .ta 2i
     In env 1<tab>here
     .br
     .ev
     Back<tab>here
     .br
     words and words and words and more<tab>tab<tab>in<tab>set text that goes on past the end of the line and wraps
     .br
     .ps 14
     .ta 1.5i 3iR
     Big<tab>size<tab>right
     .br
     .ps 10
     .ft B
     .lc =
     Bold<leader>leader
     .br
     .ft R
     \w'a<tab>b' \n(.w
     .br

     m.tr:
     .do xflag 3
     .nh
     .ll 200i
     .ta 150i
     far<tab>away
     .br
     .ta 1i 2iR +1i
     a<tab>b<tab>c<tab>d
     .br
     .fc \h'1i'
     x\h'1i'y
     .br
     .fc @ @
     @a b@
     .br
     .fc @
     .tm fc
     .ta 1i
     @a b@ \n(.w
     .br
     .ta 1i 2i
     .nf
     <tab>a<tab>b\c
     <tab>c
     .fi
     .tc .
     .ta 2i
     dots<tab>done
     .br
     .tc *
     bul<tab>lets
     .br

     n.tr: a field of 650 characters, and right and centred tabs'
     text of 500 and 600, made by Documents:
     .nh
     .ll 7i
     .fc # ^
     .ta 6i
     #ab c ab c ab c ab c ...  c ^end#
     .br
     After it.
     .ta 6iR
     x<tab>ab c ab c ...  c end      (100 times "ab c ")
     .br
     x<tab>ab c ab c ...  c end      (120 times)
     .br
     .ta 3iC
     x<tab>ab c ab c ...  c end      (120 times)
     .br

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Tb := TroffTabs, Hy := TroffHyph, G := TroffGlyphs;

CONST
  Scenarios = 5;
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
    1: COPY("a.tr", s)
  | 2: COPY("f.tr", s)
  | 3: COPY("l.tr", s)
  | 4: COPY("m.tr", s)
  | 5: COPY("n.tr", s)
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
  O.Init; Dt.Init; L.Init; Fi.Init; Tb.Init; Hy.Init; G.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents, written to the working directory *)
PROCEDURE Documents;
VAR i: INTEGER;
BEGIN
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ta 1i 2iR 3iC");
  Add("A%09B%09C%09D");
  Add(".br");
  Add("open%09right%09centre%09last");
  Add(".br");
  Add(".tm tabs=\n[.tabs] S=\n(.S");
  Add(".ta 0.5i +0.5i +1i");
  Add(".tm tabs=\n[.tabs]");
  Add("x%09y%09z");
  Add(".br");
  Add(".lc .");
  Add(".ta 2i");
  Add("Lead%01Done \a x\ty");
  Add(".br");
  Add(".tc -");
  Add("Tab%09Pad");
  Add(".br");
  Add(".tc");
  Add(".nf");
  Add("no%09pad%09here");
  Add(".fi");
  Add(".ta 1i 2iR +1i 4iC +1i");
  Add(".tm tabs=\n[.tabs]");
  Add(".ta 1i T 1i");
  Add(".tm tabs=\n[.tabs]");
  Add(".ta 1i 1.5i T 0.5i 1i");
  Add(".tm tabs=\n[.tabs]");
  Add(".ta 1i T");
  Add(".tm tabs=\n[.tabs]");
  Add(".ta 1i T 0 1i");
  Add(".tm tabs=\n[.tabs]");
  Add(".ta");
  Add(".tm tabs=\n[.tabs]");
  Add(".ta 1i 2i x 3i");
  Add(".tm tabs=\n[.tabs]");
  Save("a.tr");
  Begin;
  Add(".nh");
  Add(".ll 5i");
  Add(".fc # ^");
  Add(".ta 2i 4i");
  Add("#^lent#%09next");
  Add(".br");
  Add("#right^#");
  Add(".br");
  Add("#^mid^#");
  Add(".br");
  Add("#a^b^c#x");
  Add(".br");
  Add("#a^b^c^d^e^f^g^h^i#");
  Add(".br");
  Add("#a^b^c^d^e^f^g^h^i^j#");
  Add(".br");
  Add("#a^b^c^d^e^f^g^h^i^j^k#");
  Add(".br");
  Add("#a long piece of text that is wider than the stop is, by far#");
  Add(".br");
  Add("#no end on this line");
  Add("next line");
  Add(".br");
  Add(".fc #");
  Add("#pad me out#");
  Add(".br");
  Add(".fc");
  Add("#not a mark#");
  Add(".br");
  Add(".ta");
  Add(".fc #");
  Add("#zero#");
  Add(".br");
  Save("f.tr");
  Begin;
  Add(".nh");
  Add(".ll 6i");
  Add(".ta 3iR");
  Add("Chapter One%01iv");
  Add(".br");
  Add(".lc _");
  Add(".ta 1i 3iC 5iR");
  Add("Start%01Middle%01End");
  Add(".br");
  Add(".tc =");
  Add("Start%09Mid%09End");
  Add(".br");
  Add(".lc");
  Add(".tc");
  Add(".ta 1i");
  Add("too%09many%09tabs%09here");
  Add(".br");
  Add("Way past the stop for this text%09then");
  Add(".br");
  Add(".de XX");
  Add("A%09B%09C");
  Add("..");
  Add(".ta 0.5i 1i");
  Add(".XX");
  Add(".br");
  Add(".ev 1");
  Add(".ll 6i");
  Add(".ta 2i");
  Add("In env 1%09here");
  Add(".br");
  Add(".ev");
  Add("Back%09here");
  Add(".br");
  Add("words and words and words and more%09tab%09in%09set text that goes on past the end of the line and wraps");
  Add(".br");
  Add(".ps 14");
  Add(".ta 1.5i 3iR");
  Add("Big%09size%09right");
  Add(".br");
  Add(".ps 10");
  Add(".ft B");
  Add(".lc =");
  Add("Bold%01leader");
  Add(".br");
  Add(".ft R");
  Add("\w'a%09b' \n(.w");
  Add(".br");
  Save("l.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 200i");
  Add(".ta 150i");
  Add("far%09away");
  Add(".br");
  Add(".ta 1i 2iR +1i");
  Add("a%09b%09c%09d");
  Add(".br");
  Add(".fc \h'1i'");
  Add("x\h'1i'y");
  Add(".br");
  Add(".fc @ @");
  Add("@a b@");
  Add(".br");
  Add(".fc @");
  Add(".tm fc");
  Add(".ta 1i");
  Add("@a b@ \n(.w");
  Add(".br");
  Add(".ta 1i 2i");
  Add(".nf");
  Add("%09a%09b\c");
  Add("%09c");
  Add(".fi");
  Add(".tc .");
  Add(".ta 2i");
  Add("dots%09done");
  Add(".br");
  Add(".tc *");
  Add("bul%09lets");
  Add(".br");
  Save("m.tr");
  Begin;
  Add(".nh");
  Add(".ll 7i");
  Add(".fc # ^");
  Add(".ta 6i");
  Add0("#");
  FOR i := 1 TO 130 DO Add0("ab c ") END;
  Add("%5Eend#");
  Add(".br");
  Add("After it.");
  Add(".ta 6iR");
  Add0("x%09"); FOR i := 1 TO 100 DO Add0("ab c ") END; Add("end");
  Add(".br");
  Add0("x%09"); FOR i := 1 TO 120 DO Add0("ab c ") END; Add("end");
  Add(".br");
  Add(".ta 3iC");
  Add0("x%09"); FOR i := 1 TO 120 DO Add0("ab c ") END; Add("end");
  Add(".br");
  Save("n.tr");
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
END TroffTabsTest.

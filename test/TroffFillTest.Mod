MODULE TroffFillTest;
(* Tests of troff's filling and adjusting, TroffLine's text, getword,
   movword, storeword and tbreak, and TroffFill's requests: .ad (and
   .ad p's .j), .na, .ce, .rj, .ti, .in, .ll, .lt at their bounds and
   with the warnings of -w range, .brp, .brnl, .brpnl, .spreadwarn, .it,
   .itc, .ul, .cu, .uf, the five character classes and their registers,
   sentence ends, spaces that begin a line (lss, lsn), \c, \%, \p, \~
   and unpaddable spaces, a word that can't be broken, .ls in filled
   text, .ex and .ab with a line pending, and TroffWidth's .ss and
   .minss, with -x and without it.

   Each scenario is run as a child, which reads its file as troff does,
   through TroffMain.Run, with devps's fonts from the build tree. Its
   expected output, messages and statuses are the reference troff's
   (191015-2e9b0c6, on atla, 2026-12-09), troff -F../lib/poroff/doctools/font
   with each scenario's file in C.UTF-8, run in build/test so that its
   font paths are the test's, with the reference's program name made
   "troff", apart from the user's choices, checked by hand: j.tr's
   status, 1 where the reference's is 0 (.ab, Phase 7.4, chunk 4, #1b);
   a negative .ss or .minss ignored, with -w range's warning, where the
   C keeps its low seven bits (k.tr and k2.tr, Phase 7.5, chunk 3,
   #1b); and .brnl or .brpnl with a bad number keeping its own value,
   where the C takes .brpnl's (e.tr, #2b).

   The documents begin with .nh, since hyphenation is Phase 7.5,
   chunk 5's, and their words avoid the ligatures (fi, fl, ff), which
   are Phase 7.7's ("%22" a double quote):

     a.tr:
     .nh
     .ll 3i
     Now is the time for all good men to come to the aid of their party.
     Now is the time for all good men to come to the aid of their party.
     .tm k=\n(.k j=\n(.j n=\n(.n kc=\n[.kc]
     .br
     .ad l
     Now is the time for all good men to come to the aid of their party.
     .br
     .ad r
     Now is the time for all good men to come to the aid of their party.
     .br
     .ad c
     Now is the time for all good men to come to the aid of their party.
     .tm j=\n(.j
     .br
     .na
     Now is the time for all good men to come to the aid of their party.
     .br
     .ad b
     .ti 0.5i
     Indented opening line of text with words that run on and on to the end.
     .in 1i
     Text with an indent that goes on and on and on past the end of the line.
     .tm in=\n[.in] i=\n(.i
     .in
     Back at the left.
     .ll 2i
     Shorter lines now, set ragged and right, still going on.

     b.tr:
     .do xflag 3
     .nh
     .ll 3i
     .ce 2
     centered one
     centered two
     not centered, but set with the text after it
     .tm ce=\n[.ce]
     .br
     .ce
     .tm ce=\n[.ce]
     just one
     .rj 2
     right one
     right two
     .tm rj=\n[.rj]
     left again and set
     with more words.
     .br
     .ce 3
     one
     .ce 0
     two three
     .br
     .ad r
     Right adjusted text set to the right margin with words going on.
     .tm j=\n(.j
     .ad 3
     .tm j=\n(.j
     .ad 0
     .tm j=\n(.j
     .ad p
     .tm j=\n(.j
     .ad
     .tm j=\n(.j
     .na
     .tm j=\n(.j
     .ad
     .tm j=\n(.j

     c.tr:
     .do xflag 3
     .nh
     .ll 4i
     End of a sentence.  Next one? Yes! Colon: and on.
     Sentence ends here.
     Next line.
     Quote end."
     Starred.*
     Paren.)
     Not.x end
     .tm s=\n[.sentchar] t=\n[.transchar] b=\n[.breakchar] n=\n[.nhychar] c=\n[.connectchar]
     .sentchar ;
     .transchar ]
     .breakchar /
     .nhychar +
     .connectchar :
     .tm s=\n[.sentchar] t=\n[.transchar] b=\n[.breakchar] n=\n[.nhychar] c=\n[.connectchar]
     Now; this.
     Then.
     And]; here
     .br
     .sentchar
     .transchar
     .breakchar
     .nhychar
     .connectchar
     .tm s=\n[.sentchar] t=\n[.transchar] b=\n[.breakchar] n=\n[.nhychar] c=\n[.connectchar]
     End.
     Next.
     .sentchar .? !
     .tm s=\n[.sentchar]

     d.tr:
     .do xflag 3
     .nh
     .ll 3i
        Leading spaces begin this line.
     More text to go after it and set.
     
     After an empty line.
     .tm lss=\n[lss] lsn=\n[lsn]
     Some words\c
     joined to these, and one\c
     .tm kc=\n[.kc] k=\n(.k
     more.
     Long\%word with a hy\%phen point and breakable-word-with-dashes-in-it--and more dashes-here.
     Averyveryveryverylongwordthatcannotbebrokenanywhereatallinthisline here.
     .br
     .tm x=\n(.x y=\n(.y k=\n(.k

     e.tr:
     .do xflag 3
     .nh
     .ll 3i
     Words before a break with .brp, spread out
     .brp
     and words after it.
     More words and more words and more words.
     .brnl 2
     .tm brnl=\n[.brnl]
     one two
     three four
     nine ten
     seven
     .br
     .brpnl 1
     .tm brpnl=\n[.brpnl]
     An opening line of many words that goes on past the end of a line, and on.
     Second.
     .br
     .brnl
     .tm brnl=\n[.brnl]
     .brnl x
     .tm brnl=\n[.brnl] brpnl=\n[.brpnl]
     .brpnl 3
     .brnl x
     .tm brnl=\n[.brnl] brpnl=\n[.brpnl]
     .brpnl x
     .tm brnl=\n[.brnl] brpnl=\n[.brpnl]
     .brnl 0
     .spreadwarn 0.5m
     .ll 2i
     Short words ab cd ef gh ij kl mn op qr st uv wx yz Averylongwordhere ab.
     .spreadwarn
     More short words ab cd ef gh ij kl mn op qr st uv wx yz Averylongwordhere ab.
     .spreadwarn
     .spreadwarn
     Even more words ab cd ef gh ij kl mn op qr st uv wx yz Averylongwordhere ab.
     .br

     f.tr:
     .nh
     .ll 3i
     .de TT
     .tm trap at \\n(.c
     ..
     .it 2 TT
     line one
     line two
     line three
     line four
     .ul 2
     under lined words
     and more
     and plain ones.
     .cu
     continuous under
     .cu 0
     not.
     .uf B
     .ul
     bold now
     .uf
     .ul
     italic.
     .uf S
     .uf XX
     .ul
     .tm f=\n(.f
     x
     .itc 1 TT
     a\c
     b
     c
     .it
     .tm done

     g.tr:
     .do xflag 3
     .nh
     .warn 68
     .tm warn=\n[.warn]
     .ll 1i
     Averyveryverylongwordthatcannotbebroken here.
     .ad l
     Averyveryverylongwordthatcannotbebroken here.
     .ad b
     .in 2i
     .ll 1i
     .ti 3i
     .in
     .ll 3i
     .in 10i
     .tm in=\n[.in]
     .in 0
     .ti -1i
     .tm in=\n[.in]
     .ti
     .ll -10i
     .tm l=\n(.l
     .lt 2i
     .tm lt=\n[.lt]
     .lt
     .tm lt=\n[.lt]
     .lt -5i
     .tm lt=\n[.lt]
     .ll 3i
     text
     .in +0.5i
     indented
     .ll
     .tm l=\n(.l
     .in
     .tm i=\n(.i
     .ll
     .tm l=\n(.l

     h.tr:
     .do xflag 3
     .nh
     .ll 3i
     .ss 12 6
     Two  spaces between, and a sentence.  Next one.
     Unpaddable\ space\ here and stretch\~able\~spaces too, with more words.
     Spread \p
     this line.
     .in 0.5i
     .tm in=\n[.in] i=\n(.i
     words waiting
     .in 1i
     .tm in=\n[.in] i=\n(.i
     more after the indent.
     .ss 12
     .ls 2
     Double spaced lines in text mode with enough words to need two lines here.
     .ls 1
     .ad c
     Centered by adjusting, and long enough that it needs two lines of it.
     .ad b
     .rj 1
     right?
     .ce 1
     .brp
     .ti 1i
     .ti 0.2i
     temp
     a last word at the end\c

     i.tr:
     .nh
     .ll 3i
     Text in a pending line
     .ex

     j.tr:
     .nh
     .ll 2i
     Some text and a pending word
     .ab stop

     k.tr:
     .do xflag 3
     .nh
     .ll 2.5i
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     .ss 20 30
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     Wide spaces here.  And a sentence after it.
     .br
     .minss 8
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     Shrinking the spaces in a line that is a little too long to stay as one.
     .br
     .ss 6
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     .minss 4
     .minss
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     .ss 0
     .ss
     .ss x
     .ss -5
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     .warn 64
     .ss -5
     .ss 20 -3
     .minss -4
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     .ss 12 40
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]
     End.  Of it all, with words to set.
     .ss 12 x
     .tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]

     k2.tr:
     .nh
     .ll 2.5i
     .ss 20 30
     Wide spaces here.  And a sentence after it.
     .br
     .minss 8
     Shrinking the spaces in a line that is a little too long to stay as one.
     .br
     .ss 6
     .minss 4
     .minss
     Narrow spaces in this line of words.
     .br
     .ss 0
     .ss x
     .ss -5
     Now spaces after the odd values.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffOut, RoffDiag, RoffArgs, RoffStrings, UnixFiles, UnixErrors,
  TroffTypeset,
  UnixProcesses, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, T := TroffMain, W := TroffWidth, O := TroffOut, Dt := TroffDitOut,
  L := TroffLine, Fi := TroffFill, Hy := TroffHyph, G := TroffGlyphs;

CONST
  Scenarios = 12;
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
  | 7: COPY("g.tr", s)
  | 8: COPY("h.tr", s)
  | 9: COPY("i.tr", s)
  | 10: COPY("j.tr", s)
  | 11: COPY("k.tr", s)
  | 12: COPY("k2.tr", s)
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
  O.Init; Dt.Init; L.Init; Fi.Init; Hy.Init; G.Init;
  E.Start;  (* the environments made from env, as init does *)
  T.Run;
  RoffOut.Flush;
  RoffDiag.Exit(I.error)
END Child;

(* The documents *)
PROCEDURE Documents;
BEGIN
  Begin;
  Add(".nh");
  Add(".ll 3i");
  Add("Now is the time for all good men to come to the aid of their party.");
  Add("Now is the time for all good men to come to the aid of their party.");
  Add(".tm k=\n(.k j=\n(.j n=\n(.n kc=\n[.kc]");
  Add(".br");
  Add(".ad l");
  Add("Now is the time for all good men to come to the aid of their party.");
  Add(".br");
  Add(".ad r");
  Add("Now is the time for all good men to come to the aid of their party.");
  Add(".br");
  Add(".ad c");
  Add("Now is the time for all good men to come to the aid of their party.");
  Add(".tm j=\n(.j");
  Add(".br");
  Add(".na");
  Add("Now is the time for all good men to come to the aid of their party.");
  Add(".br");
  Add(".ad b");
  Add(".ti 0.5i");
  Add("Indented opening line of text with words that run on and on to the end.");
  Add(".in 1i");
  Add("Text with an indent that goes on and on and on past the end of the line.");
  Add(".tm in=\n[.in] i=\n(.i");
  Add(".in");
  Add("Back at the left.");
  Add(".ll 2i");
  Add("Shorter lines now, set ragged and right, still going on.");
  Save("a.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 3i");
  Add(".ce 2");
  Add("centered one");
  Add("centered two");
  Add("not centered, but set with the text after it");
  Add(".tm ce=\n[.ce]");
  Add(".br");
  Add(".ce");
  Add(".tm ce=\n[.ce]");
  Add("just one");
  Add(".rj 2");
  Add("right one");
  Add("right two");
  Add(".tm rj=\n[.rj]");
  Add("left again and set");
  Add("with more words.");
  Add(".br");
  Add(".ce 3");
  Add("one");
  Add(".ce 0");
  Add("two three");
  Add(".br");
  Add(".ad r");
  Add("Right adjusted text set to the right margin with words going on.");
  Add(".tm j=\n(.j");
  Add(".ad 3");
  Add(".tm j=\n(.j");
  Add(".ad 0");
  Add(".tm j=\n(.j");
  Add(".ad p");
  Add(".tm j=\n(.j");
  Add(".ad");
  Add(".tm j=\n(.j");
  Add(".na");
  Add(".tm j=\n(.j");
  Add(".ad");
  Add(".tm j=\n(.j");
  Save("b.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 4i");
  Add("End of a sentence.  Next one? Yes! Colon: and on.");
  Add("Sentence ends here.");
  Add("Next line.");
  Add("Quote end.%22");
  Add("Starred.*");
  Add("Paren.)");
  Add("Not.x end");
  Add(".tm s=\n[.sentchar] t=\n[.transchar] b=\n[.breakchar] n=\n[.nhychar] c=\n[.connectchar]");
  Add(".sentchar ;");
  Add(".transchar ]");
  Add(".breakchar /");
  Add(".nhychar +");
  Add(".connectchar :");
  Add(".tm s=\n[.sentchar] t=\n[.transchar] b=\n[.breakchar] n=\n[.nhychar] c=\n[.connectchar]");
  Add("Now; this.");
  Add("Then.");
  Add("And]; here");
  Add(".br");
  Add(".sentchar");
  Add(".transchar");
  Add(".breakchar");
  Add(".nhychar");
  Add(".connectchar");
  Add(".tm s=\n[.sentchar] t=\n[.transchar] b=\n[.breakchar] n=\n[.nhychar] c=\n[.connectchar]");
  Add("End.");
  Add("Next.");
  Add(".sentchar .? !");
  Add(".tm s=\n[.sentchar]");
  Save("c.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 3i");
  Add("   Leading spaces begin this line.");
  Add("More text to go after it and set.");
  Add("");
  Add("After an empty line.");
  Add(".tm lss=\n[lss] lsn=\n[lsn]");
  Add("Some words\c");
  Add("joined to these, and one\c");
  Add(".tm kc=\n[.kc] k=\n(.k");
  Add("more.");
  Add("Long\%25word with a hy\%25phen point and breakable-word-with-dashes-in-it--and more dashes-here.");
  Add("Averyveryveryverylongwordthatcannotbebrokenanywhereatallinthisline here.");
  Add(".br");
  Add(".tm x=\n(.x y=\n(.y k=\n(.k");
  Save("d.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 3i");
  Add("Words before a break with .brp, spread out");
  Add(".brp");
  Add("and words after it.");
  Add("More words and more words and more words.");
  Add(".brnl 2");
  Add(".tm brnl=\n[.brnl]");
  Add("one two");
  Add("three four");
  Add("nine ten");
  Add("seven");
  Add(".br");
  Add(".brpnl 1");
  Add(".tm brpnl=\n[.brpnl]");
  Add("An opening line of many words that goes on past the end of a line, and on.");
  Add("Second.");
  Add(".br");
  Add(".brnl");
  Add(".tm brnl=\n[.brnl]");
  Add(".brnl x");
  Add(".tm brnl=\n[.brnl] brpnl=\n[.brpnl]");
  Add(".brpnl 3");
  Add(".brnl x");
  Add(".tm brnl=\n[.brnl] brpnl=\n[.brpnl]");
  Add(".brpnl x");
  Add(".tm brnl=\n[.brnl] brpnl=\n[.brpnl]");
  Add(".brnl 0");
  Add(".spreadwarn 0.5m");
  Add(".ll 2i");
  Add("Short words ab cd ef gh ij kl mn op qr st uv wx yz Averylongwordhere ab.");
  Add(".spreadwarn");
  Add("More short words ab cd ef gh ij kl mn op qr st uv wx yz Averylongwordhere ab.");
  Add(".spreadwarn");
  Add(".spreadwarn");
  Add("Even more words ab cd ef gh ij kl mn op qr st uv wx yz Averylongwordhere ab.");
  Add(".br");
  Save("e.tr");
  Begin;
  Add(".nh");
  Add(".ll 3i");
  Add(".de TT");
  Add(".tm trap at \\n(.c");
  Add("..");
  Add(".it 2 TT");
  Add("line one");
  Add("line two");
  Add("line three");
  Add("line four");
  Add(".ul 2");
  Add("under lined words");
  Add("and more");
  Add("and plain ones.");
  Add(".cu");
  Add("continuous under");
  Add(".cu 0");
  Add("not.");
  Add(".uf B");
  Add(".ul");
  Add("bold now");
  Add(".uf");
  Add(".ul");
  Add("italic.");
  Add(".uf S");
  Add(".uf XX");
  Add(".ul");
  Add(".tm f=\n(.f");
  Add("x");
  Add(".itc 1 TT");
  Add("a\c");
  Add("b");
  Add("c");
  Add(".it");
  Add(".tm done");
  Save("f.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".warn 68");
  Add(".tm warn=\n[.warn]");
  Add(".ll 1i");
  Add("Averyveryverylongwordthatcannotbebroken here.");
  Add(".ad l");
  Add("Averyveryverylongwordthatcannotbebroken here.");
  Add(".ad b");
  Add(".in 2i");
  Add(".ll 1i");
  Add(".ti 3i");
  Add(".in");
  Add(".ll 3i");
  Add(".in 10i");
  Add(".tm in=\n[.in]");
  Add(".in 0");
  Add(".ti -1i");
  Add(".tm in=\n[.in]");
  Add(".ti");
  Add(".ll -10i");
  Add(".tm l=\n(.l");
  Add(".lt 2i");
  Add(".tm lt=\n[.lt]");
  Add(".lt");
  Add(".tm lt=\n[.lt]");
  Add(".lt -5i");
  Add(".tm lt=\n[.lt]");
  Add(".ll 3i");
  Add("text");
  Add(".in +0.5i");
  Add("indented");
  Add(".ll");
  Add(".tm l=\n(.l");
  Add(".in");
  Add(".tm i=\n(.i");
  Add(".ll");
  Add(".tm l=\n(.l");
  Save("g.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 3i");
  Add(".ss 12 6");
  Add("Two  spaces between, and a sentence.  Next one.");
  Add("Unpaddable\ space\ here and stretch\~able\~spaces too, with more words.");
  Add("Spread \p");
  Add("this line.");
  Add(".in 0.5i");
  Add(".tm in=\n[.in] i=\n(.i");
  Add("words waiting");
  Add(".in 1i");
  Add(".tm in=\n[.in] i=\n(.i");
  Add("more after the indent.");
  Add(".ss 12");
  Add(".ls 2");
  Add("Double spaced lines in text mode with enough words to need two lines here.");
  Add(".ls 1");
  Add(".ad c");
  Add("Centered by adjusting, and long enough that it needs two lines of it.");
  Add(".ad b");
  Add(".rj 1");
  Add("right?");
  Add(".ce 1");
  Add(".brp");
  Add(".ti 1i");
  Add(".ti 0.2i");
  Add("temp");
  Add("a last word at the end\c");
  Save("h.tr");
  Begin;
  Add(".nh");
  Add(".ll 3i");
  Add("Text in a pending line");
  Add(".ex");
  Save("i.tr");
  Begin;
  Add(".nh");
  Add(".ll 2i");
  Add("Some text and a pending word");
  Add(".ab stop");
  Save("j.tr");
  Begin;
  Add(".do xflag 3");
  Add(".nh");
  Add(".ll 2.5i");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add(".ss 20 30");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add("Wide spaces here.  And a sentence after it.");
  Add(".br");
  Add(".minss 8");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add("Shrinking the spaces in a line that is a little too long to stay as one.");
  Add(".br");
  Add(".ss 6");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add(".minss 4");
  Add(".minss");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add(".ss 0");
  Add(".ss");
  Add(".ss x");
  Add(".ss -5");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add(".warn 64");
  Add(".ss -5");
  Add(".ss 20 -3");
  Add(".minss -4");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add(".ss 12 40");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Add("End.  Of it all, with words to set.");
  Add(".ss 12 x");
  Add(".tm ss=\n[.ss] sss=\n[.sss] minss=\n[.minss]");
  Save("k.tr");
  Begin;
  Add(".nh");
  Add(".ll 2.5i");
  Add(".ss 20 30");
  Add("Wide spaces here.  And a sentence after it.");
  Add(".br");
  Add(".minss 8");
  Add("Shrinking the spaces in a line that is a little too long to stay as one.");
  Add(".br");
  Add(".ss 6");
  Add(".minss 4");
  Add(".minss");
  Add("Narrow spaces in this line of words.");
  Add(".br");
  Add(".ss 0");
  Add(".ss x");
  Add(".ss -5");
  Add("Now spaces after the odd values.");
  Save("k2.tr");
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
END TroffFillTest.

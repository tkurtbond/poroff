MODULE PicLexDumpTest;
(* Tests of PicLex, PicInput, PicFor and PicMain's getdata against the
   C (Phase 11.1, chunk 1): the documents in test/pic/lex, their tokens
   printed by PicDump as tools/piclexdump, the C oracle, prints them.
   The oracle is upstream's pic with its parser replaced by a loop that
   prints them; tools/mkpiclexdump builds it, runs it as PicDump runs
   each document, and writes PicLexDumpTest.expected and .errors, with
   eprint's fixes in the C, as PicInput has them (decision 11).
   PicLexFixTest has the documents that make the C fail otherwise.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT PicDump;

BEGIN
  PicDump.Add("basic.pic", FALSE); PicDump.Add("words.pic", FALSE);
  PicDump.Add("strings.pic", FALSE); PicDump.Add("long.pic", FALSE);
  PicDump.Add("macros.pic", FALSE); PicDump.Add("copy.pic", FALSE);
  PicDump.Add("control.pic", TRUE); PicDump.Add("lf.pic", FALSE);
  PicDump.Add("nul.pic", FALSE); PicDump.Add("high.pic", FALSE);
  PicDump.Add("noend.pic", FALSE); PicDump.Add("junk.pic", FALSE);
  PicDump.Add("empty.pic", FALSE); PicDump.Add("more.pic", FALSE);
  PicDump.Add("include.pic", FALSE); PicDump.Add("macros2.pic", FALSE);
  PicDump.Add("psmissing.pic", FALSE); PicDump.Add("expand.pic", FALSE);
  PicDump.Add("lexerr.pic", FALSE); PicDump.AddDebug("debug.pic", 1);
  PicDump.AddDebug("debug.pic", 2);
  PicDump.Main("../../test/pic/lex/")
END PicLexDumpTest.

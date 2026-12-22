MODULE PicLexFixTest;
(* Tests of what PicLex, PicInput, PicFor and PicMain's getdata fix in
   the C (decision 11; Phase 11.1, chunk 1): the documents in
   test/pic/fix, on which the reference pic (191015-2e9b0c6, on Fedora)
   crashes, writes past a buffer or reads what it never set. Their
   tokens are printed by PicDump, as PicLexDumpTest's are; the expected
   output is poroff's, checked by hand against what the C does up to
   its failure (docs/user/differences.md).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT PicDump;

BEGIN
  PicDump.Add("endfor.pic", FALSE); PicDump.Add("escapes.pic", FALSE);
  PicDump.Add("deep.pic", FALSE); PicDump.Add("psnoname.pic", FALSE);
  PicDump.Add("lfnonum.pic", FALSE);
  PicDump.Main("../../test/pic/fix/")
END PicLexFixTest.

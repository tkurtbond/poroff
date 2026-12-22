MODULE GrapLexFixTest;
(* Tests of what GrapLex, GrapInput, GrapFor and GrapMain's getdata fix
   in the C (decision 11; Phase 12.1, chunk 1): the documents in
   test/grap/fix, on which the reference grap (191015-2e9b0c6, on Fedora)
   crashes, writes past a table or stops at a fixed bound that poroff
   doesn't have. Their tokens are printed by GrapDump, as
   GrapLexDumpTest's are; the expected output is poroff's, checked by
   hand against what the C does up to its failure
   (docs/user/differences.md).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT GrapDump;

BEGIN
  GrapDump.Main("../../test/grap/fix/", "../../test/grap/fix/scenarios")
END GrapLexFixTest.

MODULE GrapLexDumpTest;
(* Tests of GrapLex, GrapInput and GrapMain's getdata against the C
   (Phase 12.1, chunk 1): the documents in test/grap/lex, run as its
   file scenarios lists them, their tokens printed by GrapDump as
   tools/graplexdump, the C oracle, prints them. The oracle is
   upstream's grap with its parser replaced by a loop that prints them;
   tools/mkgraplexdump builds it, runs each scenario as GrapDump runs
   it, and writes GrapLexDumpTest.expected and .errors, with the C's
   memory bugs fixed and the user's choices made in it, as GrapInput
   and GrapLex make them.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT GrapDump;

BEGIN
  GrapDump.Main("../../test/grap/lex/", "../../test/grap/lex/scenarios")
END GrapLexDumpTest.

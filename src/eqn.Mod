MODULE eqn;
(* eqn: troff's preprocessor for mathematics. The command is
   EqnMain's, which neqn's main module shares (PLAN.md, Phase 10.1,
   chunk 3, #3a).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT EqnMain;

BEGIN
  EqnMain.Main(FALSE)
END eqn.

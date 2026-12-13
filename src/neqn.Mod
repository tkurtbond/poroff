MODULE neqn;
(* neqn: nroff's preprocessor for mathematics, eqn for terminals, in
   half-lines and one font. The command is EqnMain's, which eqn's main
   module shares (PLAN.md, Phase 10.1, chunk 3, #3a).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT EqnMain;

BEGIN
  EqnMain.Main(TRUE)
END neqn.

MODULE troff;
(* troff: the typesetter's formatter. The command is TroffCmd's, which
   nroff's main module shares (PLAN.md, Phase 9.1, #2b).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffHeap, TroffCmd;

BEGIN
  TroffCmd.Main(FALSE)
END troff.

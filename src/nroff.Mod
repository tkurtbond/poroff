MODULE nroff;
(* nroff: the formatter for terminals and line printers. The command
   is TroffCmd's, which troff's main module shares (PLAN.md, Phase
   9.1, #2b).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffHeap, TroffCmd;

BEGIN
  TroffCmd.Main(TRUE)
END nroff.

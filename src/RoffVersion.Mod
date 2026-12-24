MODULE RoffVersion;
(* RoffVersion: poroff's version, which troff and nroff print for -V.
   `make set-version` writes it, and the makefile's `dist` reads it from
   here, so the CONST must stay on one line.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

CONST
  Version* = "0.1.0";

END RoffVersion.

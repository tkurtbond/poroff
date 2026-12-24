MODULE pm;
(*
 * Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.
 *
 * Derived from Plan 9 source code published at the 9fans list by Rob Pike,
 * <http://lists.cse.psu.edu/archives/9fans/2002-February/015773.html>
 *
 * Copyright (C) 2003, Lucent Technologies Inc. and others.
 * All Rights Reserved.
 *
 * Distributed under the terms of the Lucent Public License Version 1.02.
 *)
(*	from "page.cc	1.4 (gritter) 10/30/05" *)
(*
 * Translated from C++ to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* pm: the page maker of -mpm, troff's ditroff made into pages with
   floating figures and two-column parts, as -mpm's .pi pipes it.

   Ported from heirloom-doctools' mpm/page.cc's main, at 2e9b0c6,
   under its licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE).

   pm [-dN] [-mN] [-cN] [-w] [file ...]

   -dN sets the debugging bits (none, or 0, sets them all), -mN the
   fullness in percent below which a page is not stretched, -cN the
   tolerance in percent for dividing two columns, and -w turns on the
   warnings. Each file, or standard input with none or for "-", is
   paged on its own.

   What differs from the C (PLAN.md, Phase 16.2, chunk 2):
   - An option it doesn't know is an error, "bad option -z", status 1
     (the user's #6b); the C skipped it. A bare "-" names standard input
     and ends the options; the C took it as an option and skipped it.
   - A second "-" reads what is left of standard input, nothing; the C
     read a FILE it had closed (decision 11). *)

IMPORT RoffArgs, RoffDiag, RoffInput, RoffOut, RoffReals,
  S := RoffStrings, UnixErrors, P := PmSlug, Pg := PmPage;

(* Pages the whole of r: conv *)
PROCEDURE Conv(r: RoffInput.Reader);
  VAR buf: S.String; n: LONGINT;
BEGIN
  IF RoffInput.IsDirectory(r) THEN  (* read as the C reads one: nothing *)
    NEW(buf, 1); n := 0
  ELSE
    RoffInput.ReadAll(r, buf, n)
  END;
  P.SetInput(buf, n);
  Pg.Conv
END Conv;

PROCEDURE Main;
  VAR name, a: S.String; i: INTEGER; j: LONGINT;
    r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  name := RoffArgs.Get(0);
  RoffDiag.SetName(name^); P.SetName(name^);
  i := 1;
  LOOP
    IF i >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(i);
    IF (a[0] # "-") OR (a[1] = 0X) THEN EXIT END;
    j := 2;
    CASE a[1] OF
    | "d":
      P.dbg := S.Atoi(a^, 2);
      IF P.dbg = 0 THEN P.dbg := -1 END
    | "m":
      Pg.minfull := 0.01D0 * RoffReals.Strtod(a^, j)
    | "c":
      Pg.coltol := 0.01D0 * RoffReals.Strtod(a^, j)
    | "w":
      P.wantwarn := TRUE
    ELSE
      RoffDiag.Begin; RoffDiag.String("bad option "); RoffDiag.String(a^);
      RoffDiag.Ln; RoffDiag.End; RoffDiag.Exit(1)
    END;
    INC(i)
  END;
  IF i >= RoffArgs.count THEN
    Conv(RoffInput.OpenStdin("-"))
  ELSE
    WHILE i < RoffArgs.count DO
      a := RoffArgs.Get(i);
      IF S.Equal(a^, "-") THEN
        r := RoffInput.OpenStdin("-")
      ELSIF ~RoffInput.Open(a^, r, err) THEN
        P.Msg("can't open "); P.MsgStr(a^); P.MsgChar(0AX); P.Fatal
      END;
      Conv(r);
      RoffInput.Close(r);
      INC(i)
    END
  END;
  RoffOut.Flush;
  RoffDiag.Exit(0)
END Main;

BEGIN
  Main
END pm.

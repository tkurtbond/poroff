MODULE GrapMath;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapMath: the functions of grap's expressions (log, exp, sqrt, the
   power, sin, cos, atan2, rand, int and the remainder), and the
   logarithms of its log scales, with the errno glibc's libm sets,
   which grap's messages read (errcheck, input.c, and perror's line
   after an error). It is PicMath's, but for grap's errno and its
   rand(), which is in double.

   Ported from heirloom-doctools' grap/grap.y (expr's actions),
   grap/grap.h (Log10, Exp, Sqrt, logit) and grap/input.c (errcheck)
   at 2e9b0c6, under their licence, the Lucent
   Public License 1.02 (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)grap.y	1.3 (gritter) 10/18/05
	Sccsid @(#)grap.h	1.5 (gritter) 12/5/05
	Sccsid @(#)input.c	1.7 (gritter) 12/25/06

   errno is set here as glibc sets it, on every host, since the BSDs'
   libm sets none: so a message reads the same everywhere. It is left
   set, as the C leaves it, and a later errcheck, or an error's perror
   line, reads it.

   random() is glibc's, seeded with 1 (the C never seeds it), so rand()
   gives the same numbers on every host (RoffRandom).

   A double outside a long's range, an infinity or a NaN, which the C
   converts to a long with undefined behaviour, gives the long x86-64
   gives (its lowest), and a remainder by -1 is 0, where the C's traps
   (decision 11). *)

IMPORT GrapInput, RoffReals, RoffRandom, RoffStrings, UnixErrors;

CONST
  EDOM = 33;  (* the same on every host *)

VAR
  ERANGE: INTEGER;

PROCEDURE ["C", "log10"] CLog10(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "log"] CLog(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "exp"] CExp(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "sqrt"] CSqrt(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "pow"] CPow(x, y: LONGREAL): LONGREAL;
PROCEDURE ["C", "sin"] CSin(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "cos"] CCos(x: LONGREAL): LONGREAL;
PROCEDURE ["C", "atan2"] CAtan2(y, x: LONGREAL): LONGREAL;
PROCEDURE ["C", "floor"] CFloor(x: LONGREAL): LONGREAL;

PROCEDURE IsNan(x: LONGREAL): BOOLEAN;
BEGIN
  RETURN x # x
END IsNan;

PROCEDURE IsInf(x: LONGREAL): BOOLEAN;
BEGIN
  RETURN ~IsNan(x) & (x - x # 0)
END IsInf;

PROCEDURE Finite(x: LONGREAL): BOOLEAN;
BEGIN
  RETURN x - x = 0
END Finite;

(* errcheck: a warning if errno says the last function failed *)
PROCEDURE ErrCheck(x: LONGREAL; s-: ARRAY OF CHAR): LONGREAL;
VAR m: RoffStrings.String;
BEGIN
  IF GrapInput.errno = EDOM THEN
    GrapInput.errno := 0;
    m := RoffStrings.Concat(s, " argument out of domain");
    GrapInput.Warning(m^)
  ELSIF GrapInput.errno = ERANGE THEN
    GrapInput.errno := 0;
    m := RoffStrings.Concat(s, " result out of range");
    GrapInput.Warning(m^)
  END;
  RETURN x
END ErrCheck;

(* the errno of a result r of a finite x that overflowed or
   underflowed to 0 *)
PROCEDURE Range(x, r: LONGREAL);
BEGIN
  IF Finite(x) & (IsInf(r) OR (r = 0)) THEN GrapInput.errno := ERANGE END
END Range;

(* log(x), base 10 *)
PROCEDURE Log*(x: LONGREAL): LONGREAL;
BEGIN
  IF x < 0 THEN GrapInput.errno := EDOM
  ELSIF x = 0 THEN GrapInput.errno := ERANGE
  END;
  RETURN ErrCheck(CLog10(x), "log")
END Log;

(* Exp(x * log(10.0)): exp(x), base 10 *)
PROCEDURE Exp*(x: LONGREAL): LONGREAL;
VAR y, z: LONGREAL;
BEGIN
  y := RoffReals.Double(x * CLog(10.0D0)); z := CExp(y);
  IF Finite(y) & (IsInf(z) OR (z = 0)) THEN GrapInput.errno := ERANGE END;
  RETURN ErrCheck(z, "exp")
END Exp;

PROCEDURE Sqrt*(x: LONGREAL): LONGREAL;
BEGIN
  IF x < 0 THEN GrapInput.errno := EDOM END;
  RETURN ErrCheck(CSqrt(x), "sqrt")
END Sqrt;

(* sqrt(x), with no errno, for the program's own roots *)
PROCEDURE Root*(x: LONGREAL): LONGREAL;
BEGIN
  RETURN CSqrt(x)
END Root;

(* x to the y; its errno is left for a later errcheck *)
PROCEDURE Pow*(x, y: LONGREAL): LONGREAL;
VAR z: LONGREAL;
BEGIN
  z := CPow(x, y);
  IF Finite(x) & Finite(y) THEN
    IF (x < 0) & (CFloor(y) # y) THEN GrapInput.errno := EDOM
    ELSIF (x = 0) & (y < 0) THEN GrapInput.errno := ERANGE
    ELSIF IsInf(z) OR (z = 0) & (x # 0) THEN GrapInput.errno := ERANGE
    END
  END;
  RETURN z
END Pow;

PROCEDURE Sin*(x: LONGREAL): LONGREAL;
BEGIN
  IF IsInf(x) THEN GrapInput.errno := EDOM END;
  RETURN CSin(x)
END Sin;

PROCEDURE Cos*(x: LONGREAL): LONGREAL;
BEGIN
  IF IsInf(x) THEN GrapInput.errno := EDOM END;
  RETURN CCos(x)
END Cos;

PROCEDURE Atan2*(y, x: LONGREAL): LONGREAL;
BEGIN
  RETURN CAtan2(y, x)
END Atan2;

(* (long) x: truncated, x86-64's lowest long if it is out of range *)
PROCEDURE Long*(x: LONGREAL): HUGEINT;
BEGIN
  IF (x > -9.2233720368547758D18) & (x < 9.2233720368547758D18) THEN
    IF x < 0 THEN RETURN -ENTIER(-x) ELSE RETURN ENTIER(x) END
  END;
  RETURN MIN(HUGEINT)
END Long;

(* (int) x: truncated, x86's lowest int if it is out of range *)
PROCEDURE Int*(x: LONGREAL): INTEGER;
BEGIN
  IF (x > -2147483649.0D0) & (x < 2147483648.0D0) THEN
    IF x < 0 THEN RETURN -SHORT(ENTIER(-x)) ELSE RETURN SHORT(ENTIER(x)) END
  END;
  RETURN MIN(INTEGER)
END Int;

(* (long) a % (long) b, b not 0, truncated toward 0 *)
PROCEDURE Rem*(a, b: HUGEINT): HUGEINT;
VAR m: HUGEINT;
BEGIN
  IF b = -1 THEN RETURN 0 END;
  m := ABS(a) MOD ABS(b);
  IF a < 0 THEN m := -m END;
  RETURN m
END Rem;

(* rand(): (double) random() / RAND_MAX *)
PROCEDURE Rand*(): LONGREAL;
VAR f, m: LONGREAL; n: INTEGER;
BEGIN
  n := RoffRandom.Random(); f := n; n := RoffRandom.RandMax; m := n;
  RETURN RoffReals.Double(f / m)
END Rand;

(* logit: log10(x), with no errcheck, for a log scale's values; its
   errno is left, as the C's is, for a later message *)
PROCEDURE LogIt*(x: LONGREAL): LONGREAL;
BEGIN
  IF x < 0 THEN GrapInput.errno := EDOM
  ELSIF x = 0 THEN GrapInput.errno := ERANGE
  END;
  RETURN CLog10(x)
END LogIt;

(* pow(10, x), with its errno, for a log scale's ends *)
PROCEDURE Pow10*(x: LONGREAL): LONGREAL;
BEGIN
  RETURN Pow(10.0D0, x)
END Pow10;

BEGIN
  ERANGE := UnixErrors.ERANGE
END GrapMath.

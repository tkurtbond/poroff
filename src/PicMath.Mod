MODULE PicMath;
(* PicMath: the functions of pic's expressions (log, exp, sqrt, the
   power, sin, cos, atan2, rand, int and the remainder), with the
   errno glibc's libm sets, which pic's messages read (errcheck,
   input.c, and perror's line after an error).

   Ported from heirloom-doctools' pic/picy.y (expr's actions) and
   pic/input.c (errcheck) at 2e9b0c6, under their licence, the Lucent
   Public License 1.02 (LICENSE.d/LUCENT.LICENSE). Their header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)picy.y	1.4 (gritter) 11/28/05
	Sccsid @(#)input.c	1.15 (gritter) 12/5/05

   errno is set here as glibc sets it, on every host, since the BSDs'
   libm sets none: so a message reads the same everywhere. It is left
   set, as the C leaves it, and a later errcheck, or an error's perror
   line, reads it.

   random() is glibc's, seeded with 1 (the C never seeds it), so rand()
   gives the same numbers on every host.

   A double outside a long's range, an infinity or a NaN, which the C
   converts to a long with undefined behaviour, gives the long x86-64
   gives (its lowest), and a remainder by -1 is 0, where the C's traps
   (decision 11). *)

IMPORT PicInput, RoffReals, RoffStrings, UnixErrors;

CONST
  EDOM = 33;  (* the same on every host *)
  RandMax = 2147483647;  (* glibc's RAND_MAX *)

VAR
  r: ARRAY 31 OF HUGEINT;  (* random()'s state, int32_t's *)
  rf, rr: INTEGER;  (* its front and rear, as glibc's fptr and rptr *)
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
  IF PicInput.errno = EDOM THEN
    PicInput.errno := 0;
    m := RoffStrings.Concat(s, " argument out of domain");
    PicInput.Warning(m^)
  ELSIF PicInput.errno = ERANGE THEN
    PicInput.errno := 0;
    m := RoffStrings.Concat(s, " result out of range");
    PicInput.Warning(m^)
  END;
  RETURN x
END ErrCheck;

(* the errno of a result r of a finite x that overflowed or
   underflowed to 0 *)
PROCEDURE Range(x, r: LONGREAL);
BEGIN
  IF Finite(x) & (IsInf(r) OR (r = 0)) THEN PicInput.errno := ERANGE END
END Range;

(* log(x), base 10 *)
PROCEDURE Log*(x: LONGREAL): LONGREAL;
BEGIN
  IF x < 0 THEN PicInput.errno := EDOM
  ELSIF x = 0 THEN PicInput.errno := ERANGE
  END;
  RETURN ErrCheck(CLog10(x), "log")
END Log;

(* exp(x), base 10: exp(x * log(10)) *)
PROCEDURE Exp*(x: LONGREAL): LONGREAL;
VAR y, z: LONGREAL;
BEGIN
  y := RoffReals.Double(x * CLog(10.0D0)); z := CExp(y);
  IF Finite(y) & (IsInf(z) OR (z = 0)) THEN PicInput.errno := ERANGE END;
  RETURN ErrCheck(z, "exp")
END Exp;

PROCEDURE Sqrt*(x: LONGREAL): LONGREAL;
BEGIN
  IF x < 0 THEN PicInput.errno := EDOM END;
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
    IF (x < 0) & (CFloor(y) # y) THEN PicInput.errno := EDOM
    ELSIF (x = 0) & (y < 0) THEN PicInput.errno := ERANGE
    ELSIF IsInf(z) OR (z = 0) & (x # 0) THEN PicInput.errno := ERANGE
    END
  END;
  RETURN z
END Pow;

PROCEDURE Sin*(x: LONGREAL): LONGREAL;
BEGIN
  IF IsInf(x) THEN PicInput.errno := EDOM END;
  RETURN CSin(x)
END Sin;

PROCEDURE Cos*(x: LONGREAL): LONGREAL;
BEGIN
  IF IsInf(x) THEN PicInput.errno := EDOM END;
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

(* glibc's random(), seeded with 1: TYPE_3, its additive feedback
   generator, r[i] = r[i-3] + r[i-31], its first 310 numbers thrown
   away, each number the sum less its lowest bit *)
PROCEDURE Random(): INTEGER;
VAR v: HUGEINT;
BEGIN
  v := (r[rf] + r[rr]) MOD 100000000H;  (* as uint32_t *)
  IF v >= 80000000H THEN r[rf] := v - 100000000H ELSE r[rf] := v END;
  rf := (rf + 1) MOD 31; rr := (rr + 1) MOD 31;
  RETURN SHORT(v DIV 2)
END Random;

(* rand(): (float) random() / RAND_MAX, in float *)
PROCEDURE Rand*(): LONGREAL;
VAR f, m: REAL; n: INTEGER;
BEGIN
  n := Random(); f := n; n := RandMax; m := n;
  RETURN RoffReals.Single(f / m)
END Rand;

PROCEDURE Seed;
VAR i, n: INTEGER; word, hi, lo: HUGEINT;
BEGIN
  r[0] := 1; word := 1;
  FOR i := 1 TO 30 DO
    (* 16807 * word % 2147483647, by Schrage's method as glibc does *)
    hi := word DIV 127773; lo := word MOD 127773;
    word := 16807 * lo - 2836 * hi;
    IF word < 0 THEN word := word + 2147483647 END;
    r[i] := word
  END;
  rf := 3; rr := 0;
  FOR i := 1 TO 310 DO n := Random() END
END Seed;

BEGIN
  ERANGE := UnixErrors.ERANGE;
  Seed
END PicMath.

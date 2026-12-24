MODULE EqnLayout;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* EqnLayout: eqn's layout, the boxes made of other boxes: over, sqrt,
   sub and sup, integrals, from and to, left and right, piles, matrices,
   diacriticals and the local motions.

   Ported from heirloom-doctools' eqn/over.c (boverb), eqn/sqrt.c,
   eqn/shift.c (bshiftb, shift, shift2), eqn/integral.c (integral,
   setintegral), eqn/fromto.c, eqn/paren.c (paren, brack), eqn/pile.c
   (lpile), eqn/matrix.c (column, matrix), eqn/diacrit.c and eqn/move.c,
   at 2e9b0c6, both troff's side of them and NEQN's, under their
   licence, the Regents of the University of California's
   (LICENSE.d/BERKELEY.LICENSE). Their headers:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "over.c	1.4	05/06/02 SMI"	 SVr4.0 1.1

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)over.c	1.5 (gritter) 10/19/06

	Changes Copyright (c) 2014 Carsten Kunze (carsten.kunze at arcor.de)

   Each action gives the box it makes, the C's yyval.token, as its
   result. Heights, bases and sizes are C floats, each operation
   rounded to a float (Single), as on SSE; shift2's sizes effps and
   effps2 are ints, as the C's are.

   neqn (EqnIo.neqn) measures in half-lines of 20 units (VERT(1)), its
   heights and bases C ints: they are kept in the same REALs, which
   hold them exactly, and the actions whose arithmetic differs (over,
   sqrt, sub and sup, left and right, diacriticals, motions) have
   their own procedures here, N and the name, in INTEGERs, dividing
   as C does (Quot). The rest differ only in a constant or in writing
   a distance in units (EqnIo.Dist) and a height as an int
   (EqnIo.Height).

   What it fixes (decision 11): paren writes a delimiter it has no
   bracket for with "%s" of the int holding it, so one that is not
   ASCII (a negative signed char) writes its byte, three bytes FFH
   and whatever follows on the stack up to a 0. matrix's columns of
   unequal lengths (below).

   What it changes (the user's #1b and #2b, 2026-12-13): the C stacks
   a delimiter's first byte alone; here a delimiter that begins with
   a byte outside ASCII is its whole UTF-8 character (#1b), and one
   that begins with "\" is the whole troff escape (#2b), so
   the escape for alpha stacks alphas, not backslashes. *)

IMPORT EqnIo, EqnBox, EqnTables, RoffReals;

CONST
  Rom = EqnIo.Rom;

TYPE
  Ints = POINTER TO ARRAY OF INTEGER;

VAR
  col: Ints;  (* matrix's columns, where each begins in lp *)
  val: Ints;  (* their piles *)

(* --- each C float operation, rounded to a float --- *)

PROCEDURE S(x: REAL): REAL;
BEGIN RETURN RoffReals.Single(x)
END S;

(* max, the C's macro *)
PROCEDURE Max(x, y: REAL): REAL;
BEGIN
  IF x > y THEN RETURN x ELSE RETURN y END
END Max;

PROCEDURE Grow(VAR a: Ints);
  VAR b: Ints; i: LONGINT;
BEGIN
  NEW(b, 2 * LEN(a^));
  FOR i := 0 TO LEN(a^) - 1 DO b[i] := a[i] END;
  a := b
END Grow;

(* --- printf's pieces --- *)

PROCEDURE Str(s-: ARRAY OF CHAR);
BEGIN EqnIo.Str(s)
END Str;

PROCEDURE Int(n: LONGINT);
BEGIN EqnIo.Int(n)
END Int;

PROCEDURE Real(x: REAL);
BEGIN EqnIo.Real(x)
END Real;

PROCEDURE Ln;
BEGIN EqnIo.Ln
END Ln;

(* \s and a size, as tsize gives it *)
PROCEDURE Size(x: REAL);
  VAR t: EqnIo.String;
BEGIN
  t := EqnIo.Tsize(x); Str("\s"); Str(t^)
END Size;

(* "\n(" n "u", a register's value in units *)
PROCEDURE Reg(n: INTEGER);
BEGIN
  Str("\n("); Int(n); Str("u")
END Reg;

(* --- neqn's integers --- *)

(* C's "/" on ints, which truncates toward 0, where DIV floors *)
PROCEDURE Quot(x, y: LONGINT): LONGINT;
BEGIN
  IF (x < 0) = (y < 0) THEN RETURN ABS(x) DIV ABS(y)
  ELSE RETURN -(ABS(x) DIV ABS(y))
  END
END Quot;

(* a box's height and base, neqn's ints *)
PROCEDURE Ht(p: INTEGER): LONGINT;
BEGIN RETURN ENTIER(EqnIo.eht[p])
END Ht;

PROCEDURE Bs(p: INTEGER): LONGINT;
BEGIN RETURN ENTIER(EqnIo.ebase[p])
END Bs;

PROCEDURE IMax(x, y: LONGINT): LONGINT;
BEGIN
  IF x > y THEN RETURN x ELSE RETURN y END
END IMax;

(* "%du", a distance in units *)
PROCEDURE U(n: LONGINT);
BEGIN Int(n); Str("u")
END U;

(* --- over --- *)

(* neqn's boverb: a half-line between, the rule as wide as the wider *)
PROCEDURE NOver(p1, p2: INTEGER): INTEGER;
  VAR treg: INTEGER; h, b, d: LONGINT;
BEGIN
  treg := EqnIo.Oalloc();
  d := 20;
  h := Ht(p1) + Ht(p2);
  b := Ht(p2) - d;
  IF EqnIo.dbg THEN
    Str(".	b:bob: S"); Int(p1); Str(" <- S"); Int(p1); Str(" over S"); Int(p2);
    Str("; b="); Int(b); Str(", h="); Int(h); Ln
  END;
  EqnIo.Nrwid(p1, EqnIo.ps, p1);
  EqnIo.Nrwid(p2, EqnIo.ps, p2);
  Str(".nr "); Int(treg); Str(" \n("); Int(p1); Ln;
  Str(".if \n("); Int(p2); Str(">\n("); Int(treg); Str(" .nr "); Int(treg);
  Str(" \n("); Int(p2); Ln;
  Str(".ds "); Int(p1); Str(" \v'"); U(Ht(p2) - Bs(p2) - d);
  Str("'\h'\n("); Int(treg); Str("u-\n("); Int(p2); Str("u/2u'\*(");
  Int(p2); Str("\"); Ln;
  Str("\h'-\n("); Int(p2); Str("u-\n("); Int(p1); Str("u/2u'\v'");
  U(-Ht(p2) + Bs(p2) - Bs(p1)); Str("'\*("); Int(p1); Str("\"); Ln;
  Str("\h'-\n("); Int(treg); Str("u-\n("); Int(p1); Str("u-2u/2u'\v'");
  U(Bs(p1)); Str("'\l'\n("); Int(treg); Str("u'\v'"); U(d); Str("'"); Ln;
  EqnIo.ebase[p1] := b;
  EqnIo.eht[p1] := h;
  EqnIo.lfont[p1] := 0; EqnIo.rfont[p1] := 0;
  EqnIo.Ofree(p2);
  EqnIo.Ofree(treg);
  RETURN p1
END NOver;

(* boverb: p1 over p2, centred, with a rule between *)
PROCEDURE Over*(p1, p2: INTEGER): INTEGER;
  VAR treg: INTEGER; h, b, d: REAL;
BEGIN
  IF EqnIo.neqn THEN RETURN NOver(p1, p2) END;
  treg := EqnIo.Oalloc();
  d := EqnIo.Em(0.3, EqnIo.ps);
  h := S(S(EqnIo.eht[p1] + EqnIo.eht[p2]) + d);
  b := S(EqnIo.eht[p2] - d);
  IF EqnIo.dbg THEN
    Str(".	b:bob: S"); Int(p1); Str(" <- S"); Int(p1); Str(" over S"); Int(p2);
    Str("; b="); Real(b); Str(", h="); Real(h); Ln
  END;
  EqnIo.Nrwid(p1, EqnIo.ps, p1);
  EqnIo.Nrwid(p2, EqnIo.ps, p2);
  Str(".nr "); Int(treg); Str(" \n("); Int(p1); Ln;
  Str(".if \n("); Int(p2); Str(">\n("); Int(treg); Str(" .nr "); Int(treg);
  Str(" \n("); Int(p2); Ln;
  Str(".nr "); Int(treg); Str(" \n("); Int(treg); Str("+");
  Size(EqnIo.Effps(EqnIo.ps)); Str(".5m\s0"); Ln;
  Str(".ds "); Int(p1); Str(" \v'");
  Real(S(S(EqnIo.eht[p2] - EqnIo.ebase[p2]) - d));
  Str("p'\h'"); Reg(treg); Str("-"); Reg(p2); Str("/2u'\*("); Int(p2);
  Str("\"); Ln;
  Str("\h'-"); Reg(p2); Str("-"); Reg(p1); Str("/2u'\v'");
  Real(-S(S(S(EqnIo.eht[p2] - EqnIo.ebase[p2]) + d) + EqnIo.ebase[p1]));
  Str("p'\*("); Int(p1); Str("\"); Ln;
  Str("\h'-"); Reg(treg); Str("-"); Reg(p1); Str("/2u+.1m'\v'");
  Real(S(EqnIo.ebase[p1] + d)); Str("p'\l'"); Reg(treg); Str("-.2m'\h'.1m'\v'");
  Real(d); Str("p'"); Ln;
  EqnIo.ebase[p1] := b;
  EqnIo.eht[p1] := h;
  EqnIo.lfont[p1] := 0; EqnIo.rfont[p1] := 0;
  EqnIo.Ofree(p2);
  EqnIo.Ofree(treg);
  RETURN p1
END Over;

(* --- sqrt --- *)

(* neqn's sqrt: a "\" and a line up the box's height, a rule over it *)
PROCEDURE NSqrt(p2: INTEGER): INTEGER;
BEGIN
  EqnIo.Nrwid(p2, EqnIo.ps, p2);
  Str(".ds "); Int(p2); Str(" \v'"); U(Bs(p2)); Str("'\e\L'"); U(-Ht(p2));
  Str("'\l'\n("); Int(p2); Str("u'");
  Str("\v'"); U(Ht(p2) - Bs(p2)); Str("'\h'-\n("); Int(p2); Str("u'\*(");
  Int(p2); Ln;
  EqnIo.eht[p2] := Ht(p2) + 20;
  IF EqnIo.dbg THEN
    Str(".	sqrt: S"); Int(p2); Str(" <- S"); Int(p2); Str(";b=");
    Int(Bs(p2)); Str(", h="); Int(Ht(p2)); Ln
  END;
  RETURN p2
END NSqrt;

(* sqrt: p2 under a radical sign as tall as it, at a whole size *)
PROCEDURE Sqrt*(p2: INTEGER): INTEGER;
  VAR nps: REAL;
BEGIN
  IF EqnIo.neqn THEN RETURN NSqrt(p2) END;
  nps := EqnIo.Trunc(EqnIo.Effps(S(S(EqnIo.eht[p2] * 9) / 10)));
  EqnIo.eht[p2] := EqnIo.Em(1.2, nps);
  IF EqnIo.dbg THEN
    Str(".	sqrt: S"); Int(p2); Str(" <- S"); Int(p2); Str(";b=");
    Real(EqnIo.ebase[p2]); Str(", h="); Real(EqnIo.eht[p2]); Ln
  END;
  IF EqnBox.IsItal(EqnIo.rfont[p2]) THEN
    Str(".as "); Int(p2); Str(" \|"); Ln
  END;
  EqnIo.Nrwid(p2, EqnIo.ps, p2);
  Str(".ds "); Int(p2); Str(" \v'"); Real(EqnIo.ebase[p2]); Str("p'");
  Size(nps); Str("\v'-.2m'\(sr\l'"); Reg(p2); Str("\(rn'\v'.2m'");
  Size(EqnIo.ps);
  Str("\v'"); Real(-EqnIo.ebase[p2]); Str("p'\h'-"); Reg(p2); Str("'\*(");
  Int(p2); Ln;
  EqnIo.lfont[p2] := Rom;
  RETURN p2
END Sqrt;

(* --- sub and sup --- *)

(* neqn's bshiftb: a half-line down or up, at the same size. The C
   leaves ps as shift made it, a size smaller, and keeps p1's right
   font, and so does this *)
PROCEDURE NBshiftb(p1, dir, p2: INTEGER): INTEGER;
  VAR shval, d1, h1, b1, h2, b2: LONGINT;
BEGIN
  h1 := Ht(p1); b1 := Bs(p1);
  h2 := Ht(p2); b2 := Bs(p2);
  d1 := 20;
  IF dir = EqnTables.SUB THEN
    shval := -d1 + h2 - b2;
    IF d1 + b1 > h2 THEN shval := b1 - b2 END;  (* move little sub down *)
    EqnIo.ebase[p1] := b1 + IMax(0, h2 - b1 - d1);
    EqnIo.eht[p1] := h1 + IMax(0, h2 - b1 - d1)
  ELSE
    EqnIo.ebase[p1] := b1;
    shval := -20 - b2;
    IF 20 + h2 < h1 - b1 THEN  (* raise little super *)
      shval := -(h1 - b1) + h2 - b2 - d1
    END;
    EqnIo.eht[p1] := h1 + IMax(0, h2 - 20)
  END;
  IF EqnIo.dbg THEN
    Str(".	b:b shift b: S"); Int(p1); Str(" <- S"); Int(p1); Str(" vert ");
    Int(shval); Str(" S"); Int(p2); Str(" vert "); Int(-shval);
    Str("; b="); Int(Bs(p1)); Str(", h="); Int(Ht(p1)); Ln
  END;
  Str(".as "); Int(p1); Str(" \v'"); U(shval); Str("'\*("); Int(p2);
  Str("\v'"); U(-shval); Str("'"); Ln;
  EqnIo.Ofree(p2);
  RETURN p1
END NBshiftb;

(* bshiftb: p2 a subscript (dir SUB) or superscript of p1, a size
   smaller *)
PROCEDURE Bshiftb*(p1, dir, p2: INTEGER): INTEGER;
  VAR shval, d1, h1, b1, h2, b2, diffps, effps, effps2, up: REAL;
    sh1, sh2: ARRAY 4 OF CHAR; t: EqnIo.String;
BEGIN
  IF EqnIo.neqn THEN RETURN NBshiftb(p1, dir, p2) END;
  h1 := EqnIo.eht[p1];
  b1 := EqnIo.ebase[p1];
  h2 := EqnIo.eht[p2];
  b2 := EqnIo.ebase[p2];
  effps := EqnIo.Effps(EqnIo.ps);
  effps2 := EqnIo.Effps(S(EqnIo.ps + EqnIo.deltaps));
  diffps := EqnIo.deltaps;
  sh1 := ""; sh2 := "";
  IF dir = EqnTables.SUB THEN
    (* top 1/2m above bottom of main box *)
    d1 := EqnIo.Em(0.5, effps2);
    shval := S(S(-d1 + h2) - b2);
    IF S(d1 + b1) > h2 THEN shval := S(b1 - b2) END;  (* move little sub down *)
    EqnIo.ebase[p1] := S(b1 + Max(0, S(S(h2 - b1) - d1)));
    EqnIo.eht[p1] := S(h1 + Max(0, S(S(h2 - b1) - d1)));
    IF EqnBox.IsItal(EqnIo.rfont[p1]) & EqnBox.IsRom(EqnIo.lfont[p2]) THEN
      sh1 := "\|"
    END;
    IF EqnBox.IsItal(EqnIo.rfont[p2]) THEN sh2 := "\|" END
  ELSE
    (* 4/10 up main box *)
    d1 := EqnIo.Em(0.2, effps);
    EqnIo.ebase[p1] := b1;
    up := S(S(4 * S(h1 - b1)) / 10);
    shval := S(-up - b2);
    IF S(up + h2) < S(h1 - b1) THEN  (* raise little super *)
      shval := S(S(S(-S(h1 - b1) + h2) - b2) - d1)
    END;
    EqnIo.eht[p1] := S(h1 + Max(0, S(h2 - S(S(6 * S(h1 - b1)) / 10))));
    IF EqnBox.IsItal(EqnIo.rfont[p1]) THEN sh1 := "\|" END;
    IF EqnBox.IsItal(EqnIo.rfont[p2]) THEN sh2 := "\|" END
  END;
  IF EqnIo.dbg THEN
    Str(".	b:b shift b: S"); Int(p1); Str(" <- S"); Int(p1); Str(" vert ");
    Real(shval); Str(" S"); Int(p2); Str(" vert "); Real(-shval);
    Str("; b="); Real(EqnIo.ebase[p1]); Str(", h="); Real(EqnIo.eht[p1]); Ln
  END;
  t := EqnIo.Tsize(diffps);
  Str(".as "); Int(p1); Str(" \v'"); Real(shval); Str("p'\s-");
  Str(t^); Str(sh1); Str("\*("); Int(p2); Str("\s+");
  Str(t^); Str(sh2); Str("\v'"); Real(-shval); Str("p'"); Ln;
  EqnIo.ps := S(EqnIo.ps + EqnIo.deltaps);
  IF EqnBox.IsItal(EqnIo.rfont[p2]) THEN EqnIo.rfont[p1] := 0
  ELSE EqnIo.rfont[p1] := EqnIo.rfont[p2]
  END;
  EqnIo.Ofree(p2);
  RETURN p1
END Bshiftb;

(* shift: sub or sup read, the size made smaller for what follows; the
   result is the token *)
PROCEDURE Shift*(p1: INTEGER): INTEGER;
BEGIN
  EqnIo.ps := S(EqnIo.ps - EqnIo.deltaps);
  IF EqnIo.dbg THEN
    Str(".	shift: "); Int(p1); Str(";ps="); Real(EqnIo.ps); Ln
  END;
  RETURN p1
END Shift;

(* neqn's shift2: a half-line down and up, at the same size *)
PROCEDURE NShift2(p1, p2, p3, treg: INTEGER): INTEGER;
  VAR effps: INTEGER; h1, h2, h3, b1, b2, b3, subsh, d1, d2, supsh: LONGINT;
BEGIN
  effps := EqnIo.Trunc(EqnIo.Effps(S(EqnIo.ps + EqnIo.deltaps)));
  h1 := Ht(p1); b1 := Bs(p1);
  h2 := Ht(p2); b2 := Bs(p2);
  h3 := Ht(p3); b3 := Bs(p3);
  d1 := 20;
  subsh := -d1 + h2 - b2;
  IF d1 + b1 > h2 THEN subsh := b1 - b2 END;  (* move little sub down *)
  supsh := -20 - b3;
  d2 := 20;
  IF 20 + h3 < h1 - b1 THEN supsh := -(h1 - b1) + (h3 - b3) - d2 END;
  EqnIo.eht[p1] := h1 + IMax(0, h3 - 20) + IMax(0, h2 - b1 - d1);
  EqnIo.ebase[p1] := b1 + IMax(0, h2 - b1 - d1);
  EqnIo.Nrwid(p2, effps, p2);
  EqnIo.Nrwid(p3, effps, p3);
  Str(".nr "); Int(treg); Str(" \n("); Int(p3); Ln;
  Str(".if \n("); Int(p2); Str(">\n("); Int(treg); Str(" .nr "); Int(treg);
  Str(" \n("); Int(p2); Ln;
  Str(".as "); Int(p1); Str(" \v'"); U(subsh); Str("'\*("); Int(p2);
  Str("\h'-\n("); Int(p2); Str("u'\v'"); U(-subsh + supsh); Str("'\"); Ln;
  Str("\*("); Int(p3); Str("\h'-\n("); Int(p3); Str("u+\n("); Int(treg);
  Str("u'\v'"); U(-supsh); Str("'"); Ln;
  EqnIo.ps := S(EqnIo.ps + EqnIo.deltaps);
  EqnIo.Ofree(p2); EqnIo.Ofree(p3); EqnIo.Ofree(treg);
  RETURN p1
END NShift2;

(* shift2: p2 a subscript and p3 a superscript of p1 *)
PROCEDURE Shift2*(p1, p2, p3: INTEGER): INTEGER;
  VAR effps, effps2, treg: INTEGER;
    h1, h2, h3, b1, b2, b3, subsh, d1, d2, supsh, up, below: REAL;
BEGIN
  treg := EqnIo.Oalloc();
  IF EqnIo.dbg THEN
    Str(".	shift2 s"); Int(p1); Str(" <- "); Int(p1); Str(" "); Int(p2);
    Str(" "); Int(p3); Ln
  END;
  IF EqnIo.neqn THEN RETURN NShift2(p1, p2, p3, treg) END;
  effps := EqnIo.Trunc(EqnIo.Effps(S(EqnIo.ps + EqnIo.deltaps)));
  h3 := S(S(EqnIo.eht[p3] * effps) / EqnIo.Effps(EqnIo.ps));
  EqnIo.eht[p3] := h3;
  EqnIo.ps := S(EqnIo.ps + EqnIo.deltaps);
  effps2 := EqnIo.Trunc(EqnIo.Effps(S(EqnIo.ps + EqnIo.deltaps)));
  h1 := EqnIo.eht[p1]; b1 := EqnIo.ebase[p1];
  h2 := EqnIo.eht[p2]; b2 := EqnIo.ebase[p2];
  b3 := EqnIo.ebase[p3];
  d1 := EqnIo.Em(0.5, effps2);
  subsh := S(S(-d1 + h2) - b2);
  IF S(d1 + b1) > h2 THEN subsh := S(b1 - b2) END;  (* move little sub down *)
  up := S(S(4 * S(h1 - b1)) / 10);
  supsh := S(-up - b3);
  d2 := EqnIo.Em(0.2, effps);
  IF S(up + h3) < S(h1 - b1) THEN
    supsh := S(S(-S(h1 - b1) + S(h3 - b3)) - d2)
  END;
  below := Max(0, S(S(h2 - b1) - d1));
  EqnIo.eht[p1] := S(S(h1 + Max(0, S(h3 - S(S(6 * S(h1 - b1)) / 10)))) + below);
  EqnIo.ebase[p1] := S(b1 + below);
  IF EqnBox.IsItal(EqnIo.rfont[p1]) & EqnBox.IsRom(EqnIo.lfont[p2]) THEN
    Str(".ds "); Int(p2); Str(" \|\*("); Int(p2); Ln
  END;
  IF EqnBox.IsItal(EqnIo.rfont[p2]) THEN
    Str(".as "); Int(p2); Str(" \|"); Ln
  END;
  EqnIo.Nrwid(p2, effps, p2);
  IF EqnBox.IsItal(EqnIo.rfont[p1]) & EqnBox.IsRom(EqnIo.lfont[p3]) THEN
    Str(".ds "); Int(p3); Str(" \|\|\*("); Int(p3); Ln
  ELSE
    Str(".ds "); Int(p3); Str(" \|\*("); Int(p3); Ln
  END;
  EqnIo.Nrwid(p3, effps, p3);
  Str(".nr "); Int(treg); Str(" \n("); Int(p3); Ln;
  Str(".if \n("); Int(p2); Str(">\n("); Int(treg); Str(" .nr "); Int(treg);
  Str(" \n("); Int(p2); Ln;
  Str(".as "); Int(p1); Str(" \v'"); Real(subsh); Str("p'"); Size(effps);
  Str("\*("); Int(p2); Str("\h'-"); Reg(p2); Str("'\v'");
  Real(S(-subsh + supsh)); Str("p'\"); Ln;
  Size(effps); Str("\*("); Int(p3); Str("\h'-"); Reg(p3); Str("+"); Reg(treg);
  Str("'"); Size(effps2); Str("\v'"); Real(-supsh); Str("p'"); Ln;
  EqnIo.ps := S(EqnIo.ps + EqnIo.deltaps);
  IF EqnBox.IsItal(EqnIo.rfont[p2]) THEN EqnIo.rfont[p1] := 0 END;  (* lie *)
  EqnIo.Ofree(p2); EqnIo.Ofree(p3); EqnIo.Ofree(treg);
  RETURN p1
END Shift2;

(* --- integrals --- *)

(* integral: the sign p, with p1 its lower limit and p2 its upper, each
   0 if there is none *)
PROCEDURE Integral*(p, p1, p2: INTEGER): INTEGER;
  VAR r: INTEGER;
BEGIN
  IF (p1 # 0) & ~EqnIo.neqn THEN
    Str(".ds "); Int(p1); Str(" \h'-0.4m'\v'0.4m'\*("); Int(p1);
    Str("\v'-0.4m'"); Ln
  END;
  IF (p2 # 0) & ~EqnIo.neqn THEN
    Str(".ds "); Int(p2); Str(" \v'-0.3m'\*("); Int(p2); Str("\v'0.3m'"); Ln
  END;
  IF (p1 # 0) & (p2 # 0) THEN r := Shift2(p, p1, p2)
  ELSIF p1 # 0 THEN r := Bshiftb(p, EqnTables.SUB, p1)
  ELSIF p2 # 0 THEN r := Bshiftb(p, EqnTables.SUP, p2)
  END;
  IF EqnIo.dbg THEN
    Str(".	integral: S"); Int(p); Str("; h="); EqnIo.Height(EqnIo.eht[p]);
    Str(" b="); EqnIo.Height(EqnIo.ebase[p]); Ln
  END;
  EqnIo.lfont[p] := Rom;
  RETURN p
END Integral;

(* setintegral: the integral sign, a box *)
PROCEDURE SetIntegral*(): INTEGER;
  VAR r: INTEGER;
BEGIN
  r := EqnIo.Oalloc();
  IF EqnIo.neqn THEN
    Str(".ds "); Int(r); Str(" \(is"); Ln;
    EqnIo.eht[r] := 40; EqnIo.ebase[r] := 0
  ELSE
    Str(".ds "); Int(r); Str(" "); Size(EqnIo.ps);
    Str("\v'.1m'\s+4\(is\s-4\v'-.1m'"); Size(EqnIo.ps); Ln;
    EqnIo.eht[r] := EqnIo.Em(1.15, S(EqnIo.ps + 4));
    EqnIo.ebase[r] := EqnIo.Em(0.3, EqnIo.ps)
  END;
  EqnIo.lfont[r] := Rom; EqnIo.rfont[r] := Rom;
  RETURN r
END SetIntegral;

(* --- from and to --- *)

(* fromto: p1 with p2 centred below it and p3 above, each 0 if there
   is none *)
PROCEDURE FromTo*(p1, p2, p3: INTEGER): INTEGER;
  VAR r: INTEGER; pss, b, h1, b1, v: REAL;
BEGIN
  r := EqnIo.Oalloc();
  EqnIo.lfont[r] := 0; EqnIo.rfont[r] := 0;
  h1 := EqnIo.eht[p1]; EqnIo.eht[r] := h1;
  b1 := EqnIo.ebase[p1];
  b := 0;
  pss := EqnIo.Effps(EqnIo.ps);
  EqnIo.ps := S(EqnIo.ps + 3);
  EqnIo.Nrwid(p1, EqnIo.ps, p1);
  Str(".nr "); Int(r); Str(" \n("); Int(p1); Ln;
  IF p2 > 0 THEN
    EqnIo.Nrwid(p2, pss, p2);
    Str(".if \n("); Int(p2); Str(">\n("); Int(r); Str(" .nr "); Int(r);
    Str(" \n("); Int(p2); Ln;
    EqnIo.eht[r] := S(EqnIo.eht[r] + EqnIo.eht[p2]);
    b := EqnIo.eht[p2]
  END;
  IF p3 > 0 THEN
    EqnIo.Nrwid(p3, pss, p3);
    Str(".if \n("); Int(p3); Str(">\n("); Int(r); Str(" .nr "); Int(r);
    Str(" \n("); Int(p3); Ln;
    EqnIo.eht[r] := S(EqnIo.eht[r] + EqnIo.eht[p3])
  END;
  Str(".ds "); Int(r); Str(" ");  (* bottom of middle box *)
  IF p2 > 0 THEN
    v := S(S(EqnIo.eht[p2] - EqnIo.ebase[p2]) + b1);
    Str("\v'"); EqnIo.Dist(v); Str("'\h'"); Reg(r); Str("-"); Reg(p2);
    Str("/2u'"); Size(pss); Str("\*("); Int(p2); Size(EqnIo.Effps(EqnIo.ps));
    Str("\h'-"); Reg(r); Str("-"); Reg(p2); Str("/2u'\v'"); EqnIo.Dist(-v);
    Str("'\"); Ln
  END;
  Str("\h'"); Reg(r); Str("-"); Reg(p1); Str("/2u'\*("); Int(p1); Str("\h'");
  Reg(r); Str("-"); Reg(p1);
  IF EqnIo.neqn THEN Str("+2u") END;
  Str("/2u'\"); Ln;
  IF p3 > 0 THEN
    v := S(S(h1 - b1) + EqnIo.ebase[p3]);
    Str("\v'"); EqnIo.Dist(-v); Str("'\h'-"); Reg(r); Str("-"); Reg(p3);
    Str("/2u'"); Size(pss); Str("\*("); Int(p3); Size(EqnIo.Effps(EqnIo.ps));
    Str("\h'"); Reg(r); Str("-"); Reg(p3); Str("/2u'\v'"); EqnIo.Dist(v);
    Str("'\"); Ln
  END;
  Ln;
  EqnIo.ebase[r] := S(b + b1);
  IF EqnIo.dbg THEN
    Str(".	from to: S"); Int(r); Str(" <- "); Int(p1); Str(" f "); Int(p2);
    Str(" t "); Int(p3); Str("; h="); EqnIo.Height(EqnIo.eht[r]); Str(" b=");
    EqnIo.Height(EqnIo.ebase[r]); Ln
  END;
  EqnIo.Ofree(p1);
  IF p2 > 0 THEN EqnIo.Ofree(p2) END;
  IF p3 > 0 THEN EqnIo.Ofree(p3) END;
  RETURN r
END FromTo;

(* --- left and right --- *)

(* brack: a bracket built of t at the top, m pieces c and b at the
   bottom *)
PROCEDURE Brack(m: INTEGER; t-, c-, b-: ARRAY OF CHAR);
  VAR j: INTEGER;
BEGIN
  Str("\b'"); Str(t);
  FOR j := 0 TO m - 1 DO Str(c) END;
  Str(b); Str("'")
END Brack;

(* Delim: the delimiter that begins word, when it is more than its first
   byte: the whole UTF-8 character after a byte outside ASCII (#1b), the
   whole escape after "\" (#2b): "\(xx", "\[...]", "\C'...'" and the
   like with a quoted argument, or "\" and one character. Empty if word
   begins with an ASCII byte other than "\", whose byte the C uses. *)
PROCEDURE Delim(word: EqnIo.String; VAR d: ARRAY OF CHAR);
  VAR n, i, len: INTEGER; q: CHAR;

BEGIN
  n := 0;
  IF word # NIL THEN
    len := 0; WHILE (len < LEN(word^)) & (word[len] # 0X) DO INC(len) END;
    IF (len > 0) & (word[0] >= 80X) THEN n := EqnIo.Utf8Len(word^, 0)
    ELSIF (len > 1) & (word[0] = "\") THEN
      CASE word[1] OF
      | "(": n := 4
      | "[":
        n := 2; WHILE (n < len) & (word[n] # "]") DO INC(n) END;
        INC(n)
      | "C", "N", "U":
        IF len > 2 THEN
          q := word[2]; n := 3;
          WHILE (n < len) & (word[n] # q) DO INC(n) END;
          INC(n)
        ELSE n := 2
        END
      ELSE n := 1 + EqnIo.Utf8Len(word^, 1)
      END;
      IF n > len THEN n := len END
    END
  END;
  IF n >= LEN(d) THEN n := SHORT(LEN(d)) - 1 END;
  FOR i := 0 TO n - 1 DO d[i] := word[i] END;
  d[n] := 0X
END Delim;

(* a bracket built of the delimiter that begins word alone: its first
   byte ch, or Delim's delimiter *)
PROCEDURE BrackOf(m: INTEGER; ch: INTEGER; word: EqnIo.String);
  VAR s: ARRAY 256 OF CHAR;
BEGIN
  Delim(word, s);
  IF s[0] = 0X THEN s[0] := CHR(ch MOD 100H); s[1] := 0X END;
  Brack(m, s, s, s)
END BrackOf;

(* the debugging line's name for a delimiter *)
PROCEDURE DelimName(ch: INTEGER; word: EqnIo.String);
  VAR s: ARRAY 256 OF CHAR;
BEGIN
  Delim(word, s);
  IF s[0] = 0X THEN EqnIo.Chr(ch) ELSE Str(s) END
END DelimName;

(* paren: p1 between the delimiters leftc and rightc (0, none), each as
   tall as it; lword and rword are the words they came from (NIL for
   braces and none) *)
PROCEDURE Paren*(leftc: INTEGER; lword: EqnIo.String; p1, rightc: INTEGER;
    rword: EqnIo.String): INTEGER;
  VAR n, m, j: INTEGER; v, h1, b1, e: REAL;
BEGIN
  h1 := EqnIo.eht[p1]; b1 := EqnIo.ebase[p1];
  IF EqnIo.neqn THEN
    (* half-lines; neqn keeps p1's fonts *)
    n := SHORT(Quot(IMax(Bs(p1) + 20, Ht(p1) - Bs(p1) - 20), 20))
  ELSE
    EqnIo.lfont[p1] := 0; EqnIo.rfont[p1] := 0;
    e := EqnIo.Em(1.0, EqnIo.Effps(EqnIo.ps));
    n := EqnIo.Trunc(S(S(S(h1 + e) - 1) / e))
  END;
  IF n < 2 THEN n := 1 END;
  m := n - 2;
  IF (leftc = ORD("{")) OR (rightc = ORD("}")) THEN
    IF ~ODD(n) THEN INC(n) END;
    IF n < 3 THEN n := 3 END;
    m := n - 3
  END;
  IF EqnIo.neqn THEN
    EqnIo.eht[p1] := 40 * n;
    EqnIo.ebase[p1] := Quot(n, 2) * 40;
    IF ~ODD(n) THEN EqnIo.ebase[p1] := EqnIo.ebase[p1] - 20 END;
    v := ENTIER(b1) - Quot(ENTIER(h1), 2) + 20
  ELSE
    EqnIo.eht[p1] := EqnIo.Em(n, EqnIo.ps);
    EqnIo.ebase[p1] := S(b1 + S(S(EqnIo.eht[p1] - h1) / 2));
    v := S(S(b1 - S(h1 / 2)) + EqnIo.Em(0.4, EqnIo.ps))
  END;
  Str(".ds "); Int(p1); Str(" \|\v'"); EqnIo.Dist(v); Str("'");
  CASE leftc OF
  | ORD("n"), 0:  (* nothing *)
  | ORD("f"):  (* floor *)
    IF n <= 1 THEN Str("\(lf") ELSE Brack(m, "\(bv", "\(bv", "\(lf") END
  | ORD("c"):  (* ceiling *)
    IF n <= 1 THEN Str("\(lc") ELSE Brack(m, "\(lc", "\(bv", "\(bv") END
  | ORD("{"):
    Str("\b'\(lt");
    j := 0; WHILE j < m DO Str("\(bv"); INC(j, 2) END;
    Str("\(lk");
    j := 0; WHILE j < m DO Str("\(bv"); INC(j, 2) END;
    Str("\(lb'")
  | ORD("("): Brack(m, "\(lt", "\(bv", "\(lb")
  | ORD("["): Brack(m, "\(lc", "\(bv", "\(lf")
  | ORD("|"): Brack(m, "\(bv", "\(bv", "\(bv")
  ELSE BrackOf(m, leftc, lword)
  END;
  Str("\v'"); EqnIo.Dist(-v); Str("'\*("); Int(p1);
  IF rightc # 0 THEN
    Str("\|\v'"); EqnIo.Dist(v); Str("'");
    CASE rightc OF
    | ORD("f"):  (* floor *)
      IF n <= 1 THEN Str("\(rf") ELSE Brack(m, "\(bv", "\(bv", "\(rf") END
    | ORD("c"):  (* ceiling *)
      IF n <= 1 THEN Str("\(rc") ELSE Brack(m, "\(rc", "\(bv", "\(bv") END
    | ORD("}"):
      Str("\b'\(rt");
      j := 0; WHILE j < m DO Str("\(bv"); INC(j, 2) END;
      Str("\(rk");
      j := 0; WHILE j < m DO Str("\(bv"); INC(j, 2) END;
      Str("\(rb'")
    | ORD("]"): Brack(m, "\(rc", "\(bv", "\(rf")
    | ORD(")"): Brack(m, "\(rt", "\(bv", "\(rb")
    | ORD("|"): Brack(m, "\(bv", "\(bv", "\(bv")
    ELSE BrackOf(m, rightc, rword)
    END;
    Str("\v'"); EqnIo.Dist(-v); Str("'")
  END;
  Ln;
  IF EqnIo.dbg THEN
    Str(".	curly: h="); EqnIo.Height(EqnIo.eht[p1]); Str(" b=");
    EqnIo.Height(EqnIo.ebase[p1]); Str(" n="); Int(n); Str(" v=");
    EqnIo.Height(v); Str(" l="); DelimName(leftc, lword);
    Str(", r="); DelimName(rightc, rword); Ln
  END;
  RETURN p1
END Paren;

(* --- piles and matrices --- *)

(* lpile: the boxes lp[p1 .. p2-1] piled up, the first at the top, each
   placed as type says: "L" left, "R" right, "C" centred, "-" centred
   with no gap *)
PROCEDURE Pile*(type, p1, p2: INTEGER): INTEGER;
  VAR r, i, nlist, nlist2, mid, li: INTEGER; h, b, bi, hi, gap: REAL;
BEGIN
  r := EqnIo.Oalloc();
  IF EqnIo.neqn THEN gap := 20  (* a half-line *)
  ELSE gap := EqnIo.Em(0.4, EqnIo.ps)  (* 4/10 m between blocks *)
  END;
  IF type = ORD("-") THEN gap := 0 END;
  nlist := p2 - p1;
  nlist2 := (nlist + 1) DIV 2;
  mid := p1 + nlist2 - 1;
  h := 0;
  FOR i := p1 TO p2 - 1 DO h := S(h + EqnIo.eht[EqnIo.lp[i]]) END;
  EqnIo.eht[r] := S(h + S((nlist - 1) * gap));
  b := 0;
  FOR i := p2 - 1 TO mid + 1 BY -1 DO
    b := S(b + S(EqnIo.eht[EqnIo.lp[i]] + gap))
  END;
  IF ODD(nlist) THEN EqnIo.ebase[r] := S(b + EqnIo.ebase[EqnIo.lp[mid]])
  ELSIF EqnIo.neqn THEN EqnIo.ebase[r] := b - 20 - gap
  ELSE EqnIo.ebase[r] := S(S(b - EqnIo.Em(0.5, EqnIo.ps)) - gap)
  END;
  IF EqnIo.dbg THEN
    Str(".	S"); Int(r); Str(" <- "); EqnIo.Chr(type); Str(" pile of:");
    FOR i := p1 TO p2 - 1 DO Str(" S"); Int(EqnIo.lp[i]) END;
    Str(";h="); EqnIo.Height(EqnIo.eht[r]); Str(" b=");
    EqnIo.Height(EqnIo.ebase[r]); Ln
  END;
  li := EqnIo.lp[p1];
  EqnIo.Nrwid(li, EqnIo.ps, li);
  Str(".nr "); Int(r); Str(" \n("); Int(li); Ln;
  FOR i := p1 + 1 TO p2 - 1 DO
    li := EqnIo.lp[i];
    EqnIo.Nrwid(li, EqnIo.ps, li);
    Str(".if \n("); Int(li); Str(">\n("); Int(r); Str(" .nr "); Int(r);
    Str(" \n("); Int(li); Ln
  END;
  Str(".ds "); Int(r); Str(" \v'"); EqnIo.Dist(EqnIo.ebase[r]); Str("'\h'");
  IF type = ORD("R") THEN Int(1) ELSE Int(0) END;
  Str("u*"); Reg(r); Str("'\"); Ln;
  FOR i := p2 - 1 TO p1 BY -1 DO
    li := EqnIo.lp[i];
    hi := EqnIo.eht[li];
    bi := EqnIo.ebase[li];
    IF type = ORD("L") THEN
      Str("\v'"); EqnIo.Dist(-bi); Str("'\*("); Int(li); Str("\h'-"); Reg(li);
      Str("'\v'0-"); EqnIo.Dist(S(S(hi - bi) + gap)); Str("'\"); Ln
    ELSIF type = ORD("R") THEN
      Str("\v'"); EqnIo.Dist(-bi); Str("'\h'-"); Reg(li); Str("'\*("); Int(li);
      Str("\v'0-"); EqnIo.Dist(S(S(hi - bi) + gap)); Str("'\"); Ln
    ELSIF (type = ORD("C")) OR (type = ORD("-")) THEN
      Str("\v'"); EqnIo.Dist(-bi); Str("'\h'"); Reg(r); Str("-"); Reg(li);
      Str("/2u'\*("); Int(li);
      Str("\h'-"); Reg(r); Str("-"); Reg(li); Str("/2u'\v'0-");
      EqnIo.Dist(S(S(hi - bi) + gap)); Str("'\"); Ln
    END
  END;
  Str("\v'"); EqnIo.Dist(S(S(EqnIo.eht[r] - EqnIo.ebase[r]) + gap));
  Str("'\h'");
  IF type # ORD("R") THEN Int(1) ELSE Int(0) END;
  Str("u*"); Reg(r); Str("'"); Ln;
  FOR i := p1 TO p2 - 1 DO EqnIo.Ofree(EqnIo.lp[i]) END;
  EqnIo.lfont[r] := 0; EqnIo.rfont[r] := 0;
  RETURN r
END Pile;

(* column: a matrix's column ended, its boxes lp[p1+1 .. ct-1]; lp[p1]
   gets their number, and its type is pushed after them *)
PROCEDURE Column*(type, p1: INTEGER);
  VAR i: INTEGER;
BEGIN
  EqnIo.lp[p1] := EqnIo.ct - p1 - 1;
  IF EqnIo.dbg THEN
    Str(".	"); Int(type); Str(" column of");
    FOR i := p1 + 1 TO EqnIo.ct - 1 DO Str(" S"); Int(EqnIo.lp[i]) END;
    Str(", rows="); Int(EqnIo.lp[p1]); Ln
  END;
  EqnIo.PushLp(type)
END Column;

(* matrix: the columns from lp[p1] on, each a count, its boxes and its
   type, their rows made the same height, set side by side. The C
   steps from column to column by the first one's count ("disaster if
   rows inconsistent"), so with columns of unequal lengths it reads
   lp past the matrix, what earlier equations left there, and piles it
   up; here each column is found by its own count, and a row is made
   the same height in the columns that have it (decision 11) *)
PROCEDURE Matrix*(p1: INTEGER): INTEGER;
  VAR hb, b: REAL; nrow, maxrow, ncol, i, j, k, r: INTEGER;
BEGIN
  nrow := EqnIo.lp[p1];
  maxrow := 0;
  ncol := 0;
  i := p1;
  WHILE i < EqnIo.ct DO
    IF ncol = LEN(col^) THEN Grow(col) END;
    col[ncol] := i; INC(ncol);
    IF EqnIo.dbg THEN Str(".	colct="); Int(EqnIo.lp[i]); Ln END;
    IF EqnIo.lp[i] > maxrow THEN maxrow := EqnIo.lp[i] END;
    i := i + EqnIo.lp[i] + 2
  END;
  FOR k := 1 TO maxrow DO
    hb := 0; b := 0;
    FOR i := 0 TO ncol - 1 DO
      IF k <= EqnIo.lp[col[i]] THEN
        j := EqnIo.lp[col[i] + k];
        hb := Max(hb, S(EqnIo.eht[j] - EqnIo.ebase[j]));
        b := Max(b, EqnIo.ebase[j])
      END
    END;
    IF EqnIo.dbg THEN
      Str(".	row "); Int(k); Str(": b="); EqnIo.Height(b); Str(", hb=");
      EqnIo.Height(hb); Ln
    END;
    FOR i := 0 TO ncol - 1 DO
      IF k <= EqnIo.lp[col[i]] THEN
        j := EqnIo.lp[col[i] + k];
        EqnIo.ebase[j] := b;
        EqnIo.eht[j] := S(b + hb)
      END
    END
  END;
  IF ncol > LEN(val^) THEN NEW(val, LEN(col^)) END;
  FOR i := 0 TO ncol - 1 DO
    j := col[i];
    val[i] := Pile(EqnIo.lp[j + EqnIo.lp[j] + 1], j + 1, j + EqnIo.lp[j] + 1)
  END;
  r := EqnIo.Oalloc();
  EqnIo.eht[r] := EqnIo.eht[val[0]];
  EqnIo.ebase[r] := EqnIo.ebase[val[0]];
  EqnIo.lfont[r] := 0; EqnIo.rfont[r] := 0;
  IF EqnIo.dbg THEN
    Str(".	matrix S"); Int(r); Str(": r="); Int(nrow); Str(", c="); Int(ncol);
    Str(", h="); EqnIo.Height(EqnIo.eht[r]); Str(", b=");
    EqnIo.Height(EqnIo.ebase[r]); Ln
  END;
  Str(".ds "); Int(r); Str(' "');
  FOR i := 0 TO ncol - 1 DO
    Str("\*("); Int(val[i]);
    IF i # ncol - 1 THEN Str("\ \ ") END;
    EqnIo.Ofree(val[i])
  END;
  Ln;
  EqnIo.ct := p1;
  RETURN r
END Matrix;

(* --- diacriticals --- *)

(* neqn's diacrit: the mark a line up, ASCII where it can be *)
PROCEDURE NDiacrit(p1, type: INTEGER): INTEGER;
  VAR c, t: INTEGER;

  PROCEDURE Ds;
  BEGIN Str(".ds "); Int(c); Str(" ")
  END Ds;

BEGIN
  c := EqnIo.Oalloc();
  t := EqnIo.Oalloc();  (* unused, as in the C *)
  EqnIo.Nrwid(p1, EqnIo.ps, p1);
  Str(".nr 10 "); Real(IMax(Ht(p1) - Bs(p1) - 40, 0)); Str("u"); Ln;
  IF (type = EqnTables.VEC) OR (type = EqnTables.DYAD) THEN
    Ds; Str("\v'-12p'_\v'12p'"); Ln
  ELSIF type = EqnTables.HAT THEN Ds; Str("^"); Ln
  ELSIF type = EqnTables.TILDE THEN Ds; Str("~"); Ln
  ELSIF type = EqnTables.DOT THEN Ds; Str("\v'-12p'.\v'12p'"); Ln
  ELSIF type = EqnTables.DOTDOT THEN Ds; Str("\v'-12p'..\v'12p'"); Ln
  ELSIF type = EqnTables.BAR THEN
    Ds; Str("\v'-12p'\l'\n("); Int(p1); Str("u'\v'12p'"); Ln
  ELSIF type = EqnTables.UNDER THEN
    Ds; Str("\l'\n("); Int(p1); Str("u'"); Ln
  END;
  EqnIo.Nrwid(c, EqnIo.ps, c);
  Str(".as "); Int(p1); Str(" \h'-\n("); Int(p1); Str("u-\n("); Int(c);
  Str("u/2u'\v'0-\n(10u'\*("); Int(c);
  Str("\v'\n(10u'\h'-\n("); Int(c); Str("u+\n("); Int(p1); Str("u/2u'"); Ln;
  IF type # EqnTables.UNDER THEN EqnIo.eht[p1] := Ht(p1) + 20 END;
  IF EqnIo.dbg THEN
    Str(".	diacrit: "); EqnIo.Chr(type); Str(" over S"); Int(p1);
    Str(", h="); Int(Ht(p1)); Str(", b="); Int(Bs(p1)); Ln
  END;
  EqnIo.Ofree(c); EqnIo.Ofree(t);
  RETURN p1
END NDiacrit;

(* diacrit: the mark type over p1 (under it, for UNDER) *)
PROCEDURE Diacrit*(p1, type: INTEGER): INTEGER;
  VAR c, t: INTEGER; effps: REAL;

  PROCEDURE Ds;
  BEGIN Str(".ds "); Int(c); Str(" ")
  END Ds;

BEGIN
  IF EqnIo.neqn THEN RETURN NDiacrit(p1, type) END;
  c := EqnIo.Oalloc();
  t := EqnIo.Oalloc();
  effps := EqnIo.Effps(EqnIo.ps);
  EqnIo.Nrwid(p1, effps, p1);
  (* vertical shift if high *)
  Str(".nr 10 ");
  Real(Max(S(S(EqnIo.eht[p1] - EqnIo.ebase[p1]) - EqnIo.Em(1, EqnIo.ps)), 0));
  Str("p"); Ln;
  Str(".if \n(ct>1 .nr 10 \n(10+"); Size(effps); Str(".25m\s0"); Ln;
  IF (type # EqnTables.HAT) & (type # EqnTables.TILDE) THEN
    (* horiz shift if high *)
    Str(".nr "); Int(t); Str(" "); Size(effps); Str(".1m\s0"); Ln;
    Str(".if \n(ct>1 .nr "); Int(t); Str(" "); Size(effps); Str(".15m\s0"); Ln
  ELSE
    Str(".nr "); Int(t); Str(" 0"); Ln
  END;
  IF type = EqnTables.VEC THEN
    Ds; Str("\v'-.4m'"); Size(Max(S(effps - 3), 6)); Str("\(->\s0\v'.4m'"); Ln
  ELSIF type = EqnTables.DYAD THEN
    Ds; Str("\v'-.4m'"); Size(Max(S(effps - 3), 6));
    Str("\z\(<-\(->\s0\v'.4m'"); Ln
  ELSIF type = EqnTables.HAT THEN
    Ds; Str("\[circumflex]"); Ln
  ELSIF type = EqnTables.TILDE THEN
    Ds; Str("\[tilde]"); Ln
  ELSIF type = EqnTables.DOT THEN
    Ds; Size(effps); Str("\v'-.67m'.\v'.67m'\s0"); Ln
  ELSIF type = EqnTables.DOTDOT THEN
    Ds; Size(effps); Str("\v'-.67m'..\v'.67m\s0'"); Ln
  ELSIF type = EqnTables.BAR THEN
    Ds; Size(effps); Str("\v'.28m'\h'.05m'\l'"); Reg(p1);
    Str("-.1m\(rn'\h'.05m'\v'-.28m'\s0"); Ln
  ELSIF type = EqnTables.UNDER THEN
    Ds; Str("\l'"); Reg(p1); Str("\(ul'"); Ln;
    Str(".nr "); Int(t); Str(" 0"); Ln;
    Str(".nr 10 0-"); Real(EqnIo.ebase[p1]); Str("p"); Ln
  END;
  EqnIo.Nrwid(c, EqnIo.ps, c);
  IF ~EqnBox.IsItal(EqnIo.lfont[p1]) THEN
    Str(".nr "); Int(t); Str(" 0"); Ln
  END;
  Str(".as "); Int(p1); Str(" \h'-"); Reg(p1); Str("-"); Reg(c); Str("/2u+");
  Reg(t); Str("'\v'0-\n(10u'\*("); Int(c);
  Str("\v'\n(10u'\h'-"); Reg(c); Str("+"); Reg(p1); Str("/2u-"); Reg(t);
  Str("'"); Ln;
  (* BUG - should go to right end of widest *)
  IF type # EqnTables.UNDER THEN  (* 0.15m *)
    EqnIo.eht[p1] := S(EqnIo.eht[p1] + EqnIo.Em(0.15, EqnIo.ps))
  END;
  IF EqnIo.dbg THEN
    Str(".	diacrit: "); EqnIo.Chr(type); Str(" over S"); Int(p1);
    Str(", lf="); EqnIo.Chr(EqnIo.lfont[p1]); Str(", rf=");
    EqnIo.Chr(EqnIo.rfont[p1]); Str(", h="); Real(EqnIo.eht[p1]);
    Str(",b="); Real(EqnIo.ebase[p1]); Ln
  END;
  EqnIo.Ofree(c); EqnIo.Ofree(t);
  RETURN p1
END Diacrit;

(* --- local motions --- *)

(* move: p moved amt hundredths of an em in the direction dir; in
   neqn, to the nearest half-line (rounded as the C's int division
   rounds) *)
PROCEDURE Move*(dir, amt, p: INTEGER): INTEGER;
  VAR a: REAL;
BEGIN
  IF EqnIo.neqn THEN a := 20 * Quot(LONG(amt) + 49, 50)
  ELSE a := EqnIo.Em(SHORT(amt / 100.0D0), EqnIo.Effps(EqnIo.ps))
  END;
  Str(".ds "); Int(p); Str(" ");
  IF (dir = EqnTables.FWD) OR (dir = EqnTables.BACK) THEN
    Str("\h'");
    IF dir = EqnTables.BACK THEN Str("-") END;
    EqnIo.Dist(a); Str("'\*("); Int(p); Ln
  ELSIF dir = EqnTables.UP THEN
    Str("\v'-"); EqnIo.Dist(a); Str("'\*("); Int(p); Str("\v'"); EqnIo.Dist(a);
    Str("'"); Ln
  ELSIF dir = EqnTables.DOWN THEN
    Str("\v'"); EqnIo.Dist(a); Str("'\*("); Int(p); Str("\v'-");
    EqnIo.Dist(a); Str("'"); Ln
  END;
  IF EqnIo.dbg THEN
    Str(".	move "); Int(p); Str(" dir "); Int(dir); Str(" amt ");
    EqnIo.Height(a); Str("; h="); EqnIo.Height(EqnIo.eht[p]); Str(" b=");
    EqnIo.Height(EqnIo.ebase[p]); Ln
  END;
  RETURN p
END Move;

BEGIN
  NEW(col, 100); NEW(val, 100)
END EqnLayout.

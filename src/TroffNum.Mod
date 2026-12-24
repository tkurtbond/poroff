MODULE TroffNum;
(*
 * CDDL HEADER START
 *
 * The contents of this file are subject to the terms of the
 * Common Development and Distribution License, Version 1.0 only
 * (the "License").  You may not use this file except in compliance
 * with the License.
 *
 * You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
 * or http://www.opensolaris.org/os/licensing.
 * See the License for the specific language governing permissions
 * and limitations under the License.
 *
 * When distributing Covered Code, include this CDDL HEADER in each
 * file and include the License file at usr/src/OPENSOLARIS.LICENSE.
 * If applicable, add the following below this CDDL HEADER, with the
 * fields enclosed by brackets "[]" replaced with your own identifying
 * information: Portions Copyright [yyyy] [name of copyright owner]
 *
 * CDDL HEADER END
 *)
(*
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n4.c	1.8	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n4.c	1.102 (gritter) 10/23/09
 *)
(*
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n9.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n9.c	1.78 (gritter) 10/23/09
 *)
(*
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n1.c	1.25	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n1.c	1.144 (gritter) 8/19/08
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * University Copyright- Copyright (c) 1982, 1986, 1988
 * The Regents of the University of California
 * All Rights Reserved
 *
 * University Acknowledgment- Portions of this document are derived from
 * software developed by the University of California, Berkeley, and its
 * contributors.
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffNum: numbers, as troff reads them, and the requests that read
   them into registers. From n4.c: agetch, hatoi, atof, _atoi, atoi0,
   atof0, _atoi0, ckph, atoi1 (the expressions), vnumb, hnumb, inumb,
   inumb2, _inumb, atop, quant; caserr, casernn, setr (\R), casnr1
   (.nr, .nrf, .lnr, .lnrf), caseaf, casealn, casewatchn and
   caseunwatchn, which read their arguments here and do the rest by
   TroffRegs; n9.c: warn1 and casewarn (.warn); and n1.c:
   caserecursionlimit, setting TroffInput's limits. CDDL, as they are.

   An expression is read as the C reads it: from left to right, every
   operator of the same precedence, in long long (HUGEINT), or double
   (LONGREAL) when it is a floating-point one, then cut to an int where
   the C's caller takes one: the low 32 bits, as the C's conversion
   gives them on every host poroff runs on. A unit's size is the
   device's and the environment's, given here by the layers above
   (inch, hor, vert, em). Where the C converts a double that doesn't
   fit to an integer, which C leaves undefined, the value is what x86
   gives, as on x86-64, the reference's host. *)

IMPORT SYSTEM, RoffDiag, TroffChars, TroffMsg, TroffNames, TroffRegs, TroffEnv,
  TroffInput, TroffCopy;

CONST
  Nl = 10;
  IntMin = -2147483647 - 1;  IntMax = 2147483647;
  FltMax = 3.40282346638528859811704183484516925440D38;  (* FLT_MAX *)
  Two63 = 9.223372036854775808D18;  Two31 = 2147483648.0D0;
  InfPenalty = 1.0D9;  PenalScale = 1.0D0 / 50;  (* INFPENALTY, PENALSCALE *)

TYPE
  Tchar = TroffChars.Tchar;

  (* a number as it is read: its integer and floating-point values, the
     C's struct acc *)
  Acc* = RECORD
    n*: HUGEINT;
    f*: LONGREAL
  END;

VAR
  nonumb*: BOOLEAN;  (* the last number read wasn't one *)
  noscale*: INTEGER;  (* units are not applied *)
  dfact*, dfactd*: INTEGER;  (* the unit of a number with none:
    dfact/dfactd basic units *)
  res*: INTEGER;  (* what inumb's number is rounded to a multiple of *)
  vflag*: INTEGER;  (* |'s place is the vertical one: vnumb *)
  gemu*: BOOLEAN;  (* .nr .g 1 under -x: groff's ways, gemu *)
  tflg*: BOOLEAN;  (* .ta is reading: a T after a number is no error *)
  nroff*: BOOLEAN;  (* an en is an em, as nroff has it *)

  (* the device's: the basic units of an inch, and the horizontal and
     vertical resolutions, INCH, HOR and VERT *)
  inch*, hor*, vert*: INTEGER;
  (* the layers above: an em of the size now, EM; the place on the page
     or in the diversion, and on the line, that | measures from *)
  em*, vpos*, hpos*: PROCEDURE (): INTEGER;

  illscale: BOOLEAN;  (* undefined scale indicator told of *)
  empty: BOOLEAN;  (* no number has been read *)
  parlevel: INTEGER;  (* the parentheses open *)
  whitexpr: INTEGER;  (* spaces skipped in parentheses *)

(* What C's int makes of n: its low 32 bits, with their sign *)
PROCEDURE Int*(n: HUGEINT): INTEGER;
BEGIN
  n := n MOD 100000000H;
  IF n >= 80000000H THEN n := n - 100000000H END;
  RETURN SHORT(n)
END Int;

(* C's a / b, b # 0, which truncates. MIN(HUGEINT) / -1, which stops
   the C on x86 (SIGFPE), wraps. *)
PROCEDURE Quot(a, b: HUGEINT): HUGEINT;
VAR q: HUGEINT;
BEGIN
  IF b = -1 THEN RETURN -a END;
  q := a DIV b;
  IF ((a < 0) # (b < 0)) & (a MOD b # 0) THEN INC(q) END;
  RETURN q
END Quot;

(* C's a % b, b # 0, with the sign of a *)
PROCEDURE Rem(a, b: HUGEINT): HUGEINT;
BEGIN
  IF b = -1 THEN RETURN 0 END;
  RETURN a - Quot(a, b) * b
END Rem;

(* C's (long long)x, truncating; as on x86, MIN(HUGEINT) for what
   doesn't fit and a NaN *)
PROCEDURE Huge(x: LONGREAL): HUGEINT;
BEGIN
  IF (x > -Two63) & (x < Two63) THEN
    IF x >= 0 THEN RETURN ENTIER(x) ELSE RETURN -ENTIER(-x) END
  END;
  RETURN MIN(HUGEINT)
END Huge;

(* C's (int)x, as Huge *)
PROCEDURE Int32(x: LONGREAL): HUGEINT;
BEGIN
  IF (x > -Two31 - 1) & (x < Two31) THEN RETURN Huge(x) END;
  RETURN IntMin
END Int32;

PROCEDURE B(b: BOOLEAN): HUGEINT;
BEGIN
  IF b THEN RETURN 1 ELSE RETURN 0 END
END B;

PROCEDURE IsDigit(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

PROCEDURE IsLetter(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("a")) & (c <= ORD("z")) OR (c >= ORD("A")) & (c <= ORD("Z"))
END IsLetter;

(* errprint's "%c" of c *)
PROCEDURE Char(c: INTEGER);
BEGIN
  RoffDiag.Char(CHR(c MOD 100H))
END Char;

(* The defaults of the hooks, until the layers above give theirs *)

(* EM, of the environment's size taken as points *)
PROCEDURE Em(): INTEGER;
BEGIN
  RETURN SHORT((LONG(inch) * TroffEnv.env.pts + 36) DIV 72)
END Em;

(* the vertical place: nl's; TroffLine's Place takes a diversion's
   dnl when one is being made *)
PROCEDURE VPos(): INTEGER;
VAR p: TroffRegs.Reg;
BEGIN
  p := TroffRegs.Get(TroffRegs.NL); RETURN p.val
END VPos;

PROCEDURE HPos(): INTEGER;
VAR p: TroffRegs.Reg;
BEGIN
  p := TroffRegs.Get(TroffRegs.HP); RETURN p.val
END HPos;

(* Expressions *)

(* agetch: the next character; a space in parentheses is skipped under
   -x, and counted *)
PROCEDURE Agetch(): Tchar;
VAR c: Tchar;
BEGIN
  LOOP
    c := TroffInput.Getch();
    IF (TroffInput.xflag = 0) OR (parlevel = 0)
        OR (TroffChars.Cbits(c) # ORD(" ")) THEN
      EXIT
    END;
    INC(whitexpr)
  END;
  RETURN c
END Agetch;

PROCEDURE ^ Atoi0x(flt: BOOLEAN; VAR acc: Acc);

(* atoi1: a term, ii its first character: signs, |, digits with a
   point, under -x an exponent, and a unit; under -x in parentheses,
   (c;e), the expression e with c the unit of its numbers *)
PROCEDURE Atoi1(ii: Tchar; flt: BOOLEAN; VAR acc: Acc);
VAR i, k, c, num, den, digits, field, abs, scale, f0, d0, n0: INTEGER;
  neg, digit, nosc, newscale, x: BOOLEAN; e, f: LONGREAL;
  t: Tchar;

  (* a2 *)
  PROCEDURE A2;
  BEGIN
    nonumb := (field = 0) OR ~digit;
    IF empty THEN empty := field = 0 END
  END A2;

BEGIN
  neg := FALSE; abs := 0; field := 0; digits := 0; digit := FALSE;
  acc.n := 0; acc.f := 0; nosc := FALSE; scale := 0;
  x := TroffInput.xflag # 0;
  LOOP
    i := TroffChars.Cbits(ii);
    IF i = ORD("+") THEN ii := Agetch()
    ELSIF i = ORD("-") THEN neg := TRUE; ii := Agetch()
    ELSIF i = ORD("|") THEN
      IF neg THEN abs := 2 ELSE abs := 1 END;
      neg := FALSE; ii := Agetch()
    ELSE EXIT
    END
  END;
  e := 1;
  IF x & (i = ORD("(")) THEN
    INC(parlevel);
    Atoi0x(flt, acc);
    num := 1; den := 1; field := -1
  ELSE
    LOOP
      WHILE IsDigit(i) DO
        INC(field); INC(digits); digit := TRUE;
        IF ~flt THEN acc.n := 10 * acc.n + i - ORD("0")
        ELSIF field = digits THEN acc.f := 10 * acc.f + (i - ORD("0"))
        ELSE
          f := i - ORD("0");
          FOR k := 1 TO digits DO f := f / 10 END;
          acc.f := acc.f + f
        END;
        ii := TroffInput.Getch(); i := TroffChars.Cbits(ii)
      END;
      IF i # ORD(".") THEN EXIT END;
      INC(field); digits := 0;
      ii := TroffInput.Getch(); i := TroffChars.Cbits(ii)
    END;
    IF x & (digits # 0) & ((i = ORD("e")) OR (i = ORD("E"))) THEN
      ii := TroffInput.Getch(); i := TroffChars.Cbits(ii);
      IF i = ORD("+") THEN k := 1
      ELSIF i = ORD("-") THEN k := -1
      ELSIF IsDigit(i) THEN k := 1; TroffInput.ch := ii
      ELSE TroffInput.ch := ii; field := 0; A2; RETURN
      END;
      f := 0;
      ii := TroffInput.Getch(); i := TroffChars.Cbits(ii);
      WHILE IsDigit(i) DO
        f := f * 10 + (i - ORD("0"));
        ii := TroffInput.Getch(); i := TroffChars.Cbits(ii)
      END;
      (* the C goes on multiplying an infinity, or for ever if f is so
         large that f - 1 is f *)
      WHILE (f > 0) & (e <= MAX(LONGREAL)) DO e := e * 10; f := f - 1 END;
      IF k < 0 THEN e := 1 / e END
    END;
    IF (~x OR (parlevel = 0)) & (field = 0) THEN
      TroffInput.ch := ii; A2; RETURN
    END;
    c := i; scale := c; newscale := FALSE;
    IF (c = ORD("u")) OR x & (c = ORD("s")) THEN num := 1; den := 1
    ELSIF c = ORD("v") THEN num := TroffEnv.env.lss; den := 1
    ELSIF c = ORD("m") THEN num := em(); den := 1
    ELSIF c = ORD("n") THEN
      num := em();
      IF nroff THEN den := 1 ELSE den := 2 END
    ELSIF (c = ORD("p")) OR x & (c = ORD("z")) THEN num := inch; den := 72
    ELSIF c = ORD("i") THEN num := inch; den := 1
    ELSIF c = ORD("c") THEN num := inch * 50; den := 127
    ELSIF c = ORD("P") THEN num := inch; den := 6
    (* Didot points and ciceros, following H. R. Bosshard, Technische
       Grundlagen zur Satzherstellung, Berne 1980, p. 17; printer's
       points and picas, following Knuth *)
    ELSIF x & (c = ORD("D")) THEN num := inch * 24; den := 1621
    ELSIF x & (c = ORD("C")) THEN num := inch * 24 * 12; den := 1621
    ELSIF x & (c = ORD("t")) THEN num := inch * 100; den := 7227
    ELSIF x & (c = ORD("T")) THEN num := inch * 100 * 4; den := 2409
    ELSIF x & (c = ORD("M")) THEN num := em(); den := 100
    ELSIF x & (c = ORD(";")) THEN
      num := 1; den := 1; nosc := TRUE; newscale := TRUE
    ELSE  (* dfl *)
      IF field = 0 THEN TroffInput.ch := ii; A2; RETURN END;
      IF IsLetter(c) & TroffMsg.Warns(TroffMsg.WarnScale) THEN
        TroffMsg.Begin; RoffDiag.String("undefined scale indicator ");
        Char(c); TroffMsg.End;
        illscale := TRUE
      ELSE scale := 0
      END;
      num := dfact; TroffInput.ch := ii; den := dfactd
    END;
    IF ~newscale & (field = 0) THEN
      t := TroffInput.Getch();
      IF TroffChars.Cbits(t) # ORD(";") THEN
        IF t # 0 THEN TroffInput.Unget(t) END;
        TroffInput.ch := ii; A2; RETURN
      END;
      newscale := TRUE
    END;
    IF newscale THEN  (* (c;e) *)
      f0 := dfact; d0 := dfactd; n0 := noscale;
      dfact := num; dfactd := den;
      IF nosc THEN noscale := 1 ELSE noscale := 0 END;
      Atoi0x(flt, acc);
      dfact := f0; dfactd := d0; noscale := n0;
      RETURN
    END;
    IF (noscale # 0) & (scale # 0) & TroffMsg.Warns(TroffMsg.WarnSyntax) THEN
      TroffMsg.Begin; RoffDiag.String("ignoring scale indicator ");
      Char(scale); TroffMsg.End
    END
  END;
  (* aa *)
  IF neg THEN
    acc.n := -acc.n;
    IF flt THEN acc.f := -acc.f END
  END;
  IF noscale = 0 THEN
    IF ~flt THEN acc.n := Quot(acc.n * num, den)
    ELSE acc.f := acc.f * num / den
    END
  END;
  IF ~flt & (field # digits) & (digits > 0) THEN
    IF e # 1 THEN acc.n := Huge(e * acc.n) END;
    WHILE digits > 0 DO acc.n := Quot(acc.n, 10); DEC(digits) END
  ELSIF e # 1 THEN
    IF ~flt THEN acc.n := Int32(e * acc.n) ELSE acc.f := acc.f * e END
  END;
  IF abs # 0 THEN
    IF vflag # 0 THEN k := vpos() ELSE k := hpos() END;
    IF abs = 2 THEN k := -k END;
    acc.n := acc.n - k;
    IF flt THEN acc.f := acc.f - k END
  END;
  A2
END Atoi1;

(* ckph: a term, or an expression in parentheses *)
PROCEDURE Ckph(flt: BOOLEAN; VAR j: Acc);
VAR i: Tchar;
BEGIN
  i := Agetch();
  IF TroffChars.Cbits(i) = ORD("(") THEN
    INC(parlevel); Atoi0x(flt, j)
  ELSE Atoi1(i, flt, j)
  END
END Ckph;

(* _atoi0: an expression, to a character that is no operator, or to
   the ) that ends it *)
PROCEDURE Atoi0x(flt: BOOLEAN; VAR acc: Acc);
CONST
  Plus = 1; Minus = 2; Times = 3; Div = 4; Mod = 5; And = 6; Or = 7;
  Eq = 8; Gt = 9; Ge = 10; Lt = 11; Le = 12; Max = 13; Min = 14;
  Ne = 15;
VAR c, cnt, op: INTEGER; ii: Tchar; i: Acc; x: BOOLEAN;
BEGIN
  INC(TroffInput.noschr);
  i.n := 0; i.f := 0; acc := i;
  nonumb := FALSE; cnt := -1; x := TroffInput.xflag # 0;
  LOOP
    INC(cnt);
    ii := Agetch(); c := TroffChars.Cbits(ii);
    IF c = ORD(")") THEN DEC(parlevel); EXIT
    ELSIF c = ORD("(") THEN
      INC(parlevel); Atoi0x(flt, acc); op := 0
    ELSIF c = ORD("+") THEN op := Plus
    ELSIF c = ORD("-") THEN op := Minus
    ELSIF c = ORD("*") THEN op := Times
    ELSIF c = ORD("/") THEN op := Div
    ELSIF c = ORD("%") THEN op := Mod
    ELSIF c = ORD("&") THEN op := And
    ELSIF c = ORD(":") THEN op := Or
    ELSIF c = ORD("=") THEN
      ii := TroffInput.Getch();
      IF TroffChars.Cbits(ii) # ORD("=") THEN TroffInput.ch := ii END;
      op := Eq
    ELSIF c = ORD(">") THEN
      ii := TroffInput.Getch(); c := TroffChars.Cbits(ii);
      IF c = ORD("=") THEN op := Ge
      ELSIF x & (c = ORD("?")) THEN op := Max
      ELSE TroffInput.ch := ii; op := Gt
      END
    ELSIF c = ORD("<") THEN
      ii := TroffInput.Getch(); c := TroffChars.Cbits(ii);
      IF c = ORD("=") THEN op := Le
      ELSIF x & (c = ORD("?")) THEN op := Min
      ELSIF x & (c = ORD(">")) THEN op := Ne
      ELSE TroffInput.ch := ii; op := Lt
      END
    ELSE  (* the first term, or the end *)
      TroffInput.ch := ii;
      IF cnt # 0 THEN EXIT END;
      op := Plus
    END;
    IF op # 0 THEN
      Ckph(flt, i);
      IF nonumb THEN
        IF op >= Eq THEN acc.n := 0; IF flt THEN acc.f := 0 END END;
        EXIT
      END;
      CASE op OF
      | Plus:
        acc.n := acc.n + i.n;
        IF flt THEN acc.f := acc.f + i.f END
      | Minus:
        acc.n := acc.n - i.n;
        IF flt THEN acc.f := acc.f - i.f END
      | Times:
        IF ~flt THEN acc.n := acc.n * i.n ELSE acc.f := acc.f * i.f END
      | Div:
        IF ~flt & (i.n = 0) OR flt & (i.f = 0) THEN
          TroffMsg.Error("divide by zero.");
          acc.n := 0;
          IF flt THEN acc.f := 0 END
        ELSIF ~flt THEN acc.n := Quot(acc.n, i.n)
        ELSE acc.f := acc.f / i.f
        END
      | Mod:
        IF flt THEN acc.n := Huge(acc.f); i.n := Huge(i.f) END;
        IF i.n # 0 THEN acc.n := Rem(acc.n, i.n)
        ELSIF TroffMsg.Warns(TroffMsg.WarnRange) THEN
          TroffMsg.Error("modulo by zero.")
        END;
        IF flt THEN acc.f := acc.n END
      | And:
        acc.n := B((acc.n > 0) & (i.n > 0));
        IF flt THEN acc.f := acc.n END
      | Or:
        acc.n := B((acc.n > 0) OR (i.n > 0));
        IF flt THEN acc.f := acc.n END
      | Eq:
        acc.n := B(i.n = acc.n);
        IF flt THEN acc.f := B(i.f = acc.f) END
      | Gt, Ge:
        IF ~flt THEN
          IF op = Gt THEN acc.n := B(acc.n > i.n) ELSE acc.n := B(acc.n > i.n - 1) END
        ELSIF op = Gt THEN acc.f := B(acc.f > i.f)
        ELSE acc.f := B(acc.f >= i.f)
        END
      | Lt, Le:
        IF ~flt THEN
          IF op = Lt THEN acc.n := B(acc.n < i.n) ELSE acc.n := B(acc.n < i.n + 1) END
        ELSIF op = Lt THEN acc.f := B(acc.f < i.f)
        ELSE acc.f := B(acc.f <= i.f)
        END
      | Max:
        IF i.n > acc.n THEN acc.n := i.n END;
        IF flt & (i.f > acc.f) THEN acc.f := i.f END
      | Min:
        IF i.n < acc.n THEN acc.n := i.n END;
        IF flt & (i.f < acc.f) THEN acc.f := i.f END
      | Ne:
        acc.n := B(i.n # acc.n);
        IF flt THEN acc.f := B(i.f # acc.f) END
      END
    END
  END;
  IF TroffInput.noschr > 0 THEN DEC(TroffInput.noschr) END
END Atoi0x;

(* _atoi: an expression, with what is wrong with how it ends *)
PROCEDURE Atoi*(flt: BOOLEAN; VAR n: Acc);
VAR c: INTEGER;
BEGIN
  illscale := FALSE; whitexpr := 0; parlevel := 0; empty := TRUE;
  Atoi0x(flt, n);
  c := TroffChars.Cbits(TroffInput.ch);
  IF c = TroffChars.Right THEN
    IF ~empty & (nonumb OR (parlevel # 0))
        & TroffMsg.Warns(TroffMsg.WarnRightBrace) THEN
      TroffMsg.Error("\} terminates numerical expression")
    END
  ELSIF nonumb & (c # 0) & (c # ORD(" ")) & (c # Nl)
      & TroffMsg.Warns(TroffMsg.WarnNumber) & ~illscale THEN
    IF (c = ORD("T")) & tflg THEN
    ELSIF (c > ORD(" ")) & (c < 7FH) THEN
      TroffMsg.Begin; RoffDiag.String("illegal number, char "); Char(c);
      TroffMsg.End
    ELSE TroffMsg.Error("illegal number")
    END
  ELSIF TroffMsg.Warns(TroffMsg.WarnSyntax) THEN
    IF parlevel > 0 THEN TroffMsg.Error("missing ')'") END;
    IF parlevel < 0 THEN TroffMsg.Error("excess ')'") END;
    IF (TroffInput.xflag # 0) & (whitexpr # 0) & (parlevel # 0) THEN
      nonumb := TRUE
    END
  END;
  IF flt THEN
    IF ~nonumb & ((n.f < -FltMax) OR (n.f > FltMax)) THEN
      IF TroffMsg.Warns(TroffMsg.WarnNumber) THEN
        TroffMsg.Error("floating-point arithmetic overflow")
      END;
      IF TroffInput.xflag # 0 THEN nonumb := TRUE END
    END
  ELSIF ~nonumb & ((n.n < IntMin) OR (n.n > IntMax)) THEN
    IF TroffMsg.Warns(TroffMsg.WarnNumber) THEN
      TroffMsg.Error("arithmetic overflow")
    END;
    IF TroffInput.xflag # 0 THEN nonumb := TRUE END
  END
END Atoi;

(* hatoi: an int *)
PROCEDURE Hatoi*(): INTEGER;
VAR a: Acc;
BEGIN
  INC(TroffInput.lgf); Atoi(FALSE, a); DEC(TroffInput.lgf);
  RETURN Int(a.n)
END Hatoi;

(* atof: a float *)
PROCEDURE Atof*(): REAL;
VAR a: Acc;
BEGIN
  INC(TroffInput.lgf); Atoi(TRUE, a); DEC(TroffInput.lgf);
  RETURN SHORT(a.f)
END Atof;

(* atoi0: an expression, with nothing said of how it ends *)
PROCEDURE Atoi0*(): HUGEINT;
VAR a: Acc;
BEGIN
  whitexpr := 0; parlevel := 0;
  INC(TroffInput.lgf); Atoi0x(FALSE, a); DEC(TroffInput.lgf);
  RETURN a.n
END Atoi0;

(* atof0: as atoi0, for a floating-point expression. The C reads it as
   an integer one, and returns the floating value it never set, so that
   .if f is always false; poroff reads it as the manual says .if f does
   (PLAN.md, Phase 7.4, chunk 2, #1b) *)
PROCEDURE Atof0*(): LONGREAL;
VAR a: Acc;
BEGIN
  whitexpr := 0; parlevel := 0;
  INC(TroffInput.lgf); Atoi0x(TRUE, a); DEC(TroffInput.lgf);
  RETURN a.f
END Atof0;

(* quant: n rounded to a multiple of m, halves down *)
PROCEDURE Quant*(n, m: INTEGER): INTEGER;
VAR i: INTEGER; neg: BOOLEAN;
BEGIN
  neg := n < 0;
  IF neg THEN n := -n END;  (* MIN(INTEGER) stays itself, as in the C *)
  i := SHORT(Quot(n, m));
  IF n - m * i > m DIV 2 THEN INC(i) END;
  i := i * m;
  IF neg THEN i := -i END;
  RETURN i
END Quant;

(* _inumb: a number, which a + or - before makes relative to nv (fv for
   a floating-point one) if rel; rounded to res if an integer one.
   sign is 1 or -1 for a relative one, else 0. *)
PROCEDURE INumb(rel: BOOLEAN; nv: INTEGER; fv: REAL; flt: BOOLEAN;
  VAR sign: INTEGER; VAR i: Acc);
VAR ii: Tchar; j, f: INTEGER;
BEGIN
  f := 0;
  INC(TroffInput.lgf);
  IF rel THEN
    INC(TroffInput.noschr);
    ii := TroffInput.Getch(); j := TroffChars.Cbits(ii);
    IF j = ORD("+") THEN f := 1
    ELSIF j = ORD("-") THEN f := -1
    ELSE TroffInput.ch := ii
    END;
    IF TroffInput.noschr > 0 THEN DEC(TroffInput.noschr) END
  END;
  Atoi(flt, i);
  DEC(TroffInput.lgf);
  IF rel & (f # 0) THEN
    IF ~flt THEN i.n := nv + f * i.n ELSE i.f := fv + f * i.f END
  END;
  IF ~flt THEN i.n := Quant(Int(i.n), res) END;
  vflag := 0; res := 1; dfactd := 1; dfact := 1;
  IF nonumb THEN
    i.n := 0;
    IF flt THEN i.f := 0 END
  END;
  sign := f
END INumb;

(* inumb(&n): a number, relative to n if a sign is before it *)
PROCEDURE Inumb*(n: INTEGER): INTEGER;
VAR a: Acc; s: INTEGER;
BEGIN
  INumb(TRUE, n, 0, FALSE, s, a); RETURN Int(a.n)
END Inumb;

(* inumb(NULL): a number, a sign before it part of it *)
PROCEDURE Inumb0*(): INTEGER;
VAR a: Acc; s: INTEGER;
BEGIN
  INumb(FALSE, 0, 0, FALSE, s, a); RETURN Int(a.n)
END Inumb0;

(* inumb2: as Inumb, and the sign: 1, -1, or 0 for none *)
PROCEDURE Inumb2*(n: INTEGER; VAR relative: INTEGER): INTEGER;
VAR a: Acc;
BEGIN
  INumb(TRUE, n, 0, FALSE, relative, a); RETURN Int(a.n)
END Inumb2;

(* hnumb: a horizontal distance, in ems if no unit is given *)
PROCEDURE Hnumb*(n: INTEGER): INTEGER;
BEGIN
  dfact := em(); res := hor;
  RETURN Inumb(n)
END Hnumb;

PROCEDURE Hnumb0*(): INTEGER;
BEGIN
  dfact := em(); res := hor;
  RETURN Inumb0()
END Hnumb0;

(* vnumb: a vertical distance, in lines (v) if no unit is given *)
PROCEDURE Vnumb*(n: INTEGER): INTEGER;
BEGIN
  INC(vflag); dfact := TroffEnv.env.lss; res := vert;
  RETURN Inumb(n)
END Vnumb;

PROCEDURE Vnumb0*(): INTEGER;
BEGIN
  INC(vflag); dfact := TroffEnv.env.lss; res := vert;
  RETURN Inumb0()
END Vnumb0;

(* atop: a penalty *)
PROCEDURE Atop*(): REAL;
VAR t: REAL;
BEGIN
  INC(noscale); t := Atof(); DEC(noscale);
  IF t < -InfPenalty THEN t := SHORT(-InfPenalty)
  ELSIF t > InfPenalty THEN t := SHORT(InfPenalty)
  ELSE t := SHORT(t * PenalScale)
  END;
  RETURN t
END Atop;

(* The registers' requests *)

(* casnr1: .nr name value [increment], as .nrf for a floating-point
   one, .lnr and .lnrf for a local one in a macro *)
PROCEDURE Nr1(flt, local: BOOLEAN);
VAR rq, j, s: INTEGER; a: Acc; p: TroffRegs.Reg; b: BOOLEAN;
BEGIN
  INC(TroffInput.lgf);
  b := TroffInput.Skip(TRUE);
  rq := TroffInput.Getrq({0, 1});
  b := TroffInput.Skip(~local);
  p := TroffRegs.NrReg(rq, local);
  IF p = NIL THEN RETURN END;
  INumb(TRUE, p.val, p.fval, flt, s, a);
  IF nonumb THEN RETURN END;
  IF rq = TroffChars.Pair(ORD("."), ORD("g")) THEN
    gemu := (TroffInput.xflag # 0) & (a.n = 1)
  END;
  TroffRegs.SetValue(p, Int(a.n), SHORT(a.f), flt);
  (* It is common use in pre-processors and macro packages to append a
     unit to a number the user gave, for a default unit: the C stops
     here, so as not to warn of an illegal number. *)
  j := TroffChars.Cbits(TroffInput.ch);
  IF ~(IsLetter(j) & TroffMsg.Warns(TroffMsg.WarnScale)) THEN
    b := TroffInput.Skip(FALSE);
    Atoi(flt, a);
    IF ~nonumb THEN
      p := TroffRegs.NrReg(rq, local);
      TroffRegs.SetInc(p, Int(a.n), SHORT(a.f), flt)
    END
  END;
  TroffRegs.Watched(p)
END Nr1;

PROCEDURE CaseNr*;
BEGIN Nr1(FALSE, FALSE)
END CaseNr;

PROCEDURE CaseNrf*;
BEGIN Nr1(TRUE, FALSE)
END CaseNrf;

PROCEDURE CaseLnr*;
BEGIN Nr1(FALSE, TroffInput.InMacro())
END CaseLnr;

PROCEDURE CaseLnrf*;
BEGIN Nr1(TRUE, TroffInput.InMacro())
END CaseLnrf;

(* setr: \R'name value', as .nr name value *)
PROCEDURE SetR*;
VAR termc, rq, j: INTEGER; p: TroffRegs.Reg;
BEGIN
  INC(TroffInput.lgf);
  termc := TroffInput.Getach();
  rq := TroffInput.Getrq({0, 1});
  DEC(TroffInput.lgf);
  IF TroffInput.Skip(TRUE) THEN RETURN END;
  p := TroffRegs.FindR(rq);
  IF p = NIL THEN RETURN END;
  j := Inumb(p.val);
  IF nonumb THEN RETURN END;
  IF TroffInput.Getach() # termc THEN TroffInput.NoDelim(termc); RETURN END;
  p := TroffRegs.FindR(rq);
  TroffRegs.SetValue(p, j, 0, FALSE);
  TroffRegs.Watched(p)
END SetR;

(* caserr: .rr name ... *)
PROCEDURE CaseRr*;
VAR i: INTEGER; first: BOOLEAN;
BEGIN
  INC(TroffInput.lgf);
  first := TRUE;
  LOOP
    IF TroffInput.Skip(first) THEN EXIT END;
    first := FALSE;
    i := TroffInput.Getrq({1});
    IF i = 0 THEN EXIT END;
    TroffRegs.Remove(i)
  END
END CaseRr;

(* casernn: .rnn name new *)
PROCEDURE CaseRnn*;
VAR i, j: INTEGER; b: BOOLEAN;
BEGIN
  INC(TroffInput.lgf);
  b := TroffInput.Skip(TRUE);
  i := TroffInput.Getrq({});
  IF i = 0 THEN RETURN END;
  b := TroffInput.Skip(TRUE);
  j := TroffInput.Getrq({0});
  TroffRegs.Rename(i, j)
END CaseRnn;

(* caseaf: .af name format, the format digits (their number) or a
   letter *)
PROCEDURE CaseAf*;
VAR i, k, j: INTEGER; c: Tchar;
BEGIN
  INC(TroffInput.lgf);
  IF TroffInput.Skip(TRUE) THEN RETURN END;
  i := TroffInput.Getrq({0, 1});
  IF (i = 0) OR TroffInput.Skip(TRUE) THEN RETURN END;
  k := 0;
  c := TroffInput.Getch(); j := TroffChars.Cbits(c);
  IF ~TroffChars.IsChar(j) OR ~IsLetter(j) THEN
    TroffInput.ch := c;
    j := TroffChars.Cbits(TroffInput.Getch());
    WHILE IsDigit(j) DO INC(k); j := TroffChars.Cbits(TroffInput.Getch()) END
  END;
  IF k = 0 THEN k := j END;
  TroffRegs.SetFormat(i, k)
END CaseAf;

(* casealn: .aln new name *)
PROCEDURE CaseAln*;
VAR i, j: INTEGER;
BEGIN
  IF TroffInput.Skip(TRUE) THEN RETURN END;
  i := TroffInput.Getrq({0});
  IF TroffInput.Skip(TRUE) THEN RETURN END;
  j := TroffInput.Getrq({0});
  TroffRegs.Alias(i, j)
END CaseAln;

(* casewatchn: .watchn name ..., and .unwatchn *)
PROCEDURE Watchn(on: BOOLEAN);
VAR j: INTEGER;
BEGIN
  INC(TroffInput.lgf);
  IF TroffInput.Skip(TRUE) THEN RETURN END;
  REPEAT
    j := TroffInput.Getrq({0});
    IF (j = 0) OR (TroffRegs.FindR(j) = NIL) THEN RETURN END;
    TroffRegs.SetWatch(j, on)
  UNTIL TroffInput.Skip(FALSE)
END Watchn;

PROCEDURE CaseWatchn*;
BEGIN Watchn(TRUE)
END CaseWatchn;

PROCEDURE CaseUnwatchn*;
BEGIN Watchn(FALSE)
END CaseUnwatchn;

(* Warnings *)

(* the classes' names, warnnames, in its order: n's *)
PROCEDURE WarnName(name-: ARRAY OF CHAR; VAR n: INTEGER): BOOLEAN;
CONST
  Names = "none char number break delim el scale range syntax di mac reg right-brace missing input escape space font all w ";
VAR codes: ARRAY 20 OF INTEGER; i, j, k: INTEGER; s: ARRAY 120 OF CHAR;
BEGIN
  codes[0] := TroffMsg.WarnNone; codes[1] := TroffMsg.WarnChar;
  codes[2] := TroffMsg.WarnNumber; codes[3] := TroffMsg.WarnBreak;
  codes[4] := TroffMsg.WarnDelim; codes[5] := TroffMsg.WarnEl;
  codes[6] := TroffMsg.WarnScale; codes[7] := TroffMsg.WarnRange;
  codes[8] := TroffMsg.WarnSyntax; codes[9] := TroffMsg.WarnDi;
  codes[10] := TroffMsg.WarnMac; codes[11] := TroffMsg.WarnReg;
  codes[12] := TroffMsg.WarnRightBrace; codes[13] := TroffMsg.WarnMissing;
  codes[14] := TroffMsg.WarnInput; codes[15] := TroffMsg.WarnEscape;
  codes[16] := TroffMsg.WarnSpace; codes[17] := TroffMsg.WarnFont;
  codes[18] := TroffMsg.WarnAll; codes[19] := TroffMsg.WarnW;
  s := Names; i := 0; k := 0;
  WHILE s[i] # 0X DO
    j := 0;
    WHILE (s[i] # " ") & (name[j] = s[i]) DO INC(i); INC(j) END;
    IF (s[i] = " ") & (name[j] = 0X) THEN n := codes[k]; RETURN TRUE END;
    WHILE s[i] # " " DO INC(i) END;
    INC(i); INC(k)
  END;
  RETURN FALSE
END WarnName;

(* warn1: one of .warn's arguments: a number, or a class's name, with
   a + before it to add it, a - to take it away; TRUE to read no more *)
PROCEDURE Warn1(): BOOLEAN;
VAR c: Tchar; n, sign, i, k: INTEGER; name: ARRAY 1024 OF CHAR;
BEGIN
  c := TroffInput.Getch();
  IF TroffChars.Cbits(c) = ORD("-") THEN c := TroffInput.Getch(); sign := -1
  ELSIF TroffChars.Cbits(c) = ORD("+") THEN c := TroffInput.Getch(); sign := 1
  ELSIF TroffChars.Cbits(c) = 0 THEN RETURN TRUE
  ELSE sign := 0
  END;
  TroffInput.ch := c;
  n := Int(Atoi0());
  i := TroffChars.Cbits(TroffInput.ch);
  IF (i # 0) & (i # ORD(" ")) & (i # Nl) THEN
    IF c # TroffInput.ch THEN
      WHILE TroffInput.Getach() # 0 DO END;
      TroffMsg.Begin; RoffDiag.String("illegal number, char "); Char(i);
      TroffMsg.End;
      RETURN TRUE
    END;
    k := 0;
    LOOP
      IF k >= LEN(name) - 2 THEN EXIT END;
      i := TroffInput.Getach();
      IF i = 0 THEN EXIT END;
      name[k] := CHR(i MOD 100H); INC(k)
    END;
    name[k] := 0X;
    IF ~WarnName(name, n) THEN
      TroffMsg.Begin; RoffDiag.String("unknown warning category ");
      RoffDiag.String(name); TroffMsg.End;
      RETURN TRUE
    END
  END;
  IF sign = 1 THEN
    TroffMsg.warn := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, TroffMsg.warn) + SYSTEM.VAL(SET, n))
  ELSIF sign = -1 THEN
    TroffMsg.warn := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, TroffMsg.warn) - SYSTEM.VAL(SET, n))
  ELSE TroffMsg.warn := n
  END;
  RETURN FALSE
END Warn1;

(* casewarn: .warn, every class; .warn arguments *)
PROCEDURE CaseWarn*;
BEGIN
  IF TroffInput.Skip(FALSE) THEN TroffMsg.warn := TroffMsg.WarnW
  ELSE
    WHILE ~Warn1() & ~TroffInput.Skip(FALSE) DO END
  END
END CaseWarn;

(* .recursionlimit [depth [tail]]: control's limits, each 0 for none;
   a number left out is 0 *)
PROCEDURE CaseRecursionLimit*;
BEGIN
  IF TroffInput.Skip(TRUE) THEN END;
  INC(noscale);
  TroffInput.maxRecursionDepth := Hatoi();
  IF TroffInput.Skip(FALSE) THEN END;
  TroffInput.maxTailDepth := Hatoi();
  DEC(noscale)
END CaseRecursionLimit;

(* for TroffCopy: .shift's number, with no unit; FALSE if there is none *)
PROCEDURE NoScale(VAR n: INTEGER): BOOLEAN;
BEGIN
  INC(noscale); n := Hatoi(); DEC(noscale);
  RETURN ~nonumb
END NoScale;

BEGIN
  nonumb := FALSE; noscale := 0; dfact := 1; dfactd := 1; res := 1;
  vflag := 0; gemu := FALSE; tflg := FALSE; nroff := FALSE;
  inch := 72000; hor := 1; vert := 1;
  em := Em; vpos := VPos; hpos := HPos;
  illscale := FALSE; empty := TRUE; parlevel := 0; whitexpr := 0;
  TroffInput.hatoi := Hatoi; TroffCopy.number := NoScale
END TroffNum.

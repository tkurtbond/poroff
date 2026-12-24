MODULE TroffCopy;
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
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n3.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n3.c	1.181 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014 Steffen Nurpmeso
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
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n5.c	1.10	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n5.c	1.130 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014, 2015 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * Portions Copyright (c) 2017 Roy Fisher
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
(* TroffCopy: copy mode, and what getch's escapes do in it. From n1.c:
   getch's escapes (all but the ones the layers above give, through
   other), _setenv, _caseesc; n3.c: caseig, caseas, caseds, caseam,
   caselds, casede, copyb, copys, setstr, collect, seta, caseshift;
   n4.c: setn (_setn's reading of the name), setaf; n5.c: chget,
   caseec, caseeo, caseecs, caseecr. CDDL, as they are.

   Copy mode (TroffInput.copyf) is how a macro's or a string's text is
   read to be kept: the escapes that interpolate (\n, \*, \$, \g, \V)
   are done, comments are dropped, \\ becomes \, and every other escape
   is kept as written, the escape character and the character after it
   (Copy). Out of copy mode the same escapes are done here, and the
   rest are given to the layers above (other).

   The text of a definition is written into a TroffMacros.Def, as the
   C writes it at offset: copyb (.de, .am, .ig) to the line that ends
   it, copys (.ds, .as) to the line's end. A macro's arguments are
   read by collect into nxf, the frame its text is read in, and \$
   reads them back from the frame of the macro being read. *)

IMPORT RoffArgs, RoffDiag, RoffStrings, TroffChars, TroffMsg, TroffNames,
  TroffRegs, TroffMacros, TroffInput;

CONST
  Nl = 10;
  FlagString = 1;  FlagUsed = 2;  (* TroffMacros's *)

TYPE
  Tchar = TroffChars.Tchar;
  String = RoffStrings.String;

VAR
  clonef*: INTEGER;  (* the escapes are copied, as in copy mode, but for
    the first switch's: clonef *)
  tryglf*: INTEGER;  (* a glyph's name is being tried: tryglf *)
  defcf*: INTEGER;  (* a .char's text is being read: undefined escapes
    are copied *)
  fmtchar*: INTEGER;  (* a .char's character is being set or output:
    \newline gives a newline, and .bd and .cs do nothing *)
  dilev*: INTEGER;  (* the diversions being made: \\ is then \e, but
    in a \! line *)
  transf*: BOOLEAN;  (* a line begun by \! is being read: \\ is the
    escape character even in a diversion *)
  falsef*: INTEGER;  (* in a false branch: \n+ and \n- do not step *)
  prdblesc*: BOOLEAN;  (* \\ gives \e, as .ecs and groff's do *)
  ecs*: INTEGER;  (* the escape character .ecs saved *)

  escoff: ARRAY 95 OF BOOLEAN;  (* the escapes .escoff turned off, from
    the space *)
  t: TroffRegs.Chars;  (* the characters of a register's value *)

  (* the layers above *)
  olt*: PROCEDURE (): Tchar;  (* \P's: setolt *)
  other*: PROCEDURE (k: INTEGER; j: Tchar; VAR i: Tchar): BOOLEAN;  (* the
    escapes not done here, k the code of j, the character after the
    escape character, out of copy mode: FALSE to read on, or TRUE and
    the character in i. Undefined if NIL. *)
  number*: PROCEDURE (VAR n: INTEGER): BOOLEAN;  (* a number with no
    scale, as hatoi with noscale reads it: FALSE if there is none
    (nonumb) *)

(* The escape character and j, the character after it, as written: the
   escape is kept, to be done when the text is read *)
PROCEDURE Copy*(j: Tchar): Tchar;
BEGIN
  TroffInput.Unget(j);
  RETURN TroffMacros.eschar
END Copy;

(* getch's dfl: an escape not defined, j its character *)
PROCEDURE Undefined*(j: Tchar): Tchar;
BEGIN
  IF defcf # 0 THEN RETURN Copy(j) END;
  IF TroffMsg.Warns(TroffMsg.WarnEscape) THEN
    TroffMsg.Begin; RoffDiag.String("undefined escape sequence \");
    RoffDiag.Char(CHR(TroffChars.Cbits(j) MOD 100H)); TroffMsg.End
  END;
  RETURN j
END Undefined;

(* The arguments *)

(* The frame whose arguments \$ and .shift read: the first that is not
   a loop's *)
PROCEDURE ArgFrame(): TroffInput.Frame;
VAR s: TroffInput.Frame;
BEGIN
  s := TroffInput.frame;
  WHILE (s.loopf # {}) & (s # TroffInput.stk) DO s := s.pframe END;
  RETURN s
END ArgFrame;

(* Adds a, n characters, as an argument, argv[nt] *)
PROCEDURE AddArg(VAR argv: TroffInput.Argv; nt: INTEGER;
  a: TroffInput.Tchars; n: INTEGER);
VAR new: TroffInput.Argv; p: TroffInput.Tchars; k: INTEGER;
BEGIN
  IF argv = NIL THEN NEW(argv, 10)
  ELSIF nt >= LEN(argv^) THEN
    NEW(new, 2 * LEN(argv^));
    FOR k := 0 TO nt - 1 DO new[k] := argv[k] END;
    argv := new
  END;
  NEW(p, n + 1);
  FOR k := 0 TO n - 1 DO p[k] := a[k] END;
  p[n] := 0;
  argv[nt] := p
END AddArg;

(* _collect: the arguments of a macro or a string, to the line's end or
   to termc (the ] of \*[name args]), into nxf. Each is ended by a space
   or, if it began with ", by a " ("" in it is a "). An argument that
   is only \} gives none (the C's fix, \n(.$ counting it), and termc
   ends the last argument. An argument begun by termc is none, as in
   groff, where the C makes it an empty one: \*[s a ] has one argument
   (PLAN.md, Phase 7.3, #3a). *)
PROCEDURE Collect(termc: Tchar);
VAR i: Tchar; nt, n, k: INTEGER; quote, right, ended: BOOLEAN;
  sav: TroffInput.Frame; argv: TroffInput.Argv; a, new: TroffInput.Tchars;

  PROCEDURE Put(c: Tchar);
  BEGIN
    IF n >= LEN(a^) THEN
      NEW(new, 2 * LEN(a^));
      FOR k := 0 TO n - 1 DO new[k] := a[k] END;
      a := new
    END;
    a[n] := c; INC(n)
  END Put;

BEGIN
  INC(TroffInput.copyf);
  TroffInput.nxf.nargs := 0; TroffInput.nxf.argv := NIL;
  sav := TroffInput.nxf; TroffInput.nxf := TroffInput.NewFrame();
  nt := 0; argv := NIL; i := 0; ended := FALSE; NEW(a, 64);
  WHILE ~ended & ~TroffInput.Skip(FALSE) DO
    n := 0; quote := FALSE; right := FALSE;
    i := TroffInput.Getch();
    IF TroffChars.Cbits(i) = ORD('"') THEN quote := TRUE
    ELSE TroffInput.ch := i
    END;
    LOOP
      i := TroffInput.Getch();
      IF (termc # 0) & ~quote & (i = termc) THEN
        IF n > 0 THEN AddArg(argv, nt, a, n); INC(nt) END;
        ended := TRUE; EXIT
      END;
      IF TroffInput.nlflg OR ~quote & (TroffChars.Cbits(i) = ORD(" ")) THEN
        EXIT
      END;
      IF quote & (TroffChars.Cbits(i) = ORD('"')) THEN
        i := TroffInput.Getch();
        IF TroffChars.Cbits(i) # ORD('"') THEN TroffInput.ch := i; EXIT END
      END;
      IF TroffChars.Cbits(i) = TroffChars.Right THEN right := TRUE
      ELSE Put(i)
      END
    END;
    IF ~ended & (~right OR (n # 0)) THEN AddArg(argv, nt, a, n); INC(nt) END
  END;
  IF (termc # 0) & (i # termc) THEN TroffInput.NoDelim(SHORT(termc)) END;
  TroffInput.nxf := sav;
  sav.nargs := nt; sav.argv := argv;
  DEC(TroffInput.copyf)
END Collect;

(* collect: a macro's arguments, to the line's end *)
PROCEDURE CollectLine;
BEGIN
  Collect(0)
END CollectLine;

(* Pushes back the argument k (from 0) of s *)
PROCEDURE PushArg(s: TroffInput.Frame; k: INTEGER);
VAR a: TroffInput.Tchars; n: INTEGER;
BEGIN
  a := s.argv[k]; n := 0;
  WHILE a[n] # 0 DO INC(n) END;
  TroffInput.Pushback(a^, n)
END PushArg;

(* Adds c to s at s[n] *)
PROCEDURE Append(VAR s: String; VAR n: INTEGER; c: INTEGER);
VAR new: String;
BEGIN
  IF n + 1 >= LEN(s^) THEN
    NEW(new, 2 * LEN(s^)); COPY(s^, new^); s := new
  END;
  s[n] := CHR(c); INC(n); s[n] := 0X
END Append;

(* What the C's int makes of n: its low 32 bits, with their sign *)
PROCEDURE Wrap(n: HUGEINT): HUGEINT;
BEGIN
  n := n MOD 100000000H;
  IF n >= 80000000H THEN n := n - 100000000H END;
  RETURN n
END Wrap;

(* An escape's argument may not have a space or a newline in it: groff's
   error, the space dropped, the newline read next. TRUE if j is one. *)
PROCEDURE SpaceOrNl(j: Tchar): BOOLEAN;
VAR c: INTEGER;
BEGIN
  c := TroffChars.Cbits(j);
  IF c = ORD(" ") THEN
    TroffMsg.Error(
      "a space character is not allowed in an escape sequence argument");
    RETURN TRUE
  ELSIF c = Nl THEN
    TroffMsg.Error(
      "a newline character is not allowed in an escape sequence argument");
    TroffInput.ch := j;
    RETURN TRUE
  END;
  RETURN FALSE
END SpaceOrNl;

(* TRUE if s, n characters, is digits; otherwise groff's error *)
PROCEDURE Digits(s: String; n: INTEGER): BOOLEAN;
VAR k: INTEGER;
BEGIN
  IF n = 0 THEN
    TroffMsg.Error("empty escape sequence argument"); RETURN FALSE
  END;
  k := 0;
  WHILE (k < n) & (s[k] >= "0") & (s[k] <= "9") DO INC(k) END;
  IF k < n THEN
    TroffMsg.Begin;
    RoffDiag.String("invalid positional argument number in copy mode '");
    RoffDiag.String(s^); RoffDiag.Char("'");
    TroffMsg.End;
    RETURN FALSE
  END;
  RETURN TRUE
END Digits;

(* seta: \$n, \$(nn, \$[n...], \$*, \$@, \$0. Under groff's ways a
   string's frame without arguments is passed over, so that \$ in a
   string reads its macro's. Under -x, a number that isn't digits, or
   has a space or a newline in it, is groff's error and gives nothing,
   where the C makes a number of any characters and takes the newline
   as one (PLAN.md, Phase 7.3, #5a). *)
PROCEDURE SetA;
VAR s: TroffInput.Frame; c, i, k: INTEGER; n: HUGEINT; q, x: BOOLEAN;
  nm: String; j: Tchar;
BEGIN
  s := TroffInput.frame;
  LOOP
    IF s = TroffInput.stk THEN EXIT
    ELSIF s.loopf # {} THEN s := s.pframe
    ELSIF (TroffInput.gflag # 0) & (s.contp # NIL)
        & (FlagString IN s.contp.flags) & (s.nargs = 0) THEN
      s := s.pframe
    ELSE EXIT
    END
  END;
  j := TroffInput.Getch(); c := TroffChars.Cbits(j);
  x := TroffInput.xflag # 0;
  IF x & SpaceOrNl(j) THEN RETURN END;
  NEW(nm, 8); nm[0] := 0X; k := 0;
  q := c = ORD("@");
  IF ((c = ORD("@")) OR (c = ORD("*"))) & (TroffInput.xflag # 0) THEN
    FOR i := s.nargs TO 1 BY -1 DO
      IF q THEN TroffInput.CPushback('"') END;
      PushArg(s, i - 1);
      IF q THEN TroffInput.CPushback('"') END;
      IF i > 1 THEN TroffInput.CPushback(" ") END
    END;
    RETURN
  ELSIF (c = ORD("(")) & x THEN
    i := 0;
    REPEAT
      j := TroffInput.Getch(); c := TroffChars.Cbits(j);
      IF SpaceOrNl(j) THEN RETURN END;
      Append(nm, k, c MOD 100H); i := 10 * i + (c - ORD("0"))
    UNTIL k = 2;
    IF ~Digits(nm, k) THEN RETURN END
  ELSIF (c = ORD("[")) & x THEN
    n := 0;
    LOOP
      j := TroffInput.Getch(); c := TroffChars.Cbits(j);
      IF (c = ORD("]")) OR (c = 0) THEN EXIT END;
      IF SpaceOrNl(j) THEN RETURN END;
      Append(nm, k, c MOD 100H);
      n := Wrap(10 * n + (c - ORD("0")))
    END;
    IF ~Digits(nm, k) THEN RETURN END;
    i := SHORT(n)
  ELSE
    IF x THEN
      Append(nm, k, c MOD 100H);
      IF ~Digits(nm, k) THEN RETURN END
    END;
    i := c - ORD("0")
  END;
  IF (i > 0) & (i <= s.nargs) THEN PushArg(s, i - 1)
  ELSIF i = 0 THEN
    nm := TroffNames.Name(s.mname); TroffInput.CPushback(nm^)
  END
END SetA;

(* caseshift: .shift n, the arguments from n+1 on becoming the first.
   With n above their number, there are none left, as in groff, where
   the C leaves them all (PLAN.md, Phase 7.3, #4a). *)
PROCEDURE CaseShift*;
VAR s: TroffInput.Frame; i, j: INTEGER;
BEGIN
  s := ArgFrame(); i := 1;
  IF TroffInput.Skip(FALSE) THEN i := 1
  ELSIF (number = NIL) OR ~number(i) THEN RETURN
  END;
  IF (i > 0) & (i <= s.nargs) THEN
    DEC(s.nargs, i);
    FOR j := 1 TO s.nargs DO s.argv[j-1] := s.argv[j+i-1] END
  ELSIF i > s.nargs THEN s.nargs := 0
  END
END CaseShift;

(* \n(.$, the arguments of the macro being read *)
PROCEDURE NArgs(VAR v: TroffRegs.Value);
VAR s: TroffInput.Frame;
BEGIN
  s := ArgFrame(); v.kind := TroffRegs.Int; v.i := s.nargs
END NArgs;

(* The interpolating escapes *)

(* setstr: \*x, \*(xx, \*[name args] *)
PROCEDURE SetStr;
VAR m: TroffMacros.Macro; i: INTEGER; space: BOOLEAN; c: Tchar;
BEGIN
  INC(TroffInput.lgf);
  i := TroffInput.Getsn2(space, TRUE, FALSE);
  m := NIL;
  IF i # 0 THEN m := TroffMacros.FindMn(i) END;
  IF (m = NIL) OR (m.body = NIL) THEN
    IF space THEN
      REPEAT c := TroffInput.Getch()
      UNTIL (TroffChars.Cbits(c) = ORD("]")) OR TroffInput.nlflg;
      IF TroffInput.nlflg THEN TroffInput.NoDelim(ORD("]")) END
    END;
    TroffMacros.NoSuch(i);
    DEC(TroffInput.lgf)
  ELSE
    IF space THEN Collect(ORD("]")) ELSE TroffInput.nxf.nargs := 0 END;
    DEC(TroffInput.lgf);
    INCL(m.flags, FlagUsed);
    TroffInput.Pushi(m, i, m.flags)
  END
END SetStr;

(* setn: \nx, \n(xx, \n[name], each with + or - after the n to step the
   register first. Under -x, a space or a newline where the name or its
   + or - should be is groff's error, and nothing is interpolated; the
   C drops it and reads the name after it (\n x is \nx). *)
PROCEDURE SetN;
VAR i, f: INTEGER;
BEGIN
  f := 0;
  INC(TroffInput.noschr);
  i := TroffInput.Getach();
  IF i = ORD("+") THEN f := 1
  ELSIF i = ORD("-") THEN f := -1
  ELSIF (i = 0) & (TroffInput.xflag # 0) & (TroffInput.ch # 0)
      & SpaceOrNl(TroffInput.ch) THEN
    (* groff's error, where the C drops the space and reads the name
       after it (PLAN.md, Phase 7.3, #5a) *)
    IF TroffChars.Cbits(TroffInput.ch) = ORD(" ") THEN TroffInput.ch := 0 END;
    IF TroffInput.noschr > 0 THEN DEC(TroffInput.noschr) END;
    RETURN
  ELSE TroffInput.ch := i
  END;
  IF TroffInput.noschr > 0 THEN DEC(TroffInput.noschr) END;
  IF falsef # 0 THEN f := 0 END;
  i := TroffInput.Getsn(TRUE);
  IF i = 0 THEN RETURN END;
  TroffRegs.Clean(t);
  TroffRegs.Interpolate(i, f, t);
  IF t.n > 0 THEN TroffInput.Pushback(t.c^, t.n) END
END SetN;

(* setaf: \gx, a register's format *)
PROCEDURE SetAF;
VAR c: CHAR; n: INTEGER;
BEGIN
  TroffRegs.FormatOf(TroffInput.Getsn(FALSE), c, n);
  WHILE n > 0 DO TroffInput.Unget(ORD(c)); DEC(n) END
END SetAF;

(* _setenv: \Vx, \V(xx, \V[name], an environment variable's value.
   \V(xx names the variable xx, as in groff, where the C names "(x" and
   leaves the second x as text (PLAN.md, Phase 7.3, #2a). *)
PROCEDURE SetEnv;
VAR delim, c, n: INTEGER; name, v: String;
BEGIN
  delim := TroffInput.Getach();
  IF delim = 0 THEN RETURN END;
  NEW(name, 32); name[0] := 0X; n := 0;
  IF delim = ORD("[") THEN
    LOOP
      c := TroffInput.Getach();
      IF c = 0 THEN TroffInput.NoDelim(ORD("]")); EXIT END;
      IF c = ORD("]") THEN EXIT END;
      Append(name, n, c)
    END
  ELSIF delim = ORD("(") THEN
    c := TroffInput.Getach();
    IF c # 0 THEN
      Append(name, n, c); c := TroffInput.Getach();
      IF c # 0 THEN Append(name, n, c) END
    END
  ELSE
    Append(name, n, delim)
  END;
  v := RoffArgs.Getenv(name^);
  IF v # NIL THEN TroffInput.CPushback(v^) END
END SetEnv;

(* getch's escapes: TroffInput's escape hook, from ge *)
PROCEDURE Escape(VAR i: Tchar): BOOLEAN;
VAR j: Tchar; k, x: INTEGER;

  (* gx: c, with j's size and font *)
  PROCEDURE Gx(c: Tchar): BOOLEAN;
  BEGIN
    i := TroffChars.SetSfbits(c, TroffChars.Sfbits(j));
    RETURN TRUE
  END Gx;

BEGIN
  LOOP
    j := TroffInput.Getch0();
    IF TroffChars.IsMot(j) THEN i := j; RETURN TRUE END;
    k := TroffChars.Cbits(j); x := TroffInput.xflag;
    IF (k >= 32) & (k <= 126) & escoff[k-32] THEN
      IF (clonef # 0) OR (TroffInput.copyf # 0) OR (tryglf # 0) THEN
        i := Copy(j)
      ELSE i := j
      END;
      RETURN TRUE
    END;
    (* what copy mode does too, and clonef *)
    IF k = Nl THEN  (* concealed newline *)
      IF fmtchar # 0 THEN i := Nl; RETURN TRUE END;
      RETURN FALSE
    ELSIF k = ORD("{") THEN RETURN Gx(TroffChars.Left)
    ELSIF k = ORD("}") THEN RETURN Gx(TroffChars.Right)
    ELSIF (k = ORD("#")) & (x # 0) OR (k = ORD('"')) THEN
      (* a comment, \# with its newline *)
      REPEAT i := TroffInput.Getch0() UNTIL TroffChars.Cbits(i) = Nl;
      IF k = ORD("#") THEN RETURN FALSE END;
      TroffInput.nlflg := TRUE; TroffInput.tailflg := TroffChars.IsTail(i);
      RETURN TRUE
    ELSIF k = ORD("e") THEN RETURN Gx(TroffChars.Presc)
    ELSIF k = ORD(" ") THEN RETURN Gx(TroffChars.Unpad)
    ELSIF (k = ORD("~")) & (x # 0) THEN RETURN Gx(TroffChars.Stretch)
    ELSIF k = ORD("'") THEN RETURN Gx(TroffMacros.acute)
    ELSIF k = ORD("`") THEN RETURN Gx(TroffMacros.grave)
    ELSIF k = ORD("_") THEN RETURN Gx(TroffMacros.under)
    ELSIF k = ORD("-") THEN RETURN Gx(TroffMacros.minus)
    ELSIF k = ORD("&") THEN RETURN Gx(TroffChars.Filler)
    ELSIF (k = ORD(")")) & (x # 0) THEN
      RETURN Gx(TroffChars.With(TroffChars.Filler, TroffChars.TranBit))
    ELSIF k = ORD("c") THEN RETURN Gx(TroffChars.Cont)
    ELSIF k = ORD("!") THEN RETURN Gx(TroffChars.XPar)
    ELSIF k = ORD("t") THEN i := TroffChars.Tab; RETURN TRUE
    ELSIF k = ORD("a") THEN i := TroffChars.Leader; RETURN TRUE
    ELSIF k = ORD("%") THEN i := TroffChars.Ohc; RETURN TRUE
    ELSIF (k = ORD(":")) & (x # 0) THEN
      i := TroffChars.With(TroffChars.Ohc, TroffChars.BlBit); RETURN TRUE
    END;
    IF clonef # 0 THEN i := Copy(j); RETURN TRUE END;
    (* what copy mode does too *)
    IF k = ORD("n") THEN SetN; RETURN FALSE
    ELSIF k = ORD("*") THEN SetStr; RETURN FALSE
    ELSIF k = ORD("$") THEN SetA; RETURN FALSE
    ELSIF k = TroffChars.Esc THEN  (* \\ *)
      (* The C gives \e in a \! line too, so a register or string kept
         by \\ for when the diversion is read back is never read, and
         mm's requests that do so fail. groff gives the escape
         character (PLAN.md, Phase 17.17, #3a). *)
      IF prdblesc OR (dilev # 0) & ~transf THEN RETURN Gx(TroffChars.Presc) END;
      RETURN Gx(TroffMacros.eschar)
    ELSIF k = ORD("g") THEN SetAF; RETURN FALSE
    ELSIF (k = ORD("P")) & (x # 0) & (olt # NIL) THEN i := olt(); RETURN TRUE
    ELSIF (k = ORD("V")) & (x # 0) THEN SetEnv; RETURN FALSE
    ELSIF k = ORD(".") THEN RETURN Gx(ORD("."))
    END;
    IF TroffInput.copyf # 0 THEN i := Copy(j); RETURN TRUE END;
    (* \E out of copy mode is the escape it stands for: ge *)
    IF (k # ORD("E")) OR (x = 0) THEN
      IF other # NIL THEN RETURN other(k, j, i) END;
      i := Undefined(j); RETURN TRUE
    END
  END
END Escape;

(* Definitions *)

(* copyb: the text of .de, .am and .ig, to the line that is the escape
   character's . and the end's name (.. or the name given). The end's
   line is not kept, and a 0 ends the text; the last newline is marked
   TAILBIT, so that a macro called on the last line is a tail call. If
   store, the text goes into d. The end's name, or '.'. *)
PROCEDURE CopyB(VAR d: TroffMacros.Def; store: BOOLEAN): INTEGER;
VAR i, j, state, req, savoff, tailoff: INTEGER; ii, tailc: Tchar;
  mn: String;
BEGIN
  IF TroffInput.Skip(FALSE) THEN j := ORD(".")
  ELSE
    j := TroffInput.Getrq({0});
    IF j = 0 THEN j := ORD(".") END
  END;
  req := j; mn := TroffNames.Name(req);
  INC(TroffInput.copyf);
  TroffInput.Flushi;
  TroffInput.nlflg := FALSE;
  (* state 0: on to the line's end; 1: a . is looked for; 2: the end's
     name's characters *)
  state := 1; savoff := 0; tailoff := -1; tailc := 0; j := 0;
  LOOP
    ii := TroffInput.Getch();
    IF TroffInput.abandoned THEN EXIT END;
    i := TroffChars.Cbits(ii);
    IF (state = 2) & (mn[j] = 0X) THEN
      TroffInput.ch := ii;
      IF TroffInput.Getach() = 0 THEN EXIT END;
      state := 0
    ELSIF i = Nl THEN
      state := 1;
      TroffInput.nlflg := FALSE;
      IF store THEN tailoff := d.pos END;
      tailc := ii;
      ii := TroffChars.Without(ii, TroffChars.TailBit)
    ELSIF (state = 1) & (i = ORD(".")) THEN
      INC(state);
      IF store THEN savoff := d.pos END;
      j := 0
    ELSIF (state = 2) & (i = ORD(mn[j])) THEN
      INC(j)
    ELSIF (state = 2) & ((i = ORD(" ")) OR (i = TroffChars.Tab)) THEN
    ELSE
      state := 0
    END;
    IF store THEN TroffMacros.Put(d, ii) END
  END;
  IF store THEN
    d.pos := savoff;
    TroffMacros.Put(d, 0);
    IF tailoff >= 0 THEN
      d.pos := tailoff;
      TroffMacros.Put(d, TroffChars.With(tailc, TroffChars.TailBit))
    END
  END;
  DEC(TroffInput.copyf);
  RETURN req
END CopyB;

(* copys: the text of .ds and .as, the rest of the line, a " at its
   start dropped *)
PROCEDURE CopyS(VAR d: TroffMacros.Def);
VAR i: Tchar;
BEGIN
  INC(TroffInput.copyf);
  IF ~TroffInput.Skip(FALSE) THEN
    i := TroffInput.Getch();
    IF TroffChars.Cbits(i) # ORD('"') THEN TroffMacros.Put(d, i) END;
    LOOP
      i := TroffInput.Getch();
      IF TroffChars.Cbits(i) = Nl THEN EXIT END;
      TroffMacros.Put(d, i)
    END
  END;
  TroffMacros.Put(d, 0);
  DEC(TroffInput.copyf)
END CopyS;

(* casede: .de, .am (app), .ds, .as (ds, app), .lds (dl). The C's dl is
   a global that casede clears only when finds is reached, so a .lds
   with no name left it set for the next definition; here it is the
   one request's. As in the C, lgf is left raised. *)
PROCEDURE De(ds, app, dl: BOOLEAN);
VAR d: TroffMacros.Def; i, req: INTEGER; how: SET; b: BOOLEAN;
BEGIN
  req := ORD(".");
  INC(TroffInput.lgf);
  b := TroffInput.Skip(TRUE);
  i := TroffInput.Getrq({0});
  IF i = 0 THEN RETURN END;
  how := {};
  IF app THEN INCL(how, TroffMacros.Append) END;
  IF dl THEN INCL(how, TroffMacros.Local) END;
  IF ~TroffMacros.Finds(i, TRUE, ~ds, how, d) THEN RETURN END;
  IF ds THEN CopyS(d) ELSE req := CopyB(d, TRUE) END;
  TroffMacros.Done(d, i, ds);
  IF req # ORD(".") THEN b := TroffInput.Control(req, TRUE) END
END De;

PROCEDURE CaseDe*;
BEGIN De(FALSE, FALSE, FALSE)
END CaseDe;

PROCEDURE CaseAm*;
BEGIN De(FALSE, TRUE, FALSE)
END CaseAm;

PROCEDURE CaseDs*;
BEGIN De(TRUE, FALSE, FALSE)
END CaseDs;

PROCEDURE CaseAs*;
BEGIN De(TRUE, TRUE, FALSE)
END CaseAs;

PROCEDURE CaseLds*;
BEGIN De(TRUE, FALSE, TroffInput.MacFrame() # TroffInput.stk)
END CaseLds;

(* caseig: .ig, the text read as .de's and dropped *)
PROCEDURE CaseIg*;
VAR d: TroffMacros.Def; i: INTEGER; b: BOOLEAN;
BEGIN
  i := CopyB(d, FALSE);
  IF i # ORD(".") THEN b := TroffInput.Control(i, TRUE) END
END CaseIg;

(* The escape character *)

(* chget: the character a request gives, or c if there is none. As in
   the C, charf is left set. *)
PROCEDURE Chget*(c: INTEGER): INTEGER;
VAR i: Tchar;
BEGIN
  TroffInput.charf := TRUE;
  IF TroffInput.Skip(FALSE) THEN TroffInput.ch := 0; RETURN c END;
  i := TroffInput.Getch();
  IF TroffChars.IsMot(i) OR (TroffChars.Cbits(i) = ORD(" "))
      OR (TroffChars.Cbits(i) = Nl) THEN
    TroffInput.ch := i; RETURN c
  END;
  RETURN TroffChars.Cbits(i)
END Chget;

PROCEDURE CaseEc*;
BEGIN TroffMacros.eschar := Chget(ORD("\"))
END CaseEc;

PROCEDURE CaseEo*;
BEGIN TroffMacros.eschar := 0
END CaseEo;

PROCEDURE CaseEcs*;
BEGIN ecs := TroffMacros.eschar
END CaseEcs;

PROCEDURE CaseEcr*;
BEGIN TroffMacros.eschar := ecs
END CaseEcr;

(* _caseesc: .escoff and .escon, the escapes named turned off or on.
   An escape turned off is the character itself, or kept as written in
   copy mode. The message for a character that can't be one is on one
   line, where the C's has a newline before "; line ..." (PLAN.md,
   Phase 7.3, #6a). *)
PROCEDURE Esc(off: BOOLEAN);
VAR c: INTEGER;
BEGIN
  IF TroffInput.Skip(TRUE) THEN RETURN END;
  LOOP
    c := TroffChars.Cbits(TroffInput.Getch());
    IF (c < 32) OR (c > 126) THEN
      TroffMsg.Begin; RoffDiag.String("Invalid character '");
      RoffDiag.Char(CHR(c MOD 100H)); RoffDiag.String("' for .esc");
      IF off THEN RoffDiag.String("off") ELSE RoffDiag.String("on") END;
      TroffMsg.End
    ELSE
      escoff[c-32] := off
    END;
    IF TroffInput.Skip(FALSE) THEN EXIT END
  END
END Esc;

PROCEDURE CaseEscoff*;
BEGIN Esc(TRUE)
END CaseEscoff;

PROCEDURE CaseEscon*;
BEGIN Esc(FALSE)
END CaseEscon;

VAR k: INTEGER;
BEGIN
  clonef := 0; tryglf := 0; defcf := 0; fmtchar := 0; dilev := 0;
  transf := FALSE;
  falsef := 0; prdblesc := FALSE; ecs := ORD("\");
  FOR k := 0 TO LEN(escoff) - 1 DO escoff[k] := FALSE END;
  olt := NIL; other := NIL; number := NIL;
  TroffInput.escape := Escape; TroffInput.collect := CollectLine;
  TroffRegs.Enter(".$", NArgs)
END TroffCopy.

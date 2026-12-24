MODULE TroffEscapes;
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
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t6.c	1.194 (gritter) 2/7/10
 *)
(*
 * Changes Copyright (c) 2014 Carsten Kunze <carsten.kunze at arcor.de>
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
(* TroffEscapes: the escapes getch does out of copy mode, the last two
   of its switches: TroffCopy's other hook. From n1.c: getch's switches
   after copy mode's, setuc (\U), setgA (\A, \I), setB (\B), issame,
   setxon (\X), setyon (\Y); n9.c: setz (\z), eat, readpenalty,
   getpenalty, setpenalty and setdpenal (\j, \J), mkxfunc, pushinlev
   and popinlev (\@{, \@}), storerq, fetchrq; n4.c: moflo; and
   troff.d/t6.c: vmot, hmot, mot (\v, \h), sethl (\u, \r, \d),
   makem, xlss (\x). CDDL, as they are.

   The escapes that need a font's widths, the sizes and fonts, or the
   line builder (\s, \f, \H, \S, \w, \0, \(, \[, \C, \N, \l, \L, \D,
   \b, \o, \Z, \A's anchor, \T, \W, and \U's \(aq and \(ga) are done by
   the layers that have those, through the hooks below; while a hook
   is NIL its escape is undefined. On a terminal (TroffNum.nroff),
   \/, \,, \| and \^ are nothing, and \u, \d and \r move by its
   half-line, as n1.c's and n6.c's are under NROFF. *)

IMPORT RoffDiag, RoffStrings, TroffChars, TroffMsg, TroffNames, TroffRegs,
  TroffEnv, TroffMacros, TroffInput, TroffCopy, TroffNum;

CONST
  Nl = 10;
  NC = 1024;  (* \X's buffer, its XON and its 0 *)
  InfPenalty0 = 1000000;  (* INFPENALTY0 *)

TYPE
  Tchar = TroffChars.Tchar;
  Fn* = PROCEDURE (): Tchar;
  Hook* = PROCEDURE;

VAR
  (* the layers above *)
  setch*: PROCEDURE (k: INTEGER): Tchar;  (* \(, \[ and \C, k the
    character after the escape: a character, or 0 *)
  setabs*: Fn;  (* \N *)
  setps*, setfont*, setwd*: Hook;  (* \s, \f (setfont(0)), \w *)
  setht*, setslant*: Fn;  (* \H, \S *)
  width*: PROCEDURE (i: Tchar): INTEGER;  (* for \0 *)
  setline*, setvline*, setdraw*, setbra*, setov*: Hook;  (* \l, \L, \D,
    \b, \o *)
  setanchor*, setlink*, setulink*, setZ*: Fn;  (* \A, \T, \W, \Z: 0 to
    read on *)
  special*: PROCEDURE (name: ARRAY OF CHAR): Tchar;  (* the special
    character name, with chbits, or 0: setuc's chtab *)
  mchbits*: Hook;  (* chbits made again, after \@} *)
  halfline*: INTEGER;  (* a terminal's half-line, for \u, \d, \r *)

(* mkxfunc: an extended function f with s in the size bits *)
PROCEDURE MkXFunc*(f, s: INTEGER): Tchar;
BEGIN
  RETURN TroffChars.SetSbits(TroffChars.SetFbits(TroffChars.XFunc, f), s)
END MkXFunc;

(* storerq: the request i pushed back, as an RQ function *)
PROCEDURE StoreRq*(i: INTEGER);
BEGIN
  TroffInput.Unget(MkXFunc(TroffChars.RQ, i))
END StoreRq;

(* fetchrq: the request in an RQ function, or 0 *)
PROCEDURE FetchRq*(t: Tchar): INTEGER;
BEGIN
  IF TroffChars.IsMot(t) OR ~TroffChars.IsXFunc(t, TroffChars.RQ) THEN
    RETURN 0
  END;
  RETURN TroffChars.Sbits(t)
END FetchRq;

(* issame: c is the delimiter d: neither a motion, with .char's
   characters as what they stand for, the same code, and for two
   functions the same function *)
PROCEDURE IsSame*(c, d: Tchar): BOOLEAN;
BEGIN
  IF TroffChars.IsMot(c) OR TroffChars.IsMot(d) THEN RETURN FALSE END;
  IF TroffMacros.charOut # NIL THEN
    WHILE TroffChars.IsXFunc(c, TroffChars.Char) DO
      c := TroffMacros.charOut(TroffChars.Sbits(c))
    END;
    WHILE TroffChars.IsXFunc(d, TroffChars.Char) DO
      d := TroffMacros.charOut(TroffChars.Sbits(d))
    END
  END;
  IF TroffChars.Cbits(c) # TroffChars.Cbits(d) THEN RETURN FALSE END;
  IF TroffChars.Cbits(c) = TroffChars.XFunc THEN
    RETURN TroffChars.Fbits(c) = TroffChars.Fbits(d)
  END;
  RETURN TRUE
END IsSame;

(* The delimiter missing: nodelim's %c of the tchar, its low byte *)
PROCEDURE NoDelim*(d: Tchar);
BEGIN
  TroffInput.NoDelim(SHORT(d MOD 100H))
END NoDelim;

(* eat: the input up to the delimiter c, or the line's end; the
   character it stopped at. A missing delimiter (but a space) is
   warned of. *)
PROCEDURE Eat*(c: Tchar): Tchar;
VAR i: Tchar;
BEGIN
  REPEAT i := TroffInput.Getch()
  UNTIL IsSame(i, c) OR (TroffChars.Cbits(i) = Nl);
  IF (TroffChars.Cbits(c) # ORD(" ")) & ~IsSame(i, c) THEN NoDelim(c) END;
  RETURN i
END Eat;

(* Motions *)

(* moflo: a motion past MaxMot, under -x *)
PROCEDURE MoFlo(): Tchar;
BEGIN
  IF TroffMsg.Warns(TroffMsg.WarnRange) THEN
    TroffMsg.Error("value too large for motion")
  END;
  RETURN TroffChars.SAbsMot(TroffChars.MaxMot)
END MoFlo;

(* sabsmot, the macro: with -x, a motion too large is moflo's; without,
   its bits as they come *)
PROCEDURE SAbsMot*(n: HUGEINT): Tchar;
BEGIN
  IF (TroffInput.xflag # 0) & (n > TroffChars.MaxMot) THEN RETURN MoFlo() END;
  RETURN TroffChars.SAbsMot(n)
END SAbsMot;

(* makem: a motion of i, vertical if vflag *)
PROCEDURE Makem*(i: INTEGER): Tchar;
VAR j: Tchar;
BEGIN
  j := ABS(LONG(i));
  j := TroffChars.With(SAbsMot(j), TroffChars.Mot);
  IF i < 0 THEN j := TroffChars.With(j, TroffChars.NMot) END;
  IF TroffNum.vflag # 0 THEN j := TroffChars.With(j, TroffChars.VMot) END;
  RETURN j
END Makem;

(* mot: \h'n' and \v'n', the delimiter read first; 0 for no motion *)
PROCEDURE Mot(): Tchar;
VAR i, c, delim: Tchar; j, n: INTEGER;
BEGIN
  j := TroffNum.hor;
  (* nroff's mot (n6.c) reads both delimiters with noschr raised *)
  IF TroffNum.nroff THEN INC(TroffInput.noschr) END;
  delim := TroffInput.Getch();
  IF TroffNum.nroff & (TroffInput.noschr # 0) THEN DEC(TroffInput.noschr) END;
  n := TroffNum.Hatoi();
  IF n # 0 THEN
    IF TroffNum.vflag # 0 THEN j := TroffNum.vert END;
    i := Makem(TroffNum.Quant(n, j))
  ELSE i := 0
  END;
  IF TroffNum.nroff THEN INC(TroffInput.noschr) END;
  c := TroffInput.Getch();
  IF TroffNum.nroff & (TroffInput.noschr # 0) THEN DEC(TroffInput.noschr) END;
  IF ~IsSame(c, delim) THEN NoDelim(delim) END;
  TroffNum.vflag := 0; TroffNum.dfact := 1;
  RETURN i
END Mot;

(* vmot: \v, in v by default *)
PROCEDURE Vmot(): Tchar;
BEGIN
  TroffNum.dfact := TroffEnv.env.lss; INC(TroffNum.vflag);
  RETURN Mot()
END Vmot;

(* hmot: \h, in m by default *)
PROCEDURE Hmot(): Tchar;
BEGIN
  TroffNum.dfact := TroffNum.em();
  RETURN Mot()
END Hmot;

(* sethl: \u, \r and \d, half an em up, an em up, half an em down;
   on a terminal, its half-line (n6.c) *)
PROCEDURE SetHl(k: INTEGER): Tchar;
VAR j: INTEGER; i: Tchar;
BEGIN
  IF TroffNum.nroff THEN j := halfline ELSE j := TroffNum.em() DIV 2 END;
  IF k = ORD("u") THEN j := -j ELSIF k = ORD("r") THEN j := -2 * j END;
  INC(TroffNum.vflag);
  i := Makem(j);
  TroffNum.vflag := 0;
  RETURN i
END SetHl;

(* xlss: \x'n', an HX with the space after it as a vertical motion,
   which is read next; the delimiters are read, not checked *)
PROCEDURE Xlss(): Tchar;
VAR i: INTEGER; c: Tchar;
BEGIN
  c := TroffInput.Getch();
  TroffNum.dfact := TroffEnv.env.lss;
  i := TroffNum.Quant(TroffNum.Hatoi(), TroffNum.vert);
  TroffNum.dfact := 1;
  c := TroffInput.Getch();
  IF i >= 0 THEN
    c := TroffChars.With(TroffChars.With(SAbsMot(i), TroffChars.Mot),
      TroffChars.VMot)
  ELSE
    c := TroffChars.With(TroffChars.With(TroffChars.With(SAbsMot(-LONG(i)),
      TroffChars.Mot), TroffChars.VMot), TroffChars.NMot)
  END;
  TroffInput.Unget(c);
  RETURN TroffChars.HX
END Xlss;

(* Characters *)

(* setz: \z, the next character with no width *)
PROCEDURE SetZ(): Tchar;
VAR i: Tchar;
BEGIN
  i := TroffInput.Getch();
  IF ~TroffChars.IsMot(i) & (TroffChars.Cbits(i) # TroffEnv.env.ohc) THEN
    i := TroffChars.With(i, TroffChars.ZBit)
  END;
  RETURN i
END SetZ;

(* strtol(b, &bp, 16), its value cut to the C's int, and whether bp is
   at b's end *)
PROCEDURE Hex(b-: ARRAY OF CHAR; VAR n: INTEGER): BOOLEAN;
CONST LongMax = 7FFFFFFFFFFFFFFFH;
VAR i, d, start: INTEGER; neg, over: BOOLEAN; v: HUGEINT;

  PROCEDURE Digit(c: CHAR): INTEGER;
  BEGIN
    IF (c >= "0") & (c <= "9") THEN RETURN ORD(c) - ORD("0")
    ELSIF (c >= "a") & (c <= "f") THEN RETURN ORD(c) - ORD("a") + 10
    ELSIF (c >= "A") & (c <= "F") THEN RETURN ORD(c) - ORD("A") + 10
    END;
    RETURN -1
  END Digit;

BEGIN
  i := 0;
  WHILE (b[i] = " ") OR (b[i] >= 09X) & (b[i] <= 0DX) DO INC(i) END;
  neg := FALSE;
  IF (b[i] = "+") OR (b[i] = "-") THEN neg := b[i] = "-"; INC(i) END;
  (* 0x is taken only with a digit after it; else the 0 alone *)
  IF (b[i] = "0") & ((b[i+1] = "x") OR (b[i+1] = "X"))
      & (Digit(b[i+2]) >= 0) THEN
    INC(i, 2)
  END;
  start := i; v := 0; over := FALSE;
  LOOP
    d := Digit(b[i]);
    IF d < 0 THEN EXIT END;
    IF ~over & (v > (LongMax - d) DIV 16) THEN over := TRUE END;
    IF ~over THEN v := v * 16 + d END;
    INC(i)
  END;
  IF i = start THEN n := 0; RETURN b[0] = 0X END;
  IF over THEN
    IF neg THEN v := -LongMax - 1 ELSE v := LongMax END
  ELSIF neg THEN v := -v
  END;
  n := SHORT(v MOD 100000000H);
  IF n >= 80000000H THEN DEC(n, 100000000H) END;
  RETURN b[i] = 0X
END Hex;

(* setuc: \U'hex', a character by its Unicode code; 0 if none *)
PROCEDURE SetUc(): Tchar;
VAR c, d: INTEGER; b: ARRAY NC + 1 OF CHAR; i, n: INTEGER;
  r: Tchar;
BEGIN
  r := 0; i := 0;
  d := TroffInput.Getach();
  REPEAT
    c := TroffInput.Getach();
    IF i >= NC THEN RETURN r END;
    b[i] := CHR(c); INC(i)
  UNTIL (c = 0) OR (c = d);
  DEC(i); b[i] := 0X;
  IF (i = 0) OR (c # d) THEN RETURN r END;
  IF ~Hex(b, n) OR (n = 0) THEN RETURN r END;
  IF TroffNum.nroff THEN  (* n1.c's setuc under NROFF *)
    IF TroffInput.setuc0 # NIL THEN r := TroffInput.setuc0(n) END
  ELSIF n = ORD("'") THEN
    IF special # NIL THEN r := special("aq") END
  ELSIF n = ORD("`") THEN
    IF special # NIL THEN r := special("ga") END
  ELSIF n = ORD("-") THEN r := TroffMacros.minus
  ELSIF TroffInput.setuc0 # NIL THEN r := TroffInput.setuc0(n)
  END;
  RETURN r
END SetUc;

(* setxon: \X'text', the text pushed back between XON and XOFF, each
   character with no width, a space as an unpaddable one *)
PROCEDURE SetXon;
VAR buf: ARRAY NC OF Tchar; n, k: INTEGER; c, delim: Tchar;
BEGIN
  c := TroffInput.Getch();
  IF TroffChars.IsMot(c) THEN RETURN END;
  delim := c;
  n := 0; buf[n] := TroffChars.XOn; INC(n);
  TroffInput.charf := TRUE;
  LOOP
    c := TroffInput.Getch(); k := TroffChars.Cbits(c);
    IF IsSame(c, delim) OR (k = Nl) OR (n >= NC - 1) THEN EXIT END;
    IF k = ORD(" ") THEN c := TroffChars.SetCbits(c, TroffChars.Unpad) END;
    buf[n] := TroffChars.With(c, TroffChars.ZBit); INC(n)
  END;
  IF ~IsSame(c, delim) THEN NoDelim(delim) END;
  TroffInput.charf := FALSE;
  buf[n] := TroffChars.XOff; INC(n);
  TroffInput.Pushback(buf, n)
END SetXon;

(* setyon: \Y(xx, the macro xx to be copied through *)
PROCEDURE SetYon(): Tchar;
BEGIN
  StoreRq(TroffInput.Getsn(FALSE));
  RETURN MkXFunc(TroffChars.YOn, 0)
END SetYon;

(* Tests *)

(* setgA: \A'name' and \I'name': 1 if what is between the delimiters
   could be a name *)
PROCEDURE SetGA(): INTEGER;
VAR c, delim: Tchar; k, y: INTEGER;
BEGIN
  y := 1;
  INC(TroffInput.lgf);
  delim := TroffInput.Getch();
  IF TroffChars.IsMot(delim) THEN DEC(TroffInput.lgf); RETURN 0 END;
  LOOP
    c := TroffInput.Getch(); k := TroffChars.Cbits(c);
    IF IsSame(c, delim) OR TroffInput.nlflg THEN EXIT END;
    IF TroffChars.IsMot(c) OR (k < 32) & (k IN {16, 17, 18, 20, 21, 23})
        OR (k = ORD(" ")) OR (k >= 80H) THEN
      y := 0
    END
  END;
  IF TroffInput.nlflg THEN y := 0 END;
  DEC(TroffInput.lgf);
  RETURN y
END SetGA;

(* setB: \B'expr': 1 if what is between the delimiters is a number *)
PROCEDURE SetB(): INTEGER;
VAR c, delim: Tchar; y: INTEGER; n: HUGEINT;
BEGIN
  y := 1;
  INC(TroffInput.lgf);
  delim := TroffInput.Getch();
  IF TroffChars.IsMot(delim) THEN DEC(TroffInput.lgf); RETURN 0 END;
  n := TroffNum.Atoi0();
  IF TroffNum.nonumb THEN y := 0 END;
  LOOP
    c := TroffInput.Getch();
    IF ~TroffChars.IsMot(c) & IsSame(c, delim) THEN EXIT END;
    y := 0;
    IF TroffInput.nlflg THEN EXIT END
  END;
  DEC(TroffInput.lgf);
  RETURN y
END SetB;

(* Penalties *)

(* readpenalty: a penalty, relative to the default, kept from
   -INFPENALTY0 to INFPENALTY0 and stored above it *)
PROCEDURE ReadPenalty(VAR val: INTEGER): BOOLEAN;
VAR n, t: INTEGER;
BEGIN
  IF TroffEnv.env.dpenal # 0 THEN t := TroffEnv.env.dpenal - InfPenalty0 - 1
  ELSE t := 0
  END;
  INC(TroffNum.noscale);
  n := TroffNum.Inumb(t);
  DEC(TroffNum.noscale);
  IF TroffNum.nonumb THEN RETURN FALSE END;
  IF n > InfPenalty0 THEN n := InfPenalty0
  ELSIF n < -InfPenalty0 THEN n := -InfPenalty0
  END;
  val := n + InfPenalty0 + 1;
  RETURN TRUE
END ReadPenalty;

PROCEDURE GetPenalty(VAR val: INTEGER): BOOLEAN;
VAR c, delim: Tchar;
BEGIN
  delim := TroffInput.Getch();
  IF TroffChars.IsMot(delim) THEN RETURN FALSE END;
  IF ~ReadPenalty(val) THEN RETURN FALSE END;
  c := TroffInput.Getch();
  IF ~IsSame(c, delim) THEN NoDelim(delim); RETURN FALSE END;
  RETURN TRUE
END GetPenalty;

(* setpenalty: \j'n' *)
PROCEDURE SetPenalty(): Tchar;
VAR n: INTEGER;
BEGIN
  IF GetPenalty(n) THEN RETURN MkXFunc(TroffChars.Penalty, n) END;
  RETURN 0
END SetPenalty;

(* setdpenal: \J'n', the default penalty *)
PROCEDURE SetDPenal(): Tchar;
VAR n: INTEGER;
BEGIN
  n := TroffEnv.env.dpenal;
  IF GetPenalty(n) THEN
    TroffEnv.env.dpenal := n;
    RETURN MkXFunc(TroffChars.DPenal, n)
  END;
  TroffEnv.env.dpenal := n;
  RETURN 0
END SetDPenal;

(* Inline environments *)

(* pushinlev: \@{, the sizes, fonts and the rest kept *)
PROCEDURE PushInLev;
VAR t: TroffEnv.InLevs; k: INTEGER;
BEGIN
  IF TroffEnv.env.ninlev >= TroffEnv.env.ainlev THEN
    INC(TroffEnv.env.ainlev, 4);
    NEW(t, TroffEnv.env.ainlev);
    FOR k := 0 TO TroffEnv.env.ninlev - 1 DO t[k] := TroffEnv.env.inlevp[k] END;
    TroffEnv.env.inlevp := t
  END;
  k := TroffEnv.env.ninlev;
  TroffEnv.env.inlevp[k].apts := TroffEnv.env.apts;
  TroffEnv.env.inlevp[k].apts1 := TroffEnv.env.apts1;
  TroffEnv.env.inlevp[k].pts := TroffEnv.env.pts;
  TroffEnv.env.inlevp[k].pts1 := TroffEnv.env.pts1;
  TroffEnv.env.inlevp[k].font := TroffEnv.env.font;
  TroffEnv.env.inlevp[k].font1 := TroffEnv.env.font1;
  TroffEnv.env.inlevp[k].cc := TroffEnv.env.cc;
  TroffEnv.env.inlevp[k].c2 := TroffEnv.env.c2;
  TroffEnv.env.inlevp[k].ohc := TroffEnv.env.ohc;
  TroffEnv.env.inlevp[k].hyf := TroffEnv.env.hyf;
  TroffEnv.env.inlevp[k].tabc := TroffEnv.env.tabc;
  TroffEnv.env.inlevp[k].dotc := TroffEnv.env.dotc;
  TroffEnv.env.inlevp[k].dpenal := TroffEnv.env.dpenal;
  INC(TroffEnv.env.ninlev)
END PushInLev;

(* popinlev: \@}, what \@{ kept back; a DPENAL function if the default
   penalty changes, else 0 *)
PROCEDURE PopInLev(): Tchar;
VAR c: Tchar; k: INTEGER;
BEGIN
  c := 0;
  DEC(TroffEnv.env.ninlev);
  IF TroffEnv.env.ninlev < 0 THEN TroffEnv.env.ninlev := 0; RETURN c END;
  k := TroffEnv.env.ninlev;
  IF TroffEnv.env.dpenal # TroffEnv.env.inlevp[k].dpenal THEN
    c := MkXFunc(TroffChars.DPenal, TroffEnv.env.inlevp[k].dpenal)
  END;
  TroffEnv.env.apts := TroffEnv.env.inlevp[k].apts;
  TroffEnv.env.apts1 := TroffEnv.env.inlevp[k].apts1;
  TroffEnv.env.pts := TroffEnv.env.inlevp[k].pts;
  TroffEnv.env.pts1 := TroffEnv.env.inlevp[k].pts1;
  TroffEnv.env.font := TroffEnv.env.inlevp[k].font;
  TroffEnv.env.font1 := TroffEnv.env.inlevp[k].font1;
  TroffEnv.env.cc := TroffEnv.env.inlevp[k].cc;
  TroffEnv.env.c2 := TroffEnv.env.inlevp[k].c2;
  TroffEnv.env.ohc := TroffEnv.env.inlevp[k].ohc;
  TroffEnv.env.hyf := TroffEnv.env.inlevp[k].hyf;
  TroffEnv.env.tabc := TroffEnv.env.inlevp[k].tabc;
  TroffEnv.env.dotc := TroffEnv.env.inlevp[k].dotc;
  TroffEnv.env.dpenal := TroffEnv.env.inlevp[k].dpenal;
  IF mchbits # NIL THEN mchbits END;
  IF TroffEnv.env.ninlev = 0 THEN
    TroffEnv.env.inlevp := NIL; TroffEnv.env.ainlev := 0
  END;
  RETURN c
END PopInLev;

(* getch *)

(* getch's dfl: the escape k undefined, j the character it returns *)
PROCEDURE Dfl(k: INTEGER; j: Tchar; VAR i: Tchar): BOOLEAN;
BEGIN
  IF TroffCopy.defcf # 0 THEN i := TroffCopy.Copy(j); RETURN TRUE END;
  IF TroffMsg.Warns(TroffMsg.WarnEscape) THEN
    TroffMsg.Begin; RoffDiag.String("undefined escape sequence \");
    RoffDiag.Char(CHR(k MOD 100H)); TroffMsg.End
  END;
  i := j;
  RETURN TRUE
END Dfl;

(* A function's result: FALSE (read on) if it is 0 *)
PROCEDURE Ret(r: Tchar; VAR i: Tchar): BOOLEAN;
BEGIN
  i := r; RETURN r # 0
END Ret;

(* A hook's escape: the hook's result, or undefined while it is NIL *)
PROCEDURE Call(f: Fn; k: INTEGER; j: Tchar; VAR i: Tchar): BOOLEAN;
BEGIN
  IF f = NIL THEN RETURN Dfl(k, j, i) END;
  RETURN Ret(f(), i)
END Call;

PROCEDURE Do(h: Hook; k: INTEGER; j: Tchar; VAR i: Tchar): BOOLEAN;
BEGIN
  IF h = NIL THEN RETURN Dfl(k, j, i) END;
  h; RETURN FALSE
END Do;

(* gx: c, with j's size and font *)
PROCEDURE Gx(c: Tchar; j: Tchar; VAR i: Tchar): BOOLEAN;
BEGIN
  i := TroffChars.SetSfbits(c, TroffChars.Sfbits(j)); RETURN TRUE
END Gx;

(* \F, \m, \M under groff's ways: read, and not done *)
PROCEDURE Unimplemented(k: INTEGER);
VAR n: INTEGER; s: RoffStrings.String;
BEGIN
  n := TroffInput.Getsn(FALSE);
  IF (n > 0) & TroffMsg.Warns(TroffMsg.WarnEscape) THEN
    s := TroffNames.Name(n);
    TroffMsg.Begin; RoffDiag.String("\"); RoffDiag.Char(CHR(k));
    RoffDiag.String("["); RoffDiag.String(s^);
    RoffDiag.String("] unimplemented"); TroffMsg.End
  END
END Unimplemented;

(* getch's escapes after copy mode's: TroffCopy's other hook, k the
   code of j, the character after the escape character. FALSE to read
   on (the C's g0), or TRUE and the character in i. *)
PROCEDURE Other(k: INTEGER; j: Tchar; VAR i: Tchar): BOOLEAN;
VAR x, k1: INTEGER; p, hp: TroffRegs.Reg; c: Tchar; g: BOOLEAN;
BEGIN
  IF TroffInput.bol THEN TroffInput.escAtBol := TRUE END;
  x := TroffInput.xflag;
  g := (TroffInput.gflag # 0) OR TroffNum.gemu;
  (* what tryglf leaves to be done *)
  IF (k = ORD("[")) OR (k = ORD("C")) OR (k = ORD("(")) THEN
    IF TroffCopy.defcf # 0 THEN i := TroffCopy.Copy(j); RETURN TRUE END;
    IF ((k = ORD("[")) & (x = 0)) OR (setch = NIL) THEN RETURN Dfl(k, j, i) END;
    i := setch(k);
    IF (i = 0) & (TroffCopy.tryglf = 0) THEN RETURN FALSE END;
    i := TroffInput.SetChar(i);
    RETURN TRUE
  ELSIF k = ORD("U") THEN
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    i := SetUc();
    RETURN (i # 0) OR (TroffCopy.tryglf # 0)
  ELSIF k = ORD("N") THEN
    IF setabs = NIL THEN RETURN Dfl(k, j, i) END;
    RETURN Gx(setabs(), j, i)
  ELSIF k = ORD("E") THEN  (* without -x; with it, TroffCopy's *)
    RETURN Dfl(k, j, i)
  END;
  IF TroffCopy.tryglf # 0 THEN i := TroffCopy.Copy(j); RETURN TRUE END;
  CASE CHR(k) OF
  | "X": SetXon; RETURN FALSE
  | "Y":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    i := SetYon(); RETURN TRUE
  | "p": TroffEnv.env.spread := 1; RETURN FALSE
  | "s": RETURN Do(setps, k, j, i)
  | "H": IF setht = NIL THEN RETURN Dfl(k, j, i) END; i := setht(); RETURN TRUE
  | "S":
    IF setslant = NIL THEN RETURN Dfl(k, j, i) END;
    i := setslant(); RETURN TRUE
  | "f": RETURN Do(setfont, k, j, i)
  | "w": RETURN Do(setwd, k, j, i)
  | "v": RETURN Ret(Vmot(), i)
  | "h": RETURN Ret(Hmot(), i)
  | "z": i := SetZ(); RETURN TRUE
  | "l": RETURN Do(setline, k, j, i)
  | "L": RETURN Do(setvline, k, j, i)
  | "D": RETURN Do(setdraw, k, j, i)
  | "b": RETURN Do(setbra, k, j, i)
  | "o": RETURN Do(setov, k, j, i)
  | "k":
    p := TroffRegs.FindR(TroffInput.Getsn(TRUE));
    IF p # NIL THEN
      hp := TroffRegs.Get(TroffRegs.HP);
      p.val := hp.val; TroffRegs.Watched(p)
    END;
    RETURN FALSE
  | "0":
    IF width = NIL THEN RETURN Dfl(k, j, i) END;
    i := Makem(width(TroffChars.SetCbits(TroffEnv.env.chbits, ORD("0"))));
    RETURN TRUE
  | "/":
    IF TroffNum.nroff THEN  (* on a terminal, \/ and \, are nothing *)
      IF ~g THEN RETURN Dfl(k, j, i) END; RETURN FALSE
    END;
    IF TroffInput.gflag = 0 THEN RETURN Dfl(k, j, i) END;
    i := Makem(TroffNum.em() DIV 12); RETURN TRUE
  | ",":
    IF ~g THEN RETURN Dfl(k, j, i) END;
    IF TroffNum.nroff THEN RETURN FALSE END;
    i := Makem(0); RETURN TRUE
  | "|":
    IF TroffNum.nroff THEN RETURN FALSE END;  (* nor \| and \^ *)
    i := Makem(TroffNum.em() DIV 6); RETURN TRUE
  | "^":
    IF TroffNum.nroff THEN RETURN FALSE END;
    i := Makem(TroffNum.em() DIV 12); RETURN TRUE
  | "x": RETURN Ret(Xlss(), i)
  | "u", "r", "d": i := SetHl(k); RETURN TRUE
  | "I":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Gx(SetGA() + ORD("0"), j, i)
  | "A":
    IF TroffInput.gflag # 0 THEN RETURN Gx(SetGA() + ORD("0"), j, i) END;
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Call(setanchor, k, j, i)
  | "B":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Gx(SetB() + ORD("0"), j, i)
  | "F", "m", "M":
    IF ~g THEN RETURN Dfl(k, j, i) END;
    Unimplemented(k); RETURN FALSE
  | "T":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Call(setlink, k, j, i)
  | "R":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    TroffNum.SetR; RETURN FALSE
  | "W":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Call(setulink, k, j, i)
  | "Z":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Call(setZ, k, j, i)
  | "j":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Ret(SetPenalty(), i)
  | "J":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    RETURN Ret(SetDPenal(), i)
  | "@":
    IF x = 0 THEN RETURN Dfl(k, j, i) END;
    c := TroffInput.Getch0(); k1 := TroffChars.Cbits(c);
    IF k1 = ORD("{") THEN PushInLev; RETURN FALSE
    ELSIF k1 = ORD("}") THEN RETURN Ret(PopInLev(), i)
    END;
    IF TroffMsg.Warns(TroffMsg.WarnEscape) THEN
      TroffMsg.Begin;
      RoffDiag.String("undefined inline environment function \@");
      RoffDiag.Char(CHR(k1 MOD 100H)); TroffMsg.End
    END;
    TroffInput.Unget(c);
    RETURN Dfl(k1, j, i)
  | ";":
    IF x # 0 THEN RETURN FALSE END;
    RETURN Dfl(k, j, i)
  ELSE
    RETURN Dfl(k, j, i)
  END
END Other;

BEGIN
  TroffCopy.other := Other; halfline := 0
END TroffEscapes.

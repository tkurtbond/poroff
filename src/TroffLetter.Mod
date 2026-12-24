MODULE TroffLetter;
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
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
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
 * Changes Copyright (c) 2014, 2015 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * Portions Copyright (c) 2017 Roy Fisher
 *)
(*	from OpenSolaris "n4.c	1.8	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n4.c	1.102 (gritter) 10/23/09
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
(* TroffLetter: the requests of letter spacing and shapes, and of the
   word spaces' room. From t6.c: caseletadj, caseletspc, caseletshp,
   caseletcalc, caseletstren, caseletthresh, casewrdspc, casewsmark
   and casewswarn, and the paragraphs' settings, casewsmin,
   casewscalc, caselastlinestretch, caseoverrunpenalty,
   caselinepenalty, caselooseness, caseelppen, caseadjpenalty,
   caseadjlapenalty, caseletpen, caseexhyp and caserhanglevel; n4.c:
   the registers .lshmin, .lshmax, .lspmin, .lspmax, .letcalc,
   .letstren, .letthreshlwr, .letthreshupr, .wsupr, .wslwr, .wsmark,
   .wswarn, .wswarnlwr, .wswarnupr, and the paragraphs' (.letss is
   TroffWidth's). CDDL, as they are. TroffLine's letshrink, letgrow
   and the word spaces' mark and warning use what they set, and so do
   the paragraphs.

   The limits are in 1/LAFACT of a letter's size: .letadj 95 18 98
   105 102's numbers are percents, read with dfact LAFACT/100, and
   kept as what they allow from 100%: lspmin 500 lets a letter's
   space shrink by 5% of its size. *)

IMPORT C := TroffChars, I := TroffInput, N := TroffNum, E := TroffEnv,
  R := TroffRegs, W := TroffWidth, T := TroffMain;

CONST
  LaFact = 10000;  (* the C's LAFACT *)
  PenalScale = 1.0D0 / 50;  (* PENALSCALE *)
  Space = 20H;

(* .letadj lmin smin smax lmax ...: the C's caseletadj. Its five
   numbers are the letter space's least, the shapes' least, the word
   space's size (in 1/36 em, unscaled), the shapes' most and the letter
   space's most; none, or a first of 0, turns it off *)
PROCEDURE CaseLetadj;
VAR s, n, x, l, h: INTEGER;
BEGIN
  N.dfact := LaFact DIV 100;
  IF I.Skip(FALSE) THEN n := 0 ELSE n := N.Hatoi() END;
  IF n = 0 THEN
    E.env.letspsz := 0; E.env.letsps := 0;
    E.env.lspmin := 0; E.env.lspmax := 0;
    E.env.lshmin := 0; E.env.lshmax := 0
  ELSIF ~I.Skip(TRUE) THEN
    N.dfact := LaFact DIV 100;
    l := N.Hatoi();
    IF ~I.Skip(TRUE) THEN
      INC(N.noscale); s := N.Hatoi(); DEC(N.noscale);
      IF ~I.Skip(TRUE) THEN
        N.dfact := LaFact DIV 100;
        x := N.Hatoi();
        IF ~I.Skip(TRUE) THEN
          N.dfact := LaFact DIV 100;
          h := N.Hatoi();
          E.env.letspsz := s;
          E.env.lspmin := LaFact - n;
          E.env.lspmax := x - LaFact;
          E.env.lshmin := LaFact - l;
          E.env.lshmax := h - LaFact;
          s := E.env.spacesz;
          E.env.spacesz := E.env.letspsz;
          W.ZapWCache(TRUE);
          E.env.letsps := W.Width(C.SetCbits(E.env.chbits, Space));
          E.env.spacesz := s;
          W.ZapWCache(TRUE);
          E.env.sps := W.Width(C.SetCbits(E.env.chbits, Space));
          W.ZapWCache(TRUE)
        END
      END
    END
  END;
  N.dfact := 1
END CaseLetadj;

(* .letspc and .letshp: the least and the most, in percent, of the
   letter space (lspmin, lspmax) or the shapes (lshmin, lshmax); one
   not a number, or not above 0, is left *)
PROCEDURE Limits(VAR min, max: INTEGER);
VAR n: INTEGER;
BEGIN
  N.dfact := LaFact DIV 100;
  N.noscale := 0;
  IF ~I.Skip(TRUE) THEN
    n := N.Hatoi();
    IF ~N.nonumb & (n > 0) THEN min := LaFact - n END;
    IF ~I.Skip(FALSE) THEN
      N.dfact := LaFact DIV 100;
      n := N.Hatoi();
      IF ~N.nonumb & (n > 0) THEN max := n - LaFact END
    END
  END;
  N.dfact := 1
END Limits;

PROCEDURE CaseLetspc;
BEGIN
  Limits(E.env.lspmin, E.env.lspmax)
END CaseLetspc;

PROCEDURE CaseLetshp;
BEGIN
  Limits(E.env.lshmin, E.env.lshmax)
END CaseLetshp;

(* .letcalc n: letshrink's and letgrow's way, 0 to 4 *)
PROCEDURE CaseLetcalc;
VAR n: INTEGER;
BEGIN
  N.noscale := 1;
  IF ~I.Skip(FALSE) THEN
    n := N.Hatoi();
    IF ~N.nonumb & (n >= 0) & (n <= 4) THEN E.env.letcalc := n END
  END;
  N.noscale := 0
END CaseLetcalc;

(* .letstren n: the share, in percent, .letcalc 1 to 4 take in the
   letters; 0 their share of the line's width; none 100 *)
PROCEDURE CaseLetstren;
VAR s: REAL;
BEGIN
  N.noscale := 1;
  IF ~I.Skip(FALSE) THEN
    s := N.Atof();
    IF ~N.nonumb THEN
      IF s < 0 THEN s := 0 END;
      E.env.letstren := LONG(s) / 100
    END
  ELSE E.env.letstren := 1
  END;
  N.noscale := 0
END CaseLetstren;

(* .letthresh lwr upr: the word spaces' share, in percent, before
   .letcalc 2 to 4 take some in the letters: lwr 1 to 100, upr 100 to
   200 *)
PROCEDURE CaseLetthresh;
VAR n: REAL;
BEGIN
  N.noscale := 1;
  IF ~I.Skip(FALSE) THEN
    n := N.Atof();
    IF ~N.nonumb THEN
      IF n < 1 THEN n := 1 END;
      IF n > 100 THEN n := 100 END;
      E.env.letthreshlwr := LONG(n) / 100
    END;
    IF ~I.Skip(FALSE) THEN
      n := N.Atof();
      IF ~N.nonumb THEN
        IF n < 100 THEN n := 100 END;
        IF n > 200 THEN n := 200 END;
        E.env.letthreshupr := LONG(n) / 100
      END
    END
  END;
  N.noscale := 0
END CaseLetthresh;

(* A percent of .wrdspc's as the C's float: lowin / 100.0, a double,
   made a float again *)
PROCEDURE Percent(x: REAL): REAL;
BEGIN
  RETURN SHORT(LONG(x) / 100)
END Percent;

(* .wrdspc lwr upr: the word spaces' least and most, in percent, for
   .letcalc 1 and 3: set only both together, lwr 0 to 99 and upr 101
   to 500. The C compares lwr / 100 and upr / 100, made floats, with
   the doubles 0.99 and 1.01, so it refuses 99 (0.99 as a float is a
   little more) and 101, the limits it is written to allow: an
   upstream bug, fixed (#1b) by comparing the percents themselves,
   which also gives every host the same answer *)
PROCEDURE CaseWrdspc;
VAR lowin, highin: REAL; ok: BOOLEAN;
BEGIN
  ok := FALSE;
  IF ~I.Skip(FALSE) THEN
    lowin := N.Atof(); ok := ~N.nonumb;
    IF ~I.Skip(TRUE) THEN
      highin := N.Atof();
      ok := ok & ~N.nonumb & (lowin >= 0) & (lowin <= 99)
        & (highin >= 101) & (highin <= 500)
    ELSE ok := FALSE
    END
  END;
  IF ok THEN
    E.env.wslwr := Percent(lowin);
    E.env.wsupr := Percent(highin)
  END
END CaseWrdspc;

(* .wswarn [n [lwr [upr]]]: warn of a line's word spaces (n 2, in a
   message, and in the margin; 1, in the margin only; 0, not), if
   their ratio to their width is at most lwr or at least upr percent;
   .wswarn alone is 1. lwr is more than 0 and at most 100, upr at
   least 100 and lwr. The C compares upr, in percent, with lwr as a
   ratio (n >= wswarnlwr), an upstream bug, fixed: as upr is at least
   100 and lwr at most 1, both ways agree *)
PROCEDURE CaseWswarn;
VAR i: INTEGER; n: REAL;
BEGIN
  IF I.Skip(FALSE) THEN E.env.wswarn := 1
  ELSE
    i := N.Hatoi();
    IF ~N.nonumb THEN
      IF i <= 0 THEN E.env.wswarn := 0
      ELSIF i = 1 THEN E.env.wswarn := 1
      ELSE E.env.wswarn := 2
      END
    END;
    IF ~I.Skip(FALSE) THEN
      n := N.Atof();
      IF ~N.nonumb & (n > 0) & (n <= 100) THEN
        E.env.wswarnlwr := LONG(n) / 100.0D0
      END
    END;
    IF ~I.Skip(FALSE) THEN
      n := N.Atof();
      IF ~N.nonumb & (LONG(n) / 100.0D0 >= E.env.wswarnlwr) & (n >= 100) THEN
        E.env.wswarnupr := LONG(n) / 100.0D0
      END
    END
  END
END CaseWswarn;

(* .wsmark [0|1]: mark each adjusted line's word spaces in the margin
   (TroffLine's WordSpaces); alone, 1 *)
PROCEDURE CaseWsmark;
VAR n: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN E.env.wsmark := 1
  ELSE
    n := N.Hatoi();
    IF ~N.nonumb & ((n = 0) OR (n = 1)) THEN E.env.wsmark := n END
  END
END CaseWsmark;

(* The paragraphs' settings (Phase 8.3), read by TroffPara. Each
   percent is kept as a fraction; the C reads them as floats (atof),
   and keeps them as doubles *)

(* .wsmin n: the least a word space may be, in percent of its size;
   none, 0 *)
PROCEDURE CaseWsmin;
VAR n: REAL;
BEGIN
  N.noscale := 1;
  IF ~I.Skip(FALSE) THEN
    n := N.Atof();
    IF ~N.nonumb & (n >= 0) THEN E.env.wsmin := LONG(n) / 100 END
  ELSE E.env.wsmin := 0
  END;
  N.noscale := 0
END CaseWsmin;

(* .wscalc n: the way a paragraph's lines are weighed, 0 to 99, with
   the defaults of the ways that have them: 0, Heirloom's, and 10, 11
   and 12, TeX82's, Knuth and Plass's and an adapted TeX82's. The
   hyphens' penalties are kept as .hypp reads them, through
   PENALSCALE *)
PROCEDURE CaseWscalc;
VAR n: INTEGER;
BEGIN
  IF ~I.Skip(FALSE) THEN
    N.dfact := 1;
    N.noscale := 1;
    n := N.Hatoi();
    IF ~N.nonumb THEN
      IF n < 0 THEN E.env.wscalc := 0
      ELSIF n > 99 THEN E.env.wscalc := 99
      ELSE E.env.wscalc := n
      END
    END;
    IF E.env.wscalc = 0 THEN
      E.env.wslwr := 0.084D0; E.env.wsupr := 1.6D0; E.env.wsmin := 0;
      E.env.hypp := 0; E.env.hypp2 := 0; E.env.hypp3 := 0;
      E.env.hypp4 := 0;
      E.env.linepenalty := 0; E.env.adjpenalty := 0;
      E.env.adjthreshold := 0.5D0; E.env.adjthreshupr := 0;
      E.env.overrunpenalty := 0; E.env.overrunthreshold := 0.25D0;
      E.env.overrunmin := 0; E.env.lastlinestretch := 0;
      E.env.elppen := 0; E.env.exhyp := 0; E.env.letcalc := 0
    END;
    IF (E.env.wscalc >= 10) & (E.env.wscalc <= 12) THEN
      E.env.wslwr := 0.667D0; E.env.wsupr := 1.5D0; E.env.wsmin := 0;
      E.env.adjpenalty := 1; E.env.adjthreshold := 0.5D0;
      E.env.adjthreshupr := 0; E.env.exhyp := 0.25D0;
      IF E.env.wscalc = 10 THEN
        E.env.hypp := SHORT(50 * PenalScale);
        E.env.hypp2 := SHORT(100 * PenalScale);
        E.env.hypp3 := 0;
        E.env.hypp4 := SHORT(50 * PenalScale);
        E.env.linepenalty := 0.10D0
      ELSIF E.env.wscalc = 11 THEN
        E.env.hypp := SHORT(50 * PenalScale);
        E.env.hypp2 := SHORT(30 * PenalScale);
        E.env.hypp3 := 0;
        E.env.hypp4 := SHORT(50 * PenalScale);
        E.env.linepenalty := 0.01D0
      ELSE
        E.env.hypp := SHORT(25 * PenalScale);
        E.env.hypp2 := SHORT(100 * PenalScale);
        E.env.hypp3 := 0;
        E.env.hypp4 := SHORT(50 * PenalScale);
        E.env.linepenalty := 0.01D0
      END;
      E.env.overrunpenalty := 0; E.env.overrunthreshold := 0.25D0;
      E.env.overrunmin := 0; E.env.lastlinestretch := 0;
      E.env.elppen := 0
    END;
    N.noscale := 0
  END
END CaseWscalc;

(* .lastlinestretch n: a paragraph's last line may be stretched (1) or
   not (0); none, 1 *)
PROCEDURE CaseLastlinestretch;
VAR n: INTEGER;
BEGIN
  N.noscale := 1;
  N.dfact := 1;
  IF I.Skip(FALSE) THEN E.env.lastlinestretch := 1
  ELSE
    n := N.Hatoi();
    IF ~N.nonumb THEN E.env.lastlinestretch := n END
  END;
  IF E.env.lastlinestretch > 0 THEN E.env.lastlinestretch := 1
  ELSE E.env.lastlinestretch := 0
  END;
  N.noscale := 0
END CaseLastlinestretch;

(* .overrunpenalty p t m: a line's overrunning, its penalty p and
   threshold t in percent (t 1 to 100), and m, in ems, the least it is
   counted at; none, all three their defaults. The C reads m relative
   to a variable it never set (decision 11): here, to overrunmin *)
PROCEDURE CaseOverrunpenalty;
VAR n: REAL; m: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN
    E.env.overrunpenalty := 0; E.env.overrunthreshold := 0.25D0;
    E.env.overrunmin := 0
  ELSE
    n := N.Atof();
    IF ~N.nonumb THEN E.env.overrunpenalty := LONG(n) / 100 END;
    IF ~I.Skip(FALSE) THEN
      n := N.Atof();
      IF ~N.nonumb & (n >= 1) & (n <= 100) THEN
        E.env.overrunthreshold := LONG(n) / 100
      END
    END;
    IF ~I.Skip(FALSE) THEN
      m := N.Hnumb(E.env.overrunmin);
      IF m < 0 THEN m := 0 END;
      E.env.overrunmin := m;
      N.dfact := 1
    END
  END
END CaseOverrunpenalty;

(* a penalty in percent, n, kept as a fraction in x; none, 0 *)
PROCEDURE Penalty(VAR x: LONGREAL);
VAR n: REAL;
BEGIN
  IF I.Skip(FALSE) THEN x := 0
  ELSE
    n := N.Atof();
    IF ~N.nonumb THEN x := LONG(n) / 100 END
  END
END Penalty;

(* .linepenalty n, .elppen n, .exhyp n: a line's penalty, an ending
   punctuated line's, and an explicit hyphen's *)
PROCEDURE CaseLinepenalty; BEGIN Penalty(E.env.linepenalty) END CaseLinepenalty;
PROCEDURE CaseElppen; BEGIN Penalty(E.env.elppen) END CaseElppen;
PROCEDURE CaseExhyp; BEGIN Penalty(E.env.exhyp) END CaseExhyp;

(* .looseness n: the lines a paragraph is to have more (or fewer) than
   its best, -3 to 3; none, 0 *)
PROCEDURE CaseLooseness;
VAR n: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN E.env.looseness := 0
  ELSE
    n := N.Hatoi();
    IF ~N.nonumb THEN
      IF n < -3 THEN n := -3 ELSIF n > 3 THEN n := 3 END;
      E.env.looseness := n
    END
  END
END CaseLooseness;

(* .adjpenalty p t u: adjacent lines' unlike spacing, its penalty p,
   and the threshold t (at least 0.1) and upper limit u (above 1, or
   none) in percent; none, all left *)
PROCEDURE CaseAdjpenalty;
VAR n: REAL;
BEGIN
  IF ~I.Skip(FALSE) THEN
    n := N.Atof();
    IF ~N.nonumb THEN E.env.adjpenalty := LONG(n) / 100 END;
    IF ~I.Skip(FALSE) THEN
      n := N.Atof();
      IF ~N.nonumb & (LONG(n) >= 0.1D0) THEN E.env.adjthreshold := LONG(n) / 100 END;
      IF ~I.Skip(FALSE) THEN
        n := N.Atof();
        IF ~N.nonumb THEN
          IF n > 1 THEN E.env.adjthreshupr := LONG(n) / 100
          ELSE E.env.adjthreshupr := 0
          END
        END
      ELSE E.env.adjthreshupr := 0
      END
    END
  END
END CaseAdjpenalty;

(* .adjletpen p t (caseadjlapenalty): adjacent lines' unlike letter
   adjustment, its penalty p and threshold t (above 0) in percent *)
PROCEDURE CaseAdjlapenalty;
VAR n: REAL;
BEGIN
  IF ~I.Skip(FALSE) THEN
    n := N.Atof();
    IF ~N.nonumb THEN E.env.adjlapenalty := LONG(n) / 100 END;
    IF ~I.Skip(FALSE) THEN
      n := N.Atof();
      IF ~N.nonumb & (n > 0) THEN E.env.adjlathreshold := LONG(n) / 100 END
    END
  END
END CaseAdjlapenalty;

(* .letpen n lwr upr: the letter adjustment's penalty n (at least 0),
   and its lower and upper limits in percent *)
PROCEDURE CaseLetpen;
VAR n: INTEGER; p: REAL;
BEGIN
  N.noscale := 1;
  IF ~I.Skip(FALSE) THEN
    n := N.Hatoi();
    IF ~N.nonumb THEN
      IF n < 0 THEN n := 0 END;
      E.env.letpen := n
    END;
    IF ~I.Skip(FALSE) THEN
      p := N.Atof();
      IF ~N.nonumb THEN E.env.letpenlwr := LONG(p) / 100 END
    END;
    IF ~I.Skip(FALSE) THEN
      p := N.Atof();
      IF ~N.nonumb THEN E.env.letpenupr := LONG(p) / 100 END
    END
  END;
  N.noscale := 0
END CaseLetpen;

(* .rhanglevel n: how far .rhang's hanging goes in the paragraphs, 0
   to 2; none, 0 *)
PROCEDURE CaseRhanglevel;
VAR n: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN E.env.rhanglevel := 0
  ELSE
    n := N.Hatoi();
    IF ~N.nonumb & (n >= 0) & (n <= 2) THEN E.env.rhanglevel := n END
  END
END CaseRhanglevel;

(* The registers: n4.c's fl, a float, given as an int if it is one *)

PROCEDURE Flt(x: LONGREAL; VAR v: R.Value);
BEGIN
  v.kind := R.Real; v.r := SHORT(x)
END Flt;

PROCEDURE RegLshmin(VAR v: R.Value);
BEGIN Flt(100 - E.env.lshmin / (LaFact / 100.0D0), v)
END RegLshmin;

PROCEDURE RegLshmax(VAR v: R.Value);
BEGIN Flt(100 + E.env.lshmax / (LaFact / 100.0D0), v)
END RegLshmax;

PROCEDURE RegLspmin(VAR v: R.Value);
BEGIN Flt(100 - E.env.lspmin / (LaFact / 100.0D0), v)
END RegLspmin;

PROCEDURE RegLspmax(VAR v: R.Value);
BEGIN Flt(100 + E.env.lspmax / (LaFact / 100.0D0), v)
END RegLspmax;

PROCEDURE RegLetcalc(VAR v: R.Value);
BEGIN v.i := E.env.letcalc
END RegLetcalc;

PROCEDURE RegLetstren(VAR v: R.Value);
BEGIN Flt(E.env.letstren * 100, v)
END RegLetstren;

PROCEDURE RegLetthreshlwr(VAR v: R.Value);
BEGIN Flt(E.env.letthreshlwr * 100, v)
END RegLetthreshlwr;

PROCEDURE RegLetthreshupr(VAR v: R.Value);
BEGIN Flt(E.env.letthreshupr * 100, v)
END RegLetthreshupr;

PROCEDURE RegWsupr(VAR v: R.Value);
BEGIN Flt(E.env.wsupr * 100, v)
END RegWsupr;

PROCEDURE RegWslwr(VAR v: R.Value);
BEGIN Flt(E.env.wslwr * 100, v)
END RegWslwr;

PROCEDURE RegWsmark(VAR v: R.Value);
BEGIN v.i := E.env.wsmark
END RegWsmark;

PROCEDURE RegWswarn(VAR v: R.Value);
BEGIN v.i := E.env.wswarn
END RegWswarn;

PROCEDURE RegWswarnlwr(VAR v: R.Value);
BEGIN Flt(E.env.wswarnlwr * 100, v)
END RegWswarnlwr;

PROCEDURE RegWswarnupr(VAR v: R.Value);
BEGIN Flt(E.env.wswarnupr * 100, v)
END RegWswarnupr;

PROCEDURE RegAdjlapenalty(VAR v: R.Value);
BEGIN Flt(E.env.adjlapenalty * 100, v)
END RegAdjlapenalty;

PROCEDURE RegAdjlathreshold(VAR v: R.Value);
BEGIN Flt(E.env.adjlathreshold * 100, v)
END RegAdjlathreshold;

PROCEDURE RegAdjpenalty(VAR v: R.Value);
BEGIN Flt(E.env.adjpenalty * 100, v)
END RegAdjpenalty;

PROCEDURE RegAdjthreshold(VAR v: R.Value);
BEGIN Flt(E.env.adjthreshold * 100, v)
END RegAdjthreshold;

PROCEDURE RegAdjthreshupr(VAR v: R.Value);
BEGIN Flt(E.env.adjthreshupr * 100, v)
END RegAdjthreshupr;

PROCEDURE RegElppen(VAR v: R.Value);
BEGIN Flt(E.env.elppen * 100, v)
END RegElppen;

PROCEDURE RegExhyp(VAR v: R.Value);
BEGIN Flt(E.env.exhyp * 100, v)
END RegExhyp;

PROCEDURE RegLastlinestretch(VAR v: R.Value);
BEGIN v.i := E.env.lastlinestretch
END RegLastlinestretch;

PROCEDURE RegLetpen(VAR v: R.Value);
BEGIN v.i := E.env.letpen
END RegLetpen;

PROCEDURE RegLetpenlwr(VAR v: R.Value);
BEGIN Flt(E.env.letpenlwr * 100, v)
END RegLetpenlwr;

PROCEDURE RegLetpenupr(VAR v: R.Value);
BEGIN Flt(E.env.letpenupr * 100, v)
END RegLetpenupr;

PROCEDURE RegLinepenalty(VAR v: R.Value);
BEGIN Flt(E.env.linepenalty * 100, v)
END RegLinepenalty;

PROCEDURE RegLooseness(VAR v: R.Value);
BEGIN v.i := E.env.looseness
END RegLooseness;

PROCEDURE RegOverrunmin(VAR v: R.Value);
BEGIN v.i := E.env.overrunmin
END RegOverrunmin;

PROCEDURE RegOverrunpenalty(VAR v: R.Value);
BEGIN Flt(E.env.overrunpenalty * 100, v)
END RegOverrunpenalty;

PROCEDURE RegOverrunthreshold(VAR v: R.Value);
BEGIN Flt(E.env.overrunthreshold * 100, v)
END RegOverrunthreshold;

PROCEDURE RegRhanglevel(VAR v: R.Value);
BEGIN v.i := E.env.rhanglevel
END RegRhanglevel;

PROCEDURE RegWsmin(VAR v: R.Value);
BEGIN Flt(E.env.wsmin * 100, v)
END RegWsmin;

PROCEDURE RegWscalc(VAR v: R.Value);
BEGIN v.i := E.env.wscalc
END RegWscalc;

PROCEDURE Init*;
BEGIN
  T.Set("letadj", CaseLetadj); T.Set("letspc", CaseLetspc);
  T.Set("letshp", CaseLetshp); T.Set("letcalc", CaseLetcalc);
  T.Set("letstren", CaseLetstren); T.Set("letthresh", CaseLetthresh);
  T.Set("wrdspc", CaseWrdspc); T.Set("wsmark", CaseWsmark);
  T.Set("wswarn", CaseWswarn);
  R.Enter(".lshmin", RegLshmin); R.Enter(".lshmax", RegLshmax);
  R.Enter(".lspmin", RegLspmin); R.Enter(".lspmax", RegLspmax);
  R.Enter(".letcalc", RegLetcalc); R.Enter(".letstren", RegLetstren);
  R.Enter(".letthreshlwr", RegLetthreshlwr);
  R.Enter(".letthreshupr", RegLetthreshupr);
  R.Enter(".wsupr", RegWsupr); R.Enter(".wslwr", RegWslwr);
  R.Enter(".wsmark", RegWsmark); R.Enter(".wswarn", RegWswarn);
  R.Enter(".wswarnlwr", RegWswarnlwr); R.Enter(".wswarnupr", RegWswarnupr);
  T.Set("wsmin", CaseWsmin); T.Set("wscalc", CaseWscalc);
  T.Set("lastlinestretch", CaseLastlinestretch);
  T.Set("overrunpenalty", CaseOverrunpenalty);
  T.Set("linepenalty", CaseLinepenalty); T.Set("looseness", CaseLooseness);
  T.Set("elppen", CaseElppen); T.Set("adjpenalty", CaseAdjpenalty);
  T.Set("adjletpen", CaseAdjlapenalty); T.Set("letpen", CaseLetpen);
  T.Set("exhyp", CaseExhyp); T.Set("rhanglevel", CaseRhanglevel);
  R.Enter(".adjlapenalty", RegAdjlapenalty);
  R.Enter(".adjlathreshold", RegAdjlathreshold);
  R.Enter(".adjpenalty", RegAdjpenalty);
  R.Enter(".adjthreshold", RegAdjthreshold);
  R.Enter(".adjthreshupr", RegAdjthreshupr);
  R.Enter(".elppen", RegElppen); R.Enter(".exhyp", RegExhyp);
  R.Enter(".lastlinestretch", RegLastlinestretch);
  R.Enter(".letpen", RegLetpen); R.Enter(".letpenlwr", RegLetpenlwr);
  R.Enter(".letpenupr", RegLetpenupr);
  R.Enter(".linepenalty", RegLinepenalty);
  R.Enter(".looseness", RegLooseness); R.Enter(".overrunmin", RegOverrunmin);
  R.Enter(".overrunpenalty", RegOverrunpenalty);
  R.Enter(".overrunthreshold", RegOverrunthreshold);
  R.Enter(".rhanglevel", RegRhanglevel); R.Enter(".wsmin", RegWsmin);
  R.Enter(".wscalc", RegWscalc)
END Init;

END TroffLetter.

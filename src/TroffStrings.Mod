MODULE TroffStrings;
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
(* TroffStrings: the requests that rename, remove, alias, watch, cut
   and search macros and strings, reading their arguments and leaving
   the rest to TroffMacros' actions. From n3.c: casern, caserm,
   caseals, casewatch, caseunwatch, casewatchlength, casechop,
   casesubstring, caselength, caseindex and casepc (and pagech, which
   .tl, Phase 7.6, reads). CDDL, as they are.

   .chop and .substring flush a diversion's buffer first in the C
   (wbfl); TroffMacros writes a text with no buffer, so there is
   nothing to flush. *)

IMPORT C := TroffChars, I := TroffInput, Ma := TroffMacros,
  N := TroffNum, R := TroffRegs, Cp := TroffCopy;

TYPE
  Ints = POINTER TO ARRAY OF INTEGER;

VAR
  pagech*: INTEGER;  (* the character .tl puts the page number for *)

(* casern: .rn name new *)
PROCEDURE CaseRn*;
VAR i, j: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  i := I.Getrq({});
  IF i = 0 THEN RETURN END;
  IF Ma.Find(i, FALSE, FALSE) = NIL THEN Ma.NoSuch(i); RETURN END;
  IF I.Skip(TRUE) THEN END;
  j := I.Getrq({0});
  Ma.Rename(i, j)
END CaseRn;

(* caserm: .rm name ...; a long name not there is passed over *)
PROCEDURE CaseRm*;
VAR first: BOOLEAN;
BEGIN
  INC(I.lgf);
  first := TRUE;
  WHILE ~I.Skip(first) DO
    first := FALSE;
    Ma.Remove(I.Getrq({1}))
  END;
  DEC(I.lgf)
END CaseRm;

(* caseals: .als new name *)
PROCEDURE CaseAls*;
VAR i, j: INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  i := I.Getrq({0});
  IF I.Skip(TRUE) THEN RETURN END;
  j := I.Getrq({0});
  Ma.Alias(i, j)
END CaseAls;

(* casewatch: .watch name ..., and .unwatch *)
PROCEDURE Watch(on: BOOLEAN);
VAR j: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  REPEAT
    j := I.Getrq({0});
    IF j = 0 THEN RETURN END;
    Ma.Watch(j, on)
  UNTIL I.Skip(FALSE)
END Watch;

PROCEDURE CaseWatch*;
BEGIN Watch(TRUE)
END CaseWatch;

PROCEDURE CaseUnwatch*;
BEGIN Watch(FALSE)
END CaseUnwatch;

(* casewatchlength: .watchlength n *)
PROCEDURE CaseWatchlength*;
VAR i: INTEGER;
BEGIN
  IF ~I.Skip(TRUE) THEN
    INC(N.noscale); i := N.Hatoi(); DEC(N.noscale);
    IF ~N.nonumb THEN Ma.SetWatchLength(i) END
  END
END CaseWatchlength;

(* The text named i, or NIL after nosuch's message (findmn, and the
   test of mx) *)
PROCEDURE Text(i: INTEGER): Ma.Macro;
VAR p: Ma.Macro;
BEGIN
  p := Ma.FindMn(i);
  IF (p = NIL) OR (p.body = NIL) THEN Ma.NoSuch(i); p := NIL END;
  RETURN p
END Text;

(* casechop: .chop name *)
PROCEDURE CaseChop*;
VAR i: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  i := I.Getrq({});
  IF i # 0 THEN Ma.Chop(i) END
END CaseChop;

(* casesubstring: .substring name n1 [n2] *)
PROCEDURE CaseSubstring*;
VAR i, n1, n2: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  i := I.Getrq({});
  IF (i = 0) OR (Text(i) = NIL) OR I.Skip(TRUE) THEN RETURN END;
  INC(N.noscale);
  n1 := N.Hatoi(); n2 := -1;
  IF ~I.Skip(FALSE) THEN n2 := N.Hatoi() END;
  DEC(N.noscale);
  Ma.Substring(i, n1, n2)
END CaseSubstring;

(* Reads, in copy mode, the start of a string argument: a leading "
   is dropped *)
PROCEDURE Quote;
VAR c: C.Tchar;
BEGIN
  c := I.Getch();
  IF (C.Cbits(c) # ORD('"')) OR C.IsMot(c) THEN I.ch := c END
END Quote;

(* Sets the register i to n, telling of it if it is watched *)
PROCEDURE SetReg(i, n: INTEGER);
VAR p: R.Reg;
BEGIN
  p := R.FindR(i);
  IF p # NIL THEN p.val := n; R.Watched(p) END
END SetReg;

(* caselength: .length reg string, the string's length, its
   characters counted in copy mode to the line's end *)
PROCEDURE CaseLength*;
VAR i, j: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  i := I.Getrq({0});
  IF i = 0 THEN RETURN END;
  j := 0;
  DEC(I.lgf); INC(I.copyf);
  IF ~I.Skip(TRUE) THEN
    Quote;
    WHILE C.Cbits(I.Getch()) # ORD(0AX) DO INC(j) END
  END;
  DEC(I.copyf);
  IF I.abandoned THEN RETURN END;
  SetReg(i, j)
END CaseLength;

(* caseindex: .index reg name string, where string is first in name's
   text, or -1. The string ends at the line's end, a motion or a 0. *)
PROCEDURE CaseIndex*;
VAR rq, i, ns, n, k: INTEGER; c: C.Tchar; s, t: Ints;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  rq := I.Getrq({0});
  IF rq = 0 THEN RETURN END;
  IF I.Skip(TRUE) THEN END;
  i := I.Getrq({0});
  IF (i = 0) OR (Text(i) = NIL) THEN RETURN END;
  INC(I.copyf);
  n := -1;
  IF ~I.Skip(FALSE) THEN
    Quote;
    NEW(s, 16); ns := 0;
    LOOP
      c := I.Getch();
      IF (c = 0) OR C.IsMot(c) OR (C.Cbits(c) = ORD(0AX)) THEN EXIT END;
      IF ns >= LEN(s^) THEN
        NEW(t, 2 * LEN(s^));
        FOR k := 0 TO ns - 1 DO t[k] := s[k] END;
        s := t
      END;
      s[ns] := C.Cbits(c); INC(ns)
    END;
    IF Ma.Index(i, s^, ns, n) THEN END
  END;
  DEC(I.copyf);
  IF I.abandoned THEN RETURN END;
  SetReg(rq, n)
END CaseIndex;

(* casepc: .pc c, the page number's character in .tl, or none *)
PROCEDURE CasePc*;
BEGIN
  pagech := Cp.Chget(C.Imp)
END CasePc;

BEGIN
  pagech := ORD("%")
END TroffStrings.

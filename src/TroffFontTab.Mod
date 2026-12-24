MODULE TroffFontTab;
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
 * Copyright 2002 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n9.c	1.11	05/06/08 SMI"	*)
(*	from OpenSolaris "ni.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n9.c	1.78 (gritter) 10/23/09
 * Sccsid @(#)ni.c	1.47 (gritter) 12/17/06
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
(* TroffFontTab: the font and character state that troff and nroff
   share, which each device fills in its own way: troff's from the
   typesetter's DESC and fonts (TroffFonts, TroffWidth), nroff's from
   the terminal's table. The shared code (lines, pages, hyphenation,
   drawing, .tr) reads it here, so it needs neither device.

   From ni.c and ext.h: the globals fontlab, bdtab, nfonts, smnt,
   sbold, trtab, trnttab, trintab, nchtab, NCHARS, widthp and the
   characters specnames sets (c_hyphen and its kin); n9.c: morechars.
   CDDL, as they are.

   A position's label and .bd are kept here by position, as the C's
   fontlab and bdtab are; the rest of what a position has is the
   device's (TroffFonts.pos for troff). *)

IMPORT RoffDev, C := TroffChars, I := TroffInput;

CONST
  FirstNChars* = 1024;  (* NCHARS before morechars grows it *)

TYPE
  Ints* = RoffDev.Ints;

VAR
  (* by position, 0 .. LEN - 1, grown by Positions *)
  label*: Ints;  (* the font's name, as a request's: fontlab *)
  bd*: Ints;  (* .bd's emboldening, 0 for none: bdtab *)
  nfonts*: INTEGER;  (* the last position used *)
  smnt*: INTEGER;  (* the special font's position, or 0 *)
  sbold*: INTEGER;  (* the font .bd S makes bold, or 0 *)
  nchars-: INTEGER;  (* NCHARS *)
  trtab*, trnttab*: Ints;  (* .tr's and .trnt's, by character code *)
  trintab*: Ints;  (* .trin's, the other way: the code .asciify gives
    back for a translated one, 0 for none *)
  nchtab*: INTEGER;  (* the device's names, from 128, and an empty one
    after *)
  widthp*: INTEGER;  (* the width width found last: \n(.w *)
  (* specnames' characters, 0 if the device has none *)
  cHyphen*, cEmdash*, cEndash*, cRule*, cMinus*, cFi*, cFl*, cFf*,
  cFfi*, cFfl*, cAcute*, cGrave*, cUnder*, cRooten*, cBoxrule*,
  cLefthand*, cDagger*: INTEGER;
  cIsalnum*: INTEGER;  (* nroff's __: .ul underlines the table's
    names from it on, and not those before *)
  (* the device's own tables by character code, grown to n: the rest
     of morechars, troff's fitab and ftrtab *)
  grow*: PROCEDURE (n: INTEGER);

(* t made n long, the new entries the identity if ident, else 0 *)
PROCEDURE GrowInts*(t: Ints; n: INTEGER; ident: BOOLEAN): Ints;
VAR u: Ints; i, m: INTEGER;
BEGIN
  IF (t = NIL) OR (LEN(t^) >= n) THEN RETURN t END;
  m := SHORT(LEN(t^));
  NEW(u, n);
  FOR i := 0 TO m - 1 DO u[i] := t[i] END;
  FOR i := m TO n - 1 DO
    IF ident THEN u[i] := i ELSE u[i] := 0 END
  END;
  RETURN u
END GrowInts;

(* growfonts' share: label and bd for positions 0 .. n - 1 *)
PROCEDURE Positions*(n: INTEGER);
VAR i: INTEGER;
BEGIN
  IF label = NIL THEN
    NEW(label, n); NEW(bd, n);
    FOR i := 0 TO n - 1 DO label[i] := 0; bd[i] := 0 END
  ELSE
    label := GrowInts(label, n, FALSE); bd := GrowInts(bd, n, FALSE)
  END
END Positions;

(* morechars: the character tables made long enough for codes below n *)
PROCEDURE MoreChars*(n: INTEGER);
VAR nnc: INTEGER;
BEGIN
  IF n <= nchars THEN RETURN END;
  nnc := FirstNChars;
  WHILE nnc <= n DO nnc := nnc * 2 END;
  trtab := GrowInts(trtab, nnc, TRUE);
  trnttab := GrowInts(trnttab, nnc, TRUE);
  trintab := GrowInts(trintab, nnc, FALSE);
  I.GchGrow(nnc);
  IF grow # NIL THEN grow(nnc) END;
  nchars := nnc
END MoreChars;

(* The tables as a run begins: NCHARS codes, .tr's the identity but
   for init1's unpaddable and stretchable spaces; positions 0 .. n *)
PROCEDURE Init*(n: INTEGER);
VAR i: INTEGER;
BEGIN
  nchars := FirstNChars;
  NEW(trtab, nchars); NEW(trnttab, nchars); NEW(trintab, nchars);
  FOR i := 0 TO nchars - 1 DO
    trtab[i] := i; trnttab[i] := i; trintab[i] := 0
  END;
  trtab[C.Unpad] := ORD(" "); trtab[C.Stretch] := ORD(" ");
  trnttab[C.Unpad] := ORD(" "); trnttab[C.Stretch] := ORD(" ");
  label := NIL; bd := NIL; Positions(n + 1);
  nfonts := 0; smnt := 0; sbold := 0; nchtab := 0
END Init;

BEGIN
  label := NIL; bd := NIL; nfonts := 0; smnt := 0; sbold := 0;
  nchars := 0; trtab := NIL; trnttab := NIL; trintab := NIL;
  nchtab := 0; widthp := 0; grow := NIL;
  cHyphen := 0; cEmdash := 0; cEndash := 0; cRule := 0; cMinus := 0;
  cFi := 0; cFl := 0; cFf := 0; cFfi := 0; cFfl := 0; cAcute := 0;
  cGrave := 0; cUnder := 0; cRooten := 0; cBoxrule := 0;
  cLefthand := 0; cDagger := 0; cIsalnum := 0
END TroffFontTab.

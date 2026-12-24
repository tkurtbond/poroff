MODULE TroffFontReqs;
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
(*	from OpenSolaris "n5.c	1.10	05/06/08 SMI"	*)
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n5.c	1.130 (gritter) 10/23/09
 * Sccsid @(#)t6.c	1.194 (gritter) 2/7/10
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
(* TroffFontReqs: the requests that change how a font's characters are
   set, rather than which font is set. From n5.c: casetr, casetrin,
   casetrnt; t6.c: caseftr, casebd, casecs, casefzoom,
   casefspacewidth, casespacewidth; afm.c: unitconv (_unitconv's).
   CDDL, as they are. The tables they fill are TroffFonts' and are
   read by TroffWidth and TroffOut. *)

IMPORT RoffDiag, C := TroffChars, I := TroffInput, Msg := TroffMsg,
  N := TroffNum, E := TroffEnv, F := TroffFonts, W := TroffWidth,
  O := TroffOut, Dt := TroffDitOut, T := TroffMain, Cp := TroffCopy,
  FT := TroffFontTab;

CONST
  Nl = 0AH;
  Space = 20H;

(* a pair of characters of .tr or .ftr: the first in i, the second in
   j (a newline there a space); FALSE at the line's end, or at a
   motion, where the C stops *)
PROCEDURE Pair(VAR i, j: INTEGER): BOOLEAN;
VAR k: C.Tchar;
BEGIN
  k := I.Getch(); i := C.Cbits(k);
  IF (i = Nl) OR C.IsMot(k) THEN RETURN FALSE END;
  k := I.Getch();
  IF C.IsMot(k) THEN RETURN FALSE END;
  j := C.Cbits(k);
  IF j = Nl THEN j := Space END;
  RETURN TRUE
END Pair;

(* casetr: .tr abcd..., a to b, c to d; .trin (in) also has .asciify
   give a back for b; .trnt (nt) leaves a as it is under \!. The C's
   lgf++ is never undone, as here. *)
PROCEDURE Tr(in, nt: BOOLEAN);
VAR i, j: INTEGER;
BEGIN
  INC(I.lgf); INC(Cp.tryglf);
  IF I.Skip(TRUE) THEN END;
  IF (I.ch # 0) OR (C.Cbits(I.Getch()) # Nl) THEN
    WHILE Pair(i, j) DO
      FT.trtab[i] := j;
      IF in THEN FT.trintab[j] := i ELSE FT.trintab[j] := 0 END;
      IF nt THEN FT.trnttab[i] := i ELSE FT.trnttab[i] := j END
    END
  END;
  DEC(Cp.tryglf)
END Tr;

PROCEDURE CaseTr; BEGIN Tr(FALSE, FALSE) END CaseTr;
PROCEDURE CaseTrin; BEGIN Tr(TRUE, FALSE) END CaseTrin;
PROCEDURE CaseTrnt; BEGIN Tr(FALSE, TRUE) END CaseTrnt;

(* caseftr: .ftr F abcd..., .tr for the font F alone. Its characters
   are read in F, so that a character's name is found there. *)
PROCEDURE CaseFtr;
VAR savfont, savfont1, f, i, j: INTEGER; p: F.Pos;
BEGIN
  savfont := E.env.font; savfont1 := E.env.font1;
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  f := F.FindFt(I.Getrq({1}), TRUE);
  IF f < 0 THEN RETURN END;
  E.env.font := f; E.env.font1 := f;
  W.Mchbits;
  p := F.pos[f];
  IF ~I.Skip(TRUE) THEN
    WHILE Pair(i, j) DO
      IF i < LEN(p.ftr^) THEN p.ftr[i] := j END
    END
  END;
  F.CheckEnMinus(f);
  E.env.font := savfont; E.env.font1 := savfont1;
  W.Mchbits
END CaseFtr;

(* casebd: .bd F N, the font F set N-1 units again to the right
   (emboldened); .bd S F N, the special font so when the current font
   is F. With no N, none. *)
PROCEDURE CaseBd;
VAR i, j, k: INTEGER; found: BOOLEAN;
BEGIN
  W.ZapWCache(FALSE);
  j := 0; k := 0;
  LOOP
    found := FALSE;
    IF ~I.Skip(TRUE) THEN
      i := I.Getrq({1});
      IF i # 0 THEN j := F.FindFt(i, TRUE); found := j # -1 END
    END;
    IF ~found THEN
      IF k = 0 THEN RETURN END;
      EXIT
    END;
    IF j # FT.smnt THEN
      IF k # 0 THEN FT.sbold := j; j := k END;
      EXIT
    END;
    k := FT.smnt
  END;
  (* After .bd S F with F not found the C sets bdtab[-1], before the
     table (decision 11): here nothing is set. *)
  IF j >= 0 THEN
    IF I.Skip(FALSE) THEN END;
    INC(N.noscale);
    FT.bd[j] := N.Hatoi();
    N.noscale := 0
  END
END CaseBd;

(* casecs: .cs F N M, F's characters each N/36 em wide, of the size
   M, or the current size *)
PROCEDURE CaseCs;
VAR i, j: INTEGER; p: F.Pos;
BEGIN
  INC(N.noscale);
  IF ~I.Skip(TRUE) THEN
    i := I.Getrq({1});
    IF i # 0 THEN i := F.FindFt(i, TRUE) ELSE i := -1 END;
    IF i >= 0 THEN
      p := F.pos[i];
      IF I.Skip(FALSE) THEN END;
      p.cs := N.Hatoi();
      IF I.Skip(FALSE) THEN END;
      j := N.Hatoi();
      IF N.nonumb THEN p.ccs := 0 ELSE p.ccs := W.FindPs(j) END
    END
  END;
  W.ZapWCache(FALSE);
  N.noscale := 0
END CaseCs;

(* casefzoom: .fzoom F z, F set at z times the size (0, as it is) *)
PROCEDURE CaseFzoom;
VAR j: INTEGER; f: REAL;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  j := F.FindFt(I.Getrq({1}), TRUE);
  IF j < 0 THEN RETURN END;
  IF I.Skip(TRUE) THEN END;
  f := N.Atof();
  IF ~N.nonumb & (f >= 0) THEN
    F.pos[j].zoom := f;
    W.ZapWCache(FALSE);
    IF (I.realpage # NIL) & (I.realpage() # 0) & (j = W.xfont) & ~O.ascii THEN
      Dt.Ptps
    END
  END
END CaseFzoom;

(* _unitconv(n) with unitsPerEm 1000: n, in thousandths of an em, in
   the device's units for its unitwidth. The C's division truncates,
   as here; its int overflows where this is clamped. *)
PROCEDURE Unitconv*(n: INTEGER): INTEGER;
VAR d: LONGINT; uw, res: INTEGER;
BEGIN
  uw := F.dev.unitwidth; res := F.dev.res;
  IF (res # 72000) & (LONG(uw) * res # 72000) THEN
    d := ABS(LONG(n) * uw * res) DIV 72 DIV 1000;
    IF n < 0 THEN d := -d END;
    IF d > MAX(INTEGER) THEN n := MAX(INTEGER)
    ELSIF d < MIN(INTEGER) THEN n := MIN(INTEGER)
    ELSE n := SHORT(d)
    END
  END;
  RETURN n
END Unitconv;

(* casefspacewidth: .fspacewidth F N, F's space N/1000 em wide; with no
   N, the font's own again *)
PROCEDURE CaseFspacewidth;
VAR f, n: INTEGER; p: F.Pos;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  f := F.FindFt(I.Getrq({1}), TRUE);
  IF f < 0 THEN RETURN END;
  p := F.pos[f];
  IF I.Skip(FALSE) THEN
    p.cspacewidth := -1; p.width[0] := p.spacewidth
  ELSE
    INC(N.noscale); n := N.Hatoi(); DEC(N.noscale);
    IF n >= 0 THEN
      p.cspacewidth := Unitconv(n); p.width[0] := p.cspacewidth
    ELSIF Msg.Warns(Msg.WarnRange) THEN
      Msg.Begin;
      RoffDiag.String("ignoring negative space width "); RoffDiag.Int(n);
      Msg.End
    END
  END;
  W.ZapWCache(TRUE)
END CaseFspacewidth;

(* casespacewidth: .spacewidth N, the fonts' own spaces if N is not 0
   (or not given), the device's .ss if it is *)
PROCEDURE CaseSpacewidth;
BEGIN
  INC(N.noscale);
  W.spacewidth := I.Skip(FALSE) OR (N.Hatoi() # 0);
  DEC(N.noscale)
END CaseSpacewidth;

PROCEDURE Init*;
BEGIN
  T.Set("tr", CaseTr); T.Set("trin", CaseTrin); T.Set("trnt", CaseTrnt);
  T.Set("ftr", CaseFtr); T.Set("bd", CaseBd); T.Set("cs", CaseCs);
  T.Set("fzoom", CaseFzoom); T.Set("fspacewidth", CaseFspacewidth);
  T.Set("spacewidth", CaseSpacewidth)
END Init;

END TroffFontReqs.

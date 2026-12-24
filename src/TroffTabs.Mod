MODULE TroffTabs;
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
 *
 * Changes Copyright (c) 2014, 2015 Carsten Kunze <carsten.kunze at arcor.de>
 *
 * Portions Copyright (c) 2017 Roy Fisher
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
(* TroffTabs: troff's tabs, leaders and fields, from n9.c's casefc and
   setfield, n5.c's caseta, casetc and caselc, and n4.c's
   print_tab_setting, the .tabs and .S registers. CDDL, as they are.

   A tab, leader or field character met by getch (TroffInput.Getch,
   through its setfield hook) becomes the motion to the next stop, with
   the characters around it pushed back: the fill characters (.tc,
   .lc), and for a right or centred stop or a field the text up to the
   next tab or field mark, measured here. Each piece pushed back is
   framed by FLDMARK xfuncs, so that the line builder (TroffLine) keeps
   its letter spacing and shrinking out of them.

   A stop in tabtab keeps its kind in its top two bits, as the C's do
   (RTAB, CTAB). *)

IMPORT SYSTEM, C := TroffChars, Dev := TroffDev, I := TroffInput, N := TroffNum,
  R := TroffRegs, E := TroffEnv, Es := TroffEscapes,
  Cp := TroffCopy, T := TroffMain, Msg := TroffMsg, FT := TroffFontTab;

TYPE
  Tchar = C.Tchar;
  Tchars = POINTER TO ARRAY OF Tchar;
  Ints = POINTER TO ARRAY OF INTEGER;

CONST
  Nl = 10;
  TabMask = {0..29};  (* TABMASK: a stop's distance *)
  RTab = 31;  CTab = 30;  (* RTAB, CTAB: a right or centred stop *)
  NPP = 10;  (* NPP: the C's most pads in a field, here a first size *)

VAR
  padc: INTEGER;  (* .fc's padding character, a global as in the C *)

PROCEDURE Bits(n: INTEGER): SET;
BEGIN RETURN SYSTEM.VAL(SET, n)
END Bits;

PROCEDURE Int(s: SET): INTEGER;
BEGIN RETURN SYSTEM.VAL(INTEGER, s)
END Int;

(* a stop's distance, its kind cleared *)
PROCEDURE Dist(n: INTEGER): INTEGER;
BEGIN RETURN Int(Bits(n) * TabMask)
END Dist;

(* a stop's kind: {}, {RTab} or {CTab} *)
PROCEDURE Kind(n: INTEGER): SET;
BEGIN RETURN Bits(n) - TabMask
END Kind;

(* Appends t to b, of n, growing it *)
PROCEDURE Put(VAR b: Tchars; VAR n: INTEGER; t: Tchar);
VAR a: Tchars; i: INTEGER;
BEGIN
  IF n = LEN(b^) THEN
    NEW(a, 2 * n);
    FOR i := 0 TO n - 1 DO a[i] := b[i] END;
    b := a
  END;
  b[n] := t; INC(n)
END Put;

PROCEDURE AddPad(VAR p: Ints; VAR n: INTEGER; at: INTEGER);
VAR a: Ints; i: INTEGER;
BEGIN
  IF n = LEN(p^) THEN
    NEW(a, 2 * n);
    FOR i := 0 TO n - 1 DO a[i] := p[i] END;
    p := a
  END;
  p[n] := at; INC(n)
END AddPad;

(* the C's /, which truncates toward 0 *)
PROCEDURE Quo(a, b: INTEGER): INTEGER;
VAR q: INTEGER;
BEGIN
  q := a DIV b;
  IF (q < 0) & (q * b # a) THEN INC(q) END;
  RETURN q
END Quo;

PROCEDURE HP(): INTEGER;
VAR r: R.Reg;
BEGIN r := R.Get(R.HP); RETURN r.val
END HP;

PROCEDURE SetHP(v: INTEGER);
VAR r: R.Reg;
BEGIN r := R.Get(R.HP); r.val := v
END SetHP;

(* .fc a b: a the field's delimiter, b its padding; .fc alone turns
   fields off *)
PROCEDURE CaseFc;
VAR i: INTEGER; j: Tchar;
BEGIN
  I.Mark(I.fc, I.FcBit, FALSE);
  I.fc := C.Imp;
  padc := ORD(" ");
  IF I.Skip(FALSE) THEN RETURN END;
  j := I.Getch();
  IF C.IsMot(j) THEN RETURN END;
  i := C.Cbits(j);
  IF i = Nl THEN RETURN END;
  I.fc := i;
  I.Mark(I.fc, I.FcBit, TRUE);
  IF I.Skip(FALSE) OR C.IsMot(I.ch) THEN RETURN END;
  I.ch := C.Cbits(I.ch);
  IF I.ch = I.fc THEN RETURN END;
  padc := SHORT(I.ch)
END CaseFc;

(* setfield(x): x, the tab, leader or field character just read,
   becomes the motion to the next stop, the characters that go with it
   pushed back. 0 for none, but for the ADJBIT it carries, like the
   C's. *)
PROCEDURE Setfield(x: INTEGER): Tchar;
VAR
  ii, jj, nexti, rchar: Tchar;
  i, j, k, w, length, ws, npad, temp, nchar, oev, savepos: INTEGER;
  savfc, savtc, savlc, fp, pp: INTEGER;
  type: SET;
  fb: Tchars;  (* a field's text, or a right or centred tab's *)
  pads: Ints;  (* the indexes in fb of its pads *)

  PROCEDURE Fill(rchar: Tchar; VAR length: INTEGER; VAR nchar, j: INTEGER;
    VAR k: INTEGER);
  BEGIN
    k := Dev.dev.KernAdjust(rchar, rchar);
    IF length < j THEN nchar := 0
    ELSE
      nchar := 1;
      DEC(length, j);
      INC(nchar, Quo(length, k + j));
      length := length - Quo(length, k + j) * (k + j)
    END
  END Fill;

BEGIN
  Cp.prdblesc := TRUE;
  rchar := 0;
  IF x = I.tabch THEN rchar := C.SetCbits(E.env.chbits, E.env.tabc)
  ELSIF x = I.ldrch THEN rchar := C.SetCbits(E.env.chbits, E.env.dotc)
  END;
  IF (I.charDefined # NIL) & I.charDefined(C.Cbits(rchar)) THEN
    rchar := I.setchar(rchar)
  END;
  temp := 0; npad := 0; ws := 0; nexti := 0;
  savfc := I.fc; savtc := I.tabch; savlc := I.ldrch;
  I.Mark(I.tabch, I.TabBit, FALSE);
  I.Mark(I.ldrch, I.LdrBit, FALSE);
  I.Mark(I.fc, I.FcBit, FALSE);
  I.tabch := C.Imp; I.ldrch := C.Imp; I.fc := C.Imp;
  I.Mark(C.Imp, I.TabBit, TRUE); I.Mark(C.Imp, I.LdrBit, TRUE);
  I.Mark(C.Imp, I.FcBit, TRUE);
  savepos := HP();
  j := 0;
  LOOP
    IF Dist(E.env.tabtab[j]) = 0 THEN
      IF x = savfc THEN Msg.Error("zero field width.") END;
      jj := 0; j := -1; EXIT
    END;
    length := Dist(E.env.tabtab[j]) - HP();
    IF length > 0 THEN EXIT END;
    INC(j)
  END;
  IF j >= 0 THEN
    type := Kind(E.env.tabtab[j]);
    fp := 0; pp := 0;
    IF x = savfc THEN
      (* the C keeps the field in FBUFSZ (512) tchars with NPP (10)
         pads, and past them stops reading it, leaving the rest to be
         set as text; here, as in groff, neither is bounded (Phase
         7.5, chunk 4, #2b) *)
      NEW(fb, 64); NEW(pads, NPP);
      Put(fb, fp, Es.MkXFunc(C.FldMark, 0));
      nexti := I.Getch();
      LOOP
        ii := nexti; j := C.Cbits(ii);
        w := Dev.dev.Width(ii);
        oev := E.ev;
        IF (j # savfc) & (j # Nl) THEN nexti := I.Getch() ELSE nexti := 0 END;
        IF E.ev = oev THEN INC(w, Dev.dev.KernAdjust(ii, nexti)) END;
        FT.widthp := w;
        SetHP(HP() + w);
        IF j = padc THEN
          INC(npad);
          AddPad(pads, pp, fp)
        ELSIF j = savfc THEN EXIT
        ELSIF j = Nl THEN
          temp := j; I.nlflg := FALSE; EXIT
        ELSE INC(ws, w)
        END;
        Put(fb, fp, ii);
        IF I.abandoned THEN EXIT END
      END;
      IF npad = 0 THEN
        INC(npad);
        AddPad(pads, pp, fp);
        Put(fb, fp, 0)
      END;
      Put(fb, fp, temp);
      Put(fb, fp, 0);
      j := length - ws;
      i := Quo(j, npad);
      temp := i;
      i := Quo(i, N.hor) * N.hor;
      DEC(j, i * npad);
      IF j < 0 THEN j := -j END;
      ii := Es.Makem(i);
      IF temp < 0 THEN ii := C.With(ii, C.NMot) END;
      WHILE npad > 0 DO
        DEC(pp);
        fb[pads[pp]] := ii;
        IF j # 0 THEN
          DEC(j, N.hor);
          INC(fb[pads[pp]], N.hor)
        END;
        DEC(npad)
      END;
      fp := 0;
      WHILE fb[fp] # 0 DO INC(fp) END;  (* pushback stops at a 0 *)
      I.Pushback(fb^, fp);
      jj := 0
    ELSIF type = {} THEN  (* a plain tab or leader *)
      I.Unget(Es.MkXFunc(C.FldMark, 0));
      j := Dev.dev.Width(rchar);
      IF j > 0 THEN
        Fill(rchar, length, nchar, j, k);
        I.Unget(C.Filler);
        WHILE nchar > 0 DO
          DEC(nchar);
          SetHP(HP() + j);
          FT.widthp := j;
          IF nchar > 0 THEN SetHP(HP() + k); INC(FT.widthp, k) END;
          I.Unget(rchar)
        END;
        I.Unget(C.Filler)
      END;
      IF length # 0 THEN jj := C.With(Es.SAbsMot(length), C.Mot)
      ELSE jj := 0
      END
    ELSE  (* a right or centred tab *)
      (* the C keeps at most FBUFSZ - 3 (509) tchars of the text,
         setting the rest after them unaligned; here, as in groff, the
         whole text up to the next tab, leader or newline is aligned
         (Phase 7.5, chunk 4, #3b) *)
      NEW(fb, 64);
      Put(fb, fp, Es.MkXFunc(C.FldMark, 0));
      nexti := I.Getch();
      LOOP
        ii := nexti; j := C.Cbits(ii);
        IF (j = savtc) OR (j = Nl) OR (j = savlc) THEN EXIT END;
        w := Dev.dev.Width(ii);
        oev := E.ev;
        nexti := I.Getch();
        IF E.ev = oev THEN INC(w, Dev.dev.KernAdjust(ii, nexti)) END;
        INC(ws, w);
        SetHP(HP() + w);
        FT.widthp := w;
        Put(fb, fp, ii)
      END;
      Put(fb, fp, ii);
      Put(fb, fp, 0);
      IF type = {RTab} THEN DEC(length, ws)
      ELSE DEC(length, Quo(ws, 2))
      END;
      fp := 0;
      WHILE fb[fp] # 0 DO INC(fp) END;
      I.Pushback(fb^, fp);
      j := Dev.dev.Width(rchar);
      IF (j # 0) & (length > 0) THEN
        Fill(rchar, length, nchar, j, k);
        I.Unget(C.Filler);
        WHILE nchar > 0 DO DEC(nchar); I.Unget(rchar) END
      END;
      length := Quo(length, N.hor) * N.hor;
      jj := Es.Makem(length);
      I.nlflg := FALSE
    END
  END;
  (* the C's rtn *)
  I.Mark(I.fc, I.FcBit, FALSE);
  I.Mark(I.tabch, I.TabBit, FALSE);
  I.Mark(I.ldrch, I.LdrBit, FALSE);
  I.fc := savfc; I.tabch := savtc; I.ldrch := savlc;
  I.Mark(I.fc, I.FcBit, TRUE);
  (* the C assigns TABBIT here, clearing the tab's other bits; the tab
     has none but .fc's, which getch doesn't need, testing fc itself *)
  I.Mark(I.tabch, I.TabBit, TRUE);
  I.Mark(I.ldrch, I.LdrBit, TRUE);
  SetHP(savepos);
  I.Unget(Es.MkXFunc(C.FldMark, x));
  Cp.prdblesc := FALSE;
  RETURN C.With(jj, C.AdjBit)
END Setfield;

(* .ta: the stops, each L (the default), C or R, each but the first
   relative to the one before it if signed; after a T, those that
   follow are repeated to the table's end, as distances from the last
   stop before it *)
PROCEDURE CaseTa;
VAR
  t: ARRAY E.NTAB OF INTEGER;
  i, j, n, prev: INTEGER;
  repeat: BOOLEAN;
BEGIN
  E.env.tabtab[0] := 0; N.nonumb := FALSE;
  N.tflg := TRUE;
  i := 0; repeat := FALSE;
  WHILE (i < E.NTAB - 1) & ~N.nonumb & ~repeat DO
    IF I.Skip(FALSE) THEN N.nonumb := TRUE  (* the C's break *)
    ELSE
      (* relative to the stop before, its distance only: the C adds its
         R or C bit too, and a stop after an R one, gone negative,
         becomes 0 and ends the table (Phase 7.5, chunk 4, #1b) *)
      IF i > 0 THEN prev := Dist(E.env.tabtab[i - 1]) ELSE prev := 0 END;
      n := N.Hnumb(prev);
      IF n < 0 THEN n := 0 END;
      E.env.tabtab[i] := Dist(n);
      IF N.nonumb & (C.Cbits(I.ch) = ORD("T")) THEN
        I.ch := 0; N.nonumb := FALSE; N.tflg := FALSE; repeat := TRUE
      ELSE
        IF ~N.nonumb THEN
          CASE C.Cbits(I.ch) OF
          | ORD("C"): E.env.tabtab[i] := Int(Bits(E.env.tabtab[i]) + {CTab})
          | ORD("R"): E.env.tabtab[i] := Int(Bits(E.env.tabtab[i]) + {RTab})
          ELSE  (* L among them *)
          END
        END;
        N.nonumb := FALSE; I.ch := 0;
        INC(i)
      END
    END
  END;
  N.nonumb := FALSE;
  IF ~repeat THEN
    N.tflg := FALSE;
    E.env.tabtab[i] := 0;
    RETURN
  END;
  j := 0;
  WHILE (j < E.NTAB - 1) & ~N.nonumb DO
    IF I.Skip(FALSE) THEN N.nonumb := TRUE
    ELSE
      t[j] := Dist(N.Hatoi());
      IF ~N.nonumb THEN
        CASE C.Cbits(I.ch) OF
        | ORD("C"): t[j] := Int(Bits(t[j]) + {CTab})
        | ORD("R"): t[j] := Int(Bits(t[j]) + {RTab})
        ELSE
        END
      END;
      N.nonumb := FALSE; I.ch := 0;
      INC(j)
    END
  END;
  N.nonumb := FALSE;
  t[j] := 0;
  n := j;  (* how many were read *)
  IF n = 0 THEN
    (* the C reads past what was read here (decision 11); as groff,
       a T with nothing after it repeats nothing *)
    E.env.tabtab[i] := 0; RETURN
  END;
  prev := 0;
  WHILE i < E.NTAB - 1 DO
    (* the C starts again at a 0, which ends what was read *)
    IF (j >= n) OR (t[j] = 0) THEN
      j := 0;
      IF i > 0 THEN prev := Dist(E.env.tabtab[i - 1]) ELSE prev := 0 END
    END;
    E.env.tabtab[i] := Int(Bits(prev + Dist(t[j])) + Kind(t[j]));
    INC(i); INC(j)
  END;
  E.env.tabtab[i] := 0
END CaseTa;

PROCEDURE CaseTc;
BEGIN E.env.tabc := Cp.Chget(0)
END CaseTc;

PROCEDURE CaseLc;
BEGIN E.env.dotc := Cp.Chget(0)
END CaseLc;

(* print_tab_setting: .tabs and .S, the stops as .ta would set them *)
PROCEDURE RegTabs(VAR v: R.Value);
VAR i, d: INTEGER; s: ARRAY 16 OF CHAR;

  PROCEDURE PutInt(n: INTEGER);
  VAR k: INTEGER;
  BEGIN
    k := 0;
    REPEAT s[k] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(k) UNTIL n = 0;
    WHILE k > 0 DO DEC(k); R.Put(v.text, ORD(s[k])) END
  END PutInt;

BEGIN
  v.kind := R.Text;
  i := 0;
  WHILE (i < E.NTAB) & (E.env.tabtab[i] # 0) DO
    IF i > 0 THEN R.Put(v.text, ORD(" ")) END;
    d := Dist(E.env.tabtab[i]);
    PutInt(d);
    R.Put(v.text, ORD("u"));
    IF Kind(E.env.tabtab[i]) = {RTab} THEN R.Put(v.text, ORD("R"))
    ELSIF Kind(E.env.tabtab[i]) = {CTab} THEN R.Put(v.text, ORD("C"))
    END;
    INC(i)
  END
END RegTabs;

PROCEDURE Init*;
BEGIN
  padc := ORD(" ");
  I.setfield := Setfield;
  T.Set("ta", CaseTa); T.Set("tc", CaseTc); T.Set("lc", CaseLc);
  T.Set("fc", CaseFc);
  R.Enter(".tabs", RegTabs); R.Enter(".S", RegTabs)
END Init;

BEGIN
  padc := ORD(" ")
END TroffTabs.

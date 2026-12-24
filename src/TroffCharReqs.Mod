MODULE TroffCharReqs;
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
(* TroffCharReqs: .char, .fchar and .rchar, and the characters they
   define, set as they are met, and \Z. From n1.c: casechar,
   casefchar, caserchar, struct fmtchar, prepchar, restchar, setchar,
   setZ. CDDL, as they are. The tables are TroffCharTab's.

   A character .char defines is set once each time it is read: its
   text is formatted, in a fresh copy of the environment, into a
   diversion of its own, whose text, width, height and depth go in a
   charout entry; the character read becomes a CHAR naming that entry,
   which the output sets by outputting the text (TroffOut's Ptchar).
   \Z formats its argument in the same way, at no width.

   The C's prepchar makes the diversion on its stack, so a .char's
   text whose formatting longjmps (as .ex does, or the end of the
   input) leaves dip pointing at nothing; here the diversion is on the
   heap, and restchar runs even when the input is abandoned
   (decision 11). *)

IMPORT C := TroffChars, Dev := TroffDev, I := TroffInput, Ma := TroffMacros,
  Msg := TroffMsg, N := TroffNum, R := TroffRegs, E := TroffEnv,
  Es := TroffEscapes, W := TroffWidth, O := TroffOut,
  L := TroffLine, T := TroffMain, Cp := TroffCopy, CT := TroffCharTab,
  FT := TroffFontTab;

CONST
  Nl = 0AH;
  NC = 1024;  (* a name's longest, with its 0X: the C's NC *)

TYPE
  Tchar = C.Tchar;

  (* struct fmtchar: what setting a character changes, to restore *)
  FmtChar = RECORD
    savedip: O.Div;
    saveev: O.EnvPtr;
    savvflag, savvpt, savhp: INTEGER;
    savnflush: BOOLEAN
  END;

(* .char, .fchar *)

(* casechar: .char c text; with flag, .fchar's: the text used only if
   no font has the character *)
PROCEDURE Char(flag: BOOLEAN);
VAR name: ARRAY NC OF CHAR; i, k, n: INTEGER; c: Tchar;
  tp, t: CT.Tchars;
BEGIN
  INC(Cp.defcf); I.charf := TRUE; INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  c := CT.Ch(I.Getch());
  k := C.Cbits(c);
  IF (k = Ma.eschar) OR (k = C.WordSp) THEN
    c := I.Getch();
    IF C.Cbits(c) = ORD("(") THEN
      name[0] := CHR(I.Getch() MOD 100H); name[1] := CHR(I.Getch() MOD 100H);
      name[2] := 0X
    ELSIF C.Cbits(c) = ORD("[") THEN
      i := 0;
      LOOP
        c := I.Getch();
        IF (C.Cbits(c) = ORD("]")) OR I.abandoned THEN EXIT END;
        (* the C reads on for its "]" past the line's end, where getch
           gives newlines forever, and hangs (decision 11) *)
        IF I.nlflg THEN I.NoDelim(ORD("]")); RETURN END;
        IF i < NC - 1 THEN name[i] := CHR(c MOD 100H) END;
        INC(i)
      END;
      IF i > NC - 1 THEN i := NC - 1 END;
      name[i] := 0X
    ELSE
      Msg.Error("mapping of escape sequences not permitted");
      RETURN
    END;
    IF I.abandoned THEN RETURN END;
    k := Dev.dev.CharCode(name)
  ELSIF C.IsCopy(c) THEN
    c := I.setuc0(k); k := C.Cbits(c)
  END;
  IF k <= ORD(" ") THEN
    Msg.Error("mapping of special characters not permitted");
    RETURN
  END;
  DEC(Cp.defcf); I.charf := FALSE; INC(I.copyf);
  NEW(tp, 10); n := 0;
  IF I.Skip(FALSE) THEN tp[n] := C.Filler; INC(n)
  ELSE
    c := I.Getch();
    IF C.Cbits(c) # ORD('"') THEN I.ch := c END;
    LOOP
      c := I.Getch();
      IF I.nlflg THEN EXIT END;
      IF n + 1 >= LEN(tp^) THEN
        NEW(t, LEN(tp^) + 10);
        FOR i := 0 TO n - 1 DO t[i] := tp[i] END;
        tp := t
      END;
      tp[n] := c; INC(n)
    END
  END;
  (* the text, ended by its newline, alone in its array *)
  NEW(t, n + 1);
  FOR i := 0 TO n - 1 DO t[i] := tp[i] END;
  t[n] := Nl;
  FT.MoreChars(k + 1);
  CT.Define(k, t, flag);
  I.Mark(k, I.ChBit, TRUE);
  DEC(I.copyf)
END Char;

PROCEDURE CaseChar; BEGIN Char(FALSE) END CaseChar;
PROCEDURE CaseFchar; BEGIN Char(TRUE) END CaseFchar;

(* caserchar: .rchar c ...: the characters' definitions removed *)
PROCEDURE CaseRchar;
VAR k: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  REPEAT
    k := C.Cbits(I.Getch());
    CT.SetText(k, NIL);
    I.Mark(k, I.ChBit, FALSE)
  UNTIL I.Skip(FALSE) OR I.abandoned
END CaseRchar;

(* Setting a character *)

(* prepchar: a new charout entry, and the output going to a diversion
   of its own, in a fresh copy of the environment, filled at the left
   margin with no indent; its number *)
PROCEDURE Prepchar(VAR fp: FmtChar): INTEGER;
VAR n: INTEGER; p: O.Div; m: Ma.Macro; hp: R.Reg;
BEGIN
  IF O.dip # O.d THEN  (* wbt(0) *)
    Ma.Put(O.dip.def, 0); DEC(O.dip.def.pos)
  END;
  n := CT.New();
  fp.savedip := O.dip;
  p := O.NewDiv(); m := Ma.NewText(p.def); p.prev := O.dip;
  O.dip := p;
  CT.charout[n].op := p.def.body;
  fp.savnflush := I.nflush;
  fp.savvflag := N.vflag; N.vflag := 0;
  fp.savvpt := L.vpt; L.vpt := 0;
  hp := R.Get(R.HP); fp.savhp := hp.val;
  NEW(fp.saveev); fp.saveev^ := E.env; E.Copy(fp.saveev^);
  E.env.in := 0; E.env.in1 := 0;
  E.env.fi := 0;
  RETURN n
END Prepchar;

(* restchar: the output, environment and state prepchar changed, back;
   with keepf, the size and font set in the text kept *)
PROCEDURE Restchar(VAR fp: FmtChar; keepf: BOOLEAN);
VAR hp: R.Reg;
BEGIN
  Ma.Put(O.dip.def, 0); DEC(O.dip.def.pos);  (* wbt(0) *)
  O.dip := fp.savedip;
  E.Release(E.env);
  IF keepf THEN
    fp.saveev.apts := E.env.apts; fp.saveev.apts1 := E.env.apts1;
    fp.saveev.pts := E.env.pts; fp.saveev.pts1 := E.env.pts1;
    fp.saveev.font := E.env.font; fp.saveev.font1 := E.env.font1;
    fp.saveev.chbits := E.env.chbits; fp.saveev.spbits := E.env.spbits
  END;
  E.env := fp.saveev^;
  I.nflush := fp.savnflush;
  N.vflag := fp.savvflag;
  L.vpt := fp.savvpt;
  hp := R.Get(R.HP); hp.val := fp.savhp
END Restchar;

(* the character .char defines for code k (through .tr), if any *)
PROCEDURE Defined(k: INTEGER): BOOLEAN;
BEGIN
  IF (FT.trtab # NIL) & (k >= 0) & (k < LEN(FT.trtab^)) THEN
    k := FT.trtab[k]
  END;
  RETURN CT.Text(k) # NIL
END Defined;

(* setchar: c, a character .char defines, set: the CHAR that stands
   for it; or c itself, if .fchar defines it and its font has it
   (on the typesetter only: under NROFF the C has no onfont, and a
   .fchar character is always replaced) *)
PROCEDURE SetChar(c: Tchar): Tchar;
VAR f: FmtChar; k, n, savxflag, saveschar: INTEGER; csp: CT.Tchars;
  w: INTEGER;
BEGIN
  k := C.Cbits(c);
  IF (FT.trtab # NIL) & (k < LEN(FT.trtab^)) THEN k := FT.trtab[k] END;
  IF CT.Fallback(k) & ~Dev.dev.terminal & W.Onfont(c) THEN RETURN c END;
  IF C.IsZbit(c) THEN RETURN c END;
  n := Prepchar(f);
  INC(Cp.fmtchar);
  savxflag := I.xflag; I.xflag := 3;
  saveschar := Ma.eschar; Ma.eschar := ORD("\");
  csp := CT.Text(k);
  CT.SetText(k, NIL);
  I.Pushback(csp^, SHORT(LEN(csp^)));
  L.Text;
  L.Tbreak;
  I.nlflg := FALSE;
  CT.charout[n].ch := c;
  (* the widest line, less the track of the last character width
     measured, plus the track a space has in c's size and font *)
  CT.charout[n].width := O.dip.maxl - W.lasttrack;
  w := Dev.dev.Width(L.Or(ORD(" "), L.Sfmask(c)));  (* for its lasttrack *)
  INC(CT.charout[n].width, W.lasttrack);
  CT.charout[n].height := E.env.maxcht;
  CT.charout[n].depth := E.env.maxcdp;
  Restchar(f, FALSE);
  CT.SetText(k, csp);
  Ma.eschar := saveschar;
  I.xflag := savxflag;
  DEC(Cp.fmtchar);
  RETURN Es.MkXFunc(C.Char, n)
END SetChar;

(* setZ: \Z'text', the text set at no width; 0 at a motion *)
PROCEDURE SetZ(): Tchar;
VAR f: FmtChar; n: INTEGER; i: Tchar;
BEGIN
  i := I.Getch();
  IF C.IsMot(i) THEN RETURN 0 END;
  n := Prepchar(f);
  E.env.stopch := i;
  CT.charout[n].ch := L.Or(C.Filler, L.Sfmask(i));
  L.Text;
  IF I.nlflg THEN Es.NoDelim(i) END;
  CT.charout[n].ch := 0;
  Restchar(f, TRUE);
  RETURN Es.MkXFunc(C.Char, n)
END SetZ;

PROCEDURE Init*;
BEGIN
  CT.Init;
  T.Set("char", CaseChar); T.Set("fchar", CaseFchar);
  T.Set("rchar", CaseRchar);
  I.charDefined := Defined; I.setchar := SetChar; Es.setZ := SetZ
END Init;

END TroffCharReqs.

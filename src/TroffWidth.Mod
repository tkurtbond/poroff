MODULE TroffWidth;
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
(*	from OpenSolaris "t10.c	1.11	05/06/08 SMI"	*)
(*	from OpenSolaris "t6.c	1.9	05/06/08 SMI"	*)
(*	from OpenSolaris "n4.c	1.8	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)t10.c	1.98 (gritter) 8/19/08
 * Sccsid @(#)t6.c	1.194 (gritter) 2/7/10
 * Sccsid @(#)n4.c	1.102 (gritter) 10/23/09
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
(* TroffWidth: the widths of characters, and the point size and font
   they are set in. From t6.c: width, zapwcache, getcw, abscw, onfont,
   fvert2pts, getascender, getdescender, kernadjust, getkw, xbits,
   casess, caseminss, caseps, casps1, casevs, findps, mchbits, setps, setht, setslant, caseft,
   setfont, setwd, getfzoom, pts2u and u2pts; t10.c: ptinit's settings
   of the environment; n4.c: the registers of sizes and fonts (.s, .f,
   .w, .b, .ascender, .descender, .fp, .ss, .sss, .minss, .letss,
   .fzoom, .ps, .psr, .sr). CDDL, as they are.

   The C's globals for these (ext.h's xfont, xpts, ...) are this
   module's variables, under the same names; widthp is TroffFontTab's. _minflg, width's
   copy of minflg for getcw, is minWas.

   Not here yet: .char's characters (charout) and \(, \[, \C and \N
   (setch, setabs) are Phase 7.7's; html is never set. getkw kerns by
   .kernpair's pairs (TroffFonts' table, which klook searches through
   findchar here) and .kernafter's and .kernbefore's tables, which
   TroffKern's requests fill. *)

IMPORT SYSTEM, RoffAfm, S := RoffStrings,
  C := TroffChars, I := TroffInput, Ma := TroffMacros, N := TroffNum,
  R := TroffRegs, E := TroffEnv, Es := TroffEscapes, F := TroffFonts,
  T := TroffMain, Cond := TroffCond, Msg := TroffMsg, RoffDiag,
  Cp := TroffCopy, CT := TroffCharTab, FT := TroffFontTab;

CONST
  Space = 32;

TYPE
  Tchar = C.Tchar;

  (* struct widcache: a character's width, cached for its font and
     size *)
  Cache = RECORD
    fontpts: INTEGER;  (* xfont + (xpts << 8), or 0: none *)
    width, rst, rsb, track: INTEGER;
    evid: S.String  (* the environment's evname, for the space *)
  END;
  Caches = POINTER TO ARRAY OF Cache;

VAR
  widcache: Caches;  (* by character code - 32 *)
  minflg*: BOOLEAN;  (* the next space is to be the least (.minss) *)
  minspc*: INTEGER;  (* what that space is short of a whole one *)
  minWas: BOOLEAN;  (* _minflg: minflg, for getcw *)
  rawwidth*: INTEGER;  (* the width found last, less its track *)
  lasttrack*, lastkern*: INTEGER;  (* its track; the last kerning *)
  lastrst*, lastrsb*: INTEGER;  (* its height and depth *)
  xfont*, xpts*: INTEGER;  (* the font and size of what is measured *)
  pfont*, ppts*: INTEGER;  (* those of the last character with them *)
  mfont*, mpts*: INTEGER;  (* xbits(i, 2)'s *)
  oldbits*: INTEGER;  (* that character's sfbits *)
  setwdf*: INTEGER;  (* \w is measuring *)
  bd*, cs*, ccs*: INTEGER;  (* getcw's: the font's .bd, .cs, .cs size *)
  lettrack*: INTEGER;  (* the letter spacing of a line (Phase 8.2) *)
  horscale*: LONGREAL;  (* its horizontal scale, or 0 (Phase 8.2) *)
  kern*: INTEGER;  (* .kern: pairs are kerned *)
  spacewidth*: BOOLEAN;  (* .spacewidth: the font's own space *)

(* Units *)

(* (int) x, toward 0 *)
PROCEDURE Trunc(x: LONGREAL): INTEGER;
BEGIN
  IF x >= 0 THEN RETURN SHORT(ENTIER(x)) END;
  RETURN -SHORT(ENTIER(-x))
END Trunc;

(* a / b, toward 0, as C's *)
PROCEDURE CDiv(a, b: LONGINT): INTEGER;
BEGIN
  IF (a >= 0) = (b > 0) THEN RETURN SHORT(ABS(a) DIV ABS(b)) END;
  RETURN -SHORT(ABS(a) DIV ABS(b))
END CDiv;

(* pts2u: p points in units *)
PROCEDURE Pts2u*(p: INTEGER): INTEGER;
BEGIN
  RETURN CDiv(LONG(p) * F.inch, 72)
END Pts2u;

(* u2pts: u units in points *)
PROCEDURE U2pts*(u: INTEGER): LONGREAL;
BEGIN
  RETURN u * 72.0D0 / F.inch
END U2pts;

(* EMPTS: an em of the size u, before it is made an int *)
PROCEDURE EmPts*(u: INTEGER): LONGREAL;
BEGIN
  RETURN (F.inch * U2pts(u) + 36) / 72
END EmPts;

(* EM: the em of the size now *)
PROCEDURE Em(): INTEGER;
BEGIN
  RETURN Trunc(EmPts(E.env.pts))
END Em;

(* a | b *)
PROCEDURE Or(a, b: INTEGER): INTEGER;
BEGIN
  RETURN SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, a) + SYSTEM.VAL(SET, b))
END Or;

(* (k * z * u2pts(s) + Unitwidth / 2) / Unitwidth: k of a font's
   units at the size s, in troff's *)
PROCEDURE Scale(k: INTEGER; z: LONGREAL; s: INTEGER): INTEGER;
BEGIN
  RETURN Trunc((k * z * U2pts(s) + F.unitwidth DIV 2) / F.unitwidth)
END Scale;

(* (k * u2pts(xpts) + Unitwidth / 2) / Unitwidth: k thousandths of an
   em (a .lhang's or .rhang's) at the size last measured, in units *)
PROCEDURE Hang*(k: INTEGER): INTEGER;
BEGIN
  RETURN Scale(k, 1.0, xpts)
END Hang;

(* The width cache *)

(* widcache, with room for the character i - 32 *)
PROCEDURE Room(i: INTEGER);
VAR n, k: INTEGER; w: Caches;
BEGIN
  IF (widcache = NIL) OR (i >= LEN(widcache^)) THEN
    n := FT.nchars; IF n <= i THEN n := i + 1 END;
    NEW(w, n);
    FOR k := 0 TO n - 1 DO
      IF (widcache # NIL) & (k < LEN(widcache^)) THEN w[k] := widcache[k]
      ELSE w[k].fontpts := 0; w[k].evid := NIL
      END
    END;
    widcache := w
  END
END Room;

(* zapwcache: the cache cleared; spaceOnly, only the space's *)
PROCEDURE ZapWCache*(spaceOnly: BOOLEAN);
VAR i: INTEGER;
BEGIN
  IF widcache = NIL THEN RETURN END;
  IF spaceOnly THEN widcache[0].fontpts := 0; RETURN END;
  FOR i := 0 TO SHORT(LEN(widcache^)) - 1 DO widcache[i].fontpts := 0 END
END ZapWCache;

PROCEDURE ZapSpace;
BEGIN
  ZapWCache(TRUE)
END ZapSpace;

(* Widths *)

(* xbits: xfont and xpts from i's font and size; if it has no size,
   from the environment's (bitf 0), the last character's (1) or mfont
   and mpts (2) *)
PROCEDURE Xbits*(i: Tchar; bitf: INTEGER);
VAR k: INTEGER;
BEGIN
  xfont := C.Fbits(i);
  k := C.Sbits(i);
  IF k # 0 THEN
    IF F.dev.anysize & (I.xflag # 0) THEN xpts := k
    ELSE xpts := F.pstab[k - 1]
    END;
    oldbits := C.Sfbits(i); pfont := xfont; ppts := xpts
  ELSIF bitf = 0 THEN xfont := E.env.font; xpts := E.env.pts
  ELSIF bitf = 1 THEN xfont := pfont; xpts := ppts
  ELSIF bitf = 2 THEN xfont := mfont; xpts := mpts
  END
END Xbits;

(* abscw: the place of the font's character of code n in xfont's
   tables, or 0 *)
PROCEDURE Abscw(n: INTEGER): INTEGER;
VAR i, ncf: INTEGER; p: F.Pos;
BEGIN
  p := F.pos[xfont];
  ncf := p.nwfont MOD 100H;
  FOR i := 0 TO ncf - 1 DO
    IF p.code[i] = n THEN RETURN i END
  END;
  RETURN 0
END Abscw;

(* onfont: c is on its font *)
PROCEDURE Onfont*(c: Tchar): BOOLEAN;
VAR k, f: INTEGER;
BEGIN
  k := C.Cbits(c); f := C.Fbits(c);
  IF k <= Space THEN RETURN TRUE END;
  DEC(k, 32);
  IF k >= FT.nchtab + 128 - 32 THEN
    IF F.pos[f].afmpos > 0 THEN DEC(k, FT.nchtab + 128)
    ELSE xfont := f; RETURN Abscw(k + 32 - (FT.nchtab + 128)) # 0
    END
  END;
  RETURN F.Fitab(f, k) # 0
END Onfont;

(* lastrst and lastrsb from the bounding box of the character j of the
   AFM font at f, or else its ascender and descender, the C's "avoid
   zero values" *)
PROCEDURE Bbox(f, j: INTEGER);
VAR a: RoffAfm.Font;
BEGIN
  IF F.pos[f].afmpos > 0 THEN
    a := F.pos[f].afm;
    IF (a.box # NIL) & (j < LEN(a.box^)) & (a.box[j] # NIL) THEN
      lastrst := a.box[j][3]; lastrsb := a.box[j][1]
    ELSE lastrst := a.ascender; lastrsb := a.descender
    END
  END
END Bbox;

(* numtab[CT].val |= the kerning flags of the character j at f *)
PROCEDURE AddCt(f, j: INTEGER);
VAR ct: R.Reg;
BEGIN
  ct := R.Get(R.CT); ct.val := Or(ct.val, F.pos[f].kern[j])
END AddCt;

(* getcw: the width of the character i + 32 in xfont at xpts. A
   character not on xfont is looked for on its fallbacks, then on the
   fonts from the special font on; one on none of them is a space. *)
PROCEDURE Getcw*(i: INTEGER): INTEGER;
VAR k, j, ii, jj, t, ofont, cd, x, s, r: INTEGER;
  nocache, found, special: BOOLEAN; z, zv: LONGREAL; p, q: F.Pos; tr: F.Track;
BEGIN
  bd := 0; nocache := FALSE; ofont := xfont; z := 1; cd := 0;
  p := F.pos[xfont];
  IF (i >= FT.nchtab + 128 - 32) & (p.afmpos = 0) THEN
    (* a character by its code in the font (\N) *)
    j := Abscw(i + 32 - (FT.nchtab + 128)); found := FALSE
  ELSE
    IF i >= FT.nchtab + 128 - 32 THEN cd := FT.nchtab + 128; DEC(i, cd) END;
    IF i = 0 THEN j := -1 ELSE j := F.Fitab(xfont, i) END;
    found := j = 0
  END;
  IF j = -1 THEN  (* a space *)
    IF minWas THEN j := E.env.minspsz; nocache := TRUE
    ELSE j := E.env.spacesz
    END;
    IF p.cspacewidth >= 0 THEN k := p.cspacewidth
    ELSIF spacewidth OR (I.gflag # 0) THEN k := p.spacewidth
    ELSE k := p.width[0]
    END;
    (* .ss is in 36ths of an em, 12 by default *)
    k := CDiv(LONG(k) * j + 6, 12);
    lastrst := 0; lastrsb := 0
  ELSIF found THEN  (* not on xfont *)
    nocache := TRUE; found := FALSE; special := FALSE;
    IF p.fallback # NIL THEN
      jj := 0;
      WHILE ~found & (jj < LEN(p.fallback^)) & (p.fallback[jj] # 0) DO
        ii := F.FindFt(p.fallback[jj], FALSE);
        IF ii >= 0 THEN
          t := F.Ftrans(ii, i + 32) - 32; j := F.Fitab(ii, t);
          IF j # 0 THEN xfont := ii; found := TRUE END
        END;
        INC(jj)
      END
    END;
    IF ~found & (FT.smnt # 0) THEN
      ii := FT.smnt; jj := 0;
      WHILE ~found & (jj < FT.nfonts) DO
        IF (F.pos[ii] # NIL) & F.pos[ii].mounted THEN
          t := F.Ftrans(ii, i + 32) - 32; j := F.Fitab(ii, t);
          IF j # 0 THEN
            (* the C sets the font only with -x, the postprocessor
               finding it otherwise as troff did *)
            IF I.xflag # 0 THEN xfont := ii END;
            found := TRUE; special := TRUE
          END
        END;
        IF ~found THEN INC(jj); ii := ii MOD FT.nfonts + 1 END
      END
    END;
    IF found THEN
      q := F.pos[ii];
      k := q.width[j];
      Bbox(ii, j);
      (* .bd S F N: a special font's character is emboldened while F
         is the font it was asked for in. The C tests xfont, which -x
         has just made the special font, so outside .xflag 0 this
         held only for F = S itself; poroff tests the font asked for,
         as groff does (PLAN.md, Phase 7.7, chunk 2, #1b). A fallback
         font is tested as the C does. *)
      IF special & (ofont = FT.sbold) OR ~special & (xfont = FT.sbold) THEN
        bd := FT.bd[ii]
      END;
      IF setwdf # 0 THEN AddCt(ii, j) END
    ELSE  (* a space's width, of xfont *)
      k := p.width[0]; lastrst := 0; lastrsb := 0
    END
  ELSE
    IF setwdf # 0 THEN AddCt(xfont, j) END;
    Bbox(xfont, j);
    k := p.width[j];
    IF F.dev.anysize & (I.xflag # 0) & (p.zoom # 0) THEN z := p.zoom END
  END;
  zv := z;
  IF horscale # 0 THEN z := z * horscale; nocache := TRUE END;
  q := F.pos[ofont];
  IF bd = 0 THEN bd := FT.bd[ofont] END;
  cs := q.cs;
  IF cs # 0 THEN
    nocache := TRUE;
    ccs := q.ccs;
    IF ccs # 0 THEN x := Pts2u(ccs) ELSE x := xpts END;
    cs := Trunc(cs * EmPts(x) / 36)
  END;
  k := Scale(k, z, xpts);
  lastrst := Scale(lastrst, zv, xpts);
  lastrsb := Scale(lastrsb, zv, xpts);
  rawwidth := k;
  s := xpts; tr := q.track;
  lasttrack := 0;
  IF (s <= tr.s1) & (tr.n1 # 0) THEN lasttrack := tr.n1
  ELSIF (s >= tr.s2) & (tr.n2 # 0) THEN lasttrack := tr.n2
  ELSIF (s > tr.s1) & (s < tr.s2) THEN
    r := CDiv(LONG(s) * tr.n2 - LONG(s) * tr.n1 + LONG(tr.s2) * tr.n1
      - LONG(tr.s1) * tr.n2, tr.s2 - tr.s1);
    IF r # 0 THEN lasttrack := r END
  END;
  k := k + lasttrack + lettrack;
  INC(i, cd);
  Room(i);
  IF nocache OR (bd # 0) THEN widcache[i].fontpts := 0
  ELSE
    widcache[i].fontpts := xfont + xpts * 256;
    widcache[i].width := k - lettrack;
    widcache[i].rst := lastrst; widcache[i].rsb := lastrsb;
    widcache[i].track := lasttrack;
    widcache[i].evid := E.env.evname
  END;
  RETURN k
END Getcw;

(* ptout0's look in the cache: TRUE, with the width w of the character
   k at xfont and xpts and its track in lasttrack, if it is there and
   nothing would make it otherwise; then, as the C's, the font's .bd
   and .cs are taken as none. Unlike width's look, the space's
   environment is not checked. *)
PROCEDURE CachedWidth*(k: INTEGER; VAR w: INTEGER): BOOLEAN;
BEGIN
  Room(k - 32);
  IF (widcache[k-32].fontpts = xfont + xpts * 256) & (setwdf = 0)
      & (kern = 0) & (horscale = 0) THEN
    w := widcache[k-32].width;
    lasttrack := widcache[k-32].track;
    bd := 0; cs := 0;
    RETURN TRUE
  END;
  RETURN FALSE
END CachedWidth;

(* width: the width of j, set at its font and size *)
PROCEDURE Width*(j: Tchar): INTEGER;
VAR i, k, n: INTEGER;
BEGIN
  minWas := minflg; minflg := FALSE; minspc := 0;
  lasttrack := 0; rawwidth := 0; lastrst := 0; lastrsb := 0;
  IF C.IsAdjSpc(j) THEN RETURN 0 END;
  IF C.IsZbit(j) OR C.IsMot(j) THEN
    IF C.IsZbit(j) OR C.IsVMot(j) THEN RETURN 0 END;
    k := C.AbsMot(j);
    IF C.IsNMot(j) THEN k := -k END;
    RETURN k
  END;
  i := C.Cbits(j);
  IF i < Space THEN
    IF i = 8 THEN RETURN -FT.widthp
    ELSIF i = C.Presc THEN i := Ma.eschar
    ELSIF C.IsControl(i) THEN RETURN 0
    ELSIF C.IsXFunc(j, C.Char) THEN
      (* a .char's character: the width it was set at, with the line's
         letter spacing, and .bd and .cs as for any character *)
      n := CT.Index(j);
      IF n < 0 THEN RETURN 0 END;
      k := CT.charout[n].width + lettrack;
      lastrst := CT.charout[n].height; lastrsb := -CT.charout[n].depth;
      IF (bd # 0) & (Cp.fmtchar = 0) THEN INC(k, (bd - 1) * N.hor) END;
      IF (cs # 0) & (Cp.fmtchar = 0) THEN k := cs END;
      FT.widthp := k;
      RETURN k
    END
  ELSIF (i = Space) & C.IsSentSp(j) THEN
    minWas := FALSE; RETURN E.env.ses
  END;
  IF i = E.env.ohc THEN RETURN 0 END;
  IF (I.xflag = 0) OR ~C.IsDi(j) THEN
    IF i = C.Stretch THEN j := C.SetCbits(j, Space) END;
    IF i < LEN(FT.trtab^) THEN i := FT.trtab[i] END;
    i := F.Ftrans(C.Fbits(j), i)
  END;
  IF i < Space THEN RETURN 0 END;
  lasttrack := 0;
  IF C.Sfbits(j) = oldbits THEN xfont := pfont; xpts := ppts
  ELSE Xbits(j, 0)
  END;
  Room(i - 32);
  IF (widcache[i-32].fontpts = xfont + xpts * 256)
      & ((i > Space) OR (widcache[i-32].evid = E.env.evname))
      & (setwdf = 0) & ~minWas & (horscale = 0) THEN
    rawwidth := widcache[i-32].width - widcache[i-32].track;
    k := widcache[i-32].width + lettrack;
    lastrst := widcache[i-32].rst; lastrsb := widcache[i-32].rsb;
    lasttrack := widcache[i-32].track
  ELSE
    IF minWas & (i = Space) & (C.Cbits(j) # Space) THEN minWas := FALSE END;
    k := Getcw(i - 32);
    IF (i = Space) & minWas & (cs = 0) THEN
      minWas := FALSE; minspc := Getcw(0) - k
    END;
    minWas := FALSE;
    IF (bd # 0) & (Cp.fmtchar = 0) THEN INC(k, (bd - 1) * N.hor) END;
    IF (cs # 0) & (Cp.fmtchar = 0) THEN k := cs END
  END;
  FT.widthp := k;
  RETURN k
END Width;

(* fvert2pts: k of the font f's units, at the size s, in troff's *)
PROCEDURE Fvert2pts(f, s, k: INTEGER): INTEGER;
BEGIN
  IF k # 0 THEN
    k := Scale(k, 1, s);
    IF F.dev.anysize & (I.xflag # 0) & (F.pos[f].zoom # 0) THEN
      k := Trunc(k * LONG(F.pos[f].zoom))
    END
  END;
  RETURN k
END Fvert2pts;

(* getascender, getdescender: the font's, at the size now; 0 if it
   isn't AFM *)
PROCEDURE Ascender*(): INTEGER;
VAR p: F.Pos;
BEGIN
  p := F.pos[E.env.font];
  IF p.afmpos > 0 THEN RETURN Fvert2pts(E.env.font, E.env.pts, p.afm.ascender) END;
  RETURN 0
END Ascender;

PROCEDURE Descender*(): INTEGER;
VAR p: F.Pos;
BEGIN
  p := F.pos[E.env.font];
  IF p.afmpos > 0 THEN RETURN Fvert2pts(E.env.font, E.env.pts, p.afm.descender) END;
  RETURN 0
END Descender;

(* Kerning *)

(* findchar: the font c is found on, as getcw finds it: its own, or,
   if c is not there, the first of its fallbacks, then of the fonts
   from the special one on, that has it; -1 if none has. A space, and a
   code past the device's names, are taken to be on their own. *)
PROCEDURE FindChar(c: Tchar): INTEGER;
VAR f, i, ii, jj: INTEGER; p: F.Pos;
BEGIN
  f := C.Fbits(c);
  i := C.Cbits(c) - 32;
  IF (i + 32 # Space) & (i > 0) & (i < FT.nchtab + 128 - 32) & (F.Fitab(f, i) = 0) THEN
    p := F.pos[f];
    IF p.fallback # NIL THEN
      jj := 0;
      WHILE (jj < LEN(p.fallback^)) & (p.fallback[jj] # 0) DO
        ii := F.FindFt(p.fallback[jj], FALSE);
        IF (ii >= 0) & (F.Fitab(ii, i) # 0) THEN RETURN ii END;
        INC(jj)
      END
    END;
    IF FT.smnt # 0 THEN
      ii := FT.smnt;
      FOR jj := 0 TO FT.nfonts - 1 DO
        IF F.pos[ii].mounted & (F.Fitab(ii, i) # 0) THEN RETURN ii END;
        ii := ii MOD FT.nfonts + 1
      END
    END;
    RETURN -1
  END;
  RETURN f
END FindChar;

(* klook: TRUE, with its kerning in k, if c then e, each on the font
   findchar finds it on, are a pair of .kernpair's. findchar's 0 for a
   character on no font matches no pair, as .kernpair adds none of
   code 0. *)
PROCEDURE Klook(c, e: Tchar; VAR k: INTEGER): BOOLEAN;
VAR cf, ef: INTEGER;
BEGIN
  cf := FindChar(c); ef := FindChar(e);
  RETURN (cf >= 0) & (ef >= 0)
    & F.Klook(C.Cbits(c), cf, C.Cbits(e), ef, k)
END Klook;

(* getkw: the kerning of c then e: .kernpair's for the pair, or else
   their AFM font's, and .kernafter's for c and .kernbefore's for e *)
PROCEDURE GetKw*(c, e: Tchar): INTEGER;
VAR f, g, i, j, k, n, s, ci, ej: INTEGER; p: F.Pos;
BEGIN
  (* a .char's character kerns as the one it stands for; once, as in
     the C *)
  c := CT.Ch1(c); e := CT.Ch1(e);
  lastkern := 0;
  IF (kern = 0) OR C.IsZbit(c) OR C.IsZbit(e) OR C.IsMot(c) OR C.IsMot(e) THEN
    RETURN 0
  END;
  IF C.Sbits(c) # C.Sbits(e) THEN RETURN 0 END;
  f := C.Fbits(c); g := C.Fbits(e);
  s := C.Sbits(c);
  IF s = 0 THEN
    s := xpts;
    IF f = 0 THEN f := xfont END
  END;
  i := C.Cbits(c); j := C.Cbits(e);
  (* an XFUNC's font bits are its function, so the font is looked at
     only after *)
  IF (i = C.Slant) OR (j = C.Slant) OR (i = C.XFunc) OR (j = C.XFunc) THEN
    RETURN 0
  END;
  p := F.pos[f];
  IF p.cs # 0 THEN RETURN 0 END;
  k := 0;
  IF (i >= 32) & (j >= 32) THEN
    n := p.afmpos - 1;
    IF Klook(c, e, k) THEN
    ELSIF (n >= 0) & (n = F.pos[g].afmpos - 1) & (p.kernfont >= 0) THEN
      ci := i - 32; ej := j - 32;
      IF ci >= FT.nchtab + 128 THEN DEC(ci, FT.nchtab + 128) END;
      IF ej >= FT.nchtab + 128 THEN DEC(ej, FT.nchtab + 128) END;
      k := RoffAfm.Kern(p.afm, ci, ej);
      IF ABS(k) < p.kernfont THEN k := 0 END
    END;
    (* by the fonts c and e have, not f, which may be xfont *)
    IF j > 32 THEN INC(k, F.Single(F.pos[C.Fbits(c)].kernafter, i)) END;
    IF i > 32 THEN INC(k, F.Single(F.pos[C.Fbits(e)].kernbefore, j)) END
  END;
  IF k # 0 THEN
    k := Scale(k, 1, s);
    IF F.dev.anysize & (I.xflag # 0) & (p.zoom # 0) THEN
      k := Trunc(k * LONG(p.zoom))
    END
  END;
  lastkern := k;
  RETURN k
END GetKw;

(* c's code through .tr and its font's .ftr, with its size and font *)
PROCEDURE Translated(c: Tchar): Tchar;
VAR sf, k: INTEGER;
BEGIN
  sf := C.Sfbits(c);
  k := C.Cbits(c);
  IF k < LEN(FT.trtab^) THEN k := FT.trtab[k] END;
  c := C.SetSfbits(k, sf);
  RETURN C.SetSfbits(F.Ftrans(C.Fbits(c), C.Cbits(c)), sf)
END Translated;

(* kernadjust: the kerning of c then e, as they will be set *)
PROCEDURE KernAdjust*(c, e: Tchar): INTEGER;
BEGIN
  lastkern := 0;
  IF (kern = 0) OR C.IsMot(c) OR C.IsMot(e) OR C.IsZbit(c) OR C.IsZbit(e) THEN
    RETURN 0
  END;
  IF ~C.IsDi(c) THEN c := Translated(c) END;
  IF ~C.IsDi(e) THEN e := Translated(e) END;
  RETURN GetKw(c, e)
END KernAdjust;

(* Sizes *)

(* mchbits: chbits made from the size and font now, and the space
   sizes measured at them *)
PROCEDURE Mchbits*;
VAR i, j, k: INTEGER;
BEGIN
  i := E.env.pts;
  IF F.dev.anysize & (I.xflag # 0) THEN j := i - 1
  ELSE
    j := 0;
    LOOP
      k := F.pstab[j];
      IF i <= k THEN EXIT END;
      IF k = 0 THEN DEC(j); EXIT END;
      INC(j)
    END
  END;
  E.env.chbits := C.SetFbits(C.SetSbits(0, j + 1), E.env.font);
  ZapWCache(TRUE);
  IF E.env.minspsz # 0 THEN
    k := E.env.spacesz; E.env.spacesz := E.env.minspsz;
    E.env.minsps := Width(C.SetCbits(E.env.chbits, Space));
    E.env.spacesz := k;
    ZapWCache(TRUE)
  END;
  IF E.env.letspsz # 0 THEN
    k := E.env.spacesz; E.env.spacesz := E.env.letspsz;
    E.env.letsps := Width(C.SetCbits(E.env.chbits, Space));
    E.env.spacesz := k;
    ZapWCache(TRUE)
  END;
  k := E.env.spacesz; E.env.spacesz := E.env.sesspsz;
  E.env.ses := Width(C.SetCbits(E.env.chbits, Space));
  E.env.spacesz := k;
  ZapWCache(TRUE);
  E.env.sps := Width(C.SetCbits(E.env.chbits, Space));
  ZapWCache(TRUE)
END Mchbits;

(* findps: the size nearest i that the device has *)
PROCEDURE FindPs*(i: INTEGER): INTEGER;
VAR j, k: INTEGER;
BEGIN
  IF F.dev.anysize & (I.xflag # 0) THEN
    IF i <= 0 THEN i := F.pstab[0] END;
    RETURN i
  END;
  j := 0; k := 0;
  WHILE F.pstab[j] # 0 DO
    IF ABS(F.pstab[j] - i) < ABS(F.pstab[k] - i) THEN k := j END;
    INC(j)
  END;
  RETURN F.pstab[k]
END FindPs;

(* casps1: the size i (in units), as asked for; the size set the
   device's nearest. As in the C, 0 and less are not refused. *)
PROCEDURE Casps1*(i: INTEGER);
BEGIN
  E.env.apts1 := E.env.apts; E.env.apts := i;
  E.env.pts1 := E.env.pts; E.env.pts := FindPs(i);
  Mchbits
END Casps1;

(* .ps n: in points; with -x, a unit may be given *)
(* A negative space size ignored, under -w range, as groff does (the
   user's choice, Phase 7.5, chunk 3, #1b): the C takes its low seven
   bits, so that .ss -5 made spaces of 123/36 em *)
PROCEDURE NegativeSize(what: ARRAY OF CHAR; i: INTEGER);
BEGIN
  IF Msg.Warns(Msg.WarnRange) THEN
    Msg.Begin;
    RoffDiag.String("ignoring negative "); RoffDiag.String(what);
    RoffDiag.String(" size "); RoffDiag.Int(i);
    Msg.End
  END
END NegativeSize;

(* casess: .ss N [M], or .minss N (min). M, the sentence space, is
   read only under -x, and only by .ss. A negative N or M is ignored
   on its own, with a warning *)
PROCEDURE Ss(min: BOOLEAN);
VAR i, j: INTEGER;
BEGIN
  INC(N.noscale);
  IF I.Skip(~min) THEN E.env.minsps := 0; E.env.minspsz := 0
  ELSE
    i := N.Hatoi();
    IF (i # 0) & ~N.nonumb THEN
      IF (I.xflag # 0) & ~min & ~I.Skip(FALSE) THEN
        j := N.Hatoi();
        IF N.nonumb THEN (* the C leaves it *)
        ELSIF j < 0 THEN NegativeSize("sentence space", j)
        ELSE
          E.env.sesspsz := j MOD 128; E.env.spacesz := E.env.sesspsz;
          ZapWCache(TRUE);
          E.env.ses := Width(C.SetCbits(E.env.chbits, Space))
        END
      END;
      IF i < 0 THEN
        IF min THEN NegativeSize("minimum space", i)
        ELSE NegativeSize("space", i)
        END
      ELSIF min THEN
        j := E.env.spacesz;
        E.env.minspsz := i MOD 128; E.env.spacesz := E.env.minspsz;
        ZapWCache(TRUE);
        E.env.minsps := Width(C.SetCbits(E.env.chbits, Space));
        E.env.spacesz := j;
        ZapWCache(FALSE);
        E.env.sps := Width(C.SetCbits(E.env.chbits, Space))
      ELSE
        E.env.spacesz := i MOD 128;
        ZapWCache(FALSE);
        E.env.sps := Width(C.SetCbits(E.env.chbits, Space));
        IF E.env.minspsz > E.env.spacesz THEN
          E.env.minsps := 0; E.env.minspsz := 0
        END
      END
    END
  END;
  N.noscale := 0
END Ss;

PROCEDURE CaseSs; BEGIN Ss(FALSE) END CaseSs;
PROCEDURE CaseMinss; BEGIN Ss(TRUE) END CaseMinss;

PROCEDURE CasePs;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN i := E.env.apts1
  ELSE
    IF I.xflag = 0 THEN
      INC(N.noscale);
      E.env.apts := Trunc(U2pts(E.env.apts))
    ELSE N.dfact := F.inch; N.dfactd := 72; N.res := N.vert
    END;
    i := N.Inumb(E.env.apts);
    IF I.xflag = 0 THEN
      DEC(N.noscale);
      i := Pts2u(i); E.env.apts := Pts2u(E.env.apts)
    END;
    IF N.nonumb THEN RETURN END
  END;
  Casps1(i)
END CasePs;

(* casevs: .vs, the vertical spacing, in points if no unit is given,
   at least one basic unit *)
PROCEDURE CaseVs;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN END;
  INC(N.vflag);
  N.dfact := F.inch; N.dfactd := 72; N.res := N.vert;
  i := N.Inumb(E.env.lss);
  IF N.nonumb THEN i := E.env.lss1 END;
  IF (I.xflag # 0) & (i < 0) THEN
    IF Msg.Warns(Msg.WarnRange) THEN
      Msg.Error("negative vertical spacing ignored")
    END;
    i := E.env.lss1
  END;
  IF i < N.vert THEN i := N.vert END;
  E.env.lss1 := E.env.lss;
  E.env.lss := i
END CaseVs;

PROCEDURE IsDigit(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

(* setps: \sn, \sdd (the first digit 1 to 3), \s(dd, \s+n, \s-n, \s+(dd,
   \s-(dd, \s0; with -x, \s[n], \s'n', \s+[n], \s-'n' *)
PROCEDURE SetPs;
VAR c: Tchar; i, j, k: INTEGER;
BEGIN
  j := 0;
  c := I.Getch(); i := C.Cbits(c);
  IF C.IsMot(c) & (I.xflag # 0) THEN RETURN END;
  IF IsDigit(i) THEN
    DEC(i, ORD("0"));
    IF i = 0 THEN j := E.env.apts1
    ELSE
      j := -1;
      IF i <= 3 THEN
        I.ch := I.Getch(); j := C.Cbits(I.ch);
        IF IsDigit(j) THEN
          j := 10 * i + j - ORD("0"); I.ch := 0; j := Pts2u(j)
        ELSE j := -1
        END
      END;
      IF j = -1 THEN j := Pts2u(i) END
    END
  ELSIF i = ORD("(") THEN
    j := C.Cbits(I.Getch()) - ORD("0");
    j := 10 * j + C.Cbits(I.Getch()) - ORD("0");
    IF j = 0 THEN j := E.env.apts1 ELSE j := Pts2u(j) END
  ELSIF (i = ORD("+")) OR (i = ORD("-")) THEN
    c := I.Getch(); j := C.Cbits(c);
    IF IsDigit(j) THEN j := Pts2u(j - ORD("0"))
    ELSIF j = ORD("(") THEN
      j := C.Cbits(I.Getch()) - ORD("0");
      j := 10 * j + C.Cbits(I.Getch()) - ORD("0");
      j := Pts2u(j)
    ELSIF I.xflag # 0 THEN
      IF j = ORD("[") THEN k := ORD("]") ELSE k := j END;
      c := C.SetCbits(c, k);
      N.dfact := F.inch; N.dfactd := 72; N.res := N.hor;
      j := N.Hatoi();
      N.res := 1; N.dfactd := 1; N.dfact := 1;
      IF N.nonumb THEN RETURN END;
      IF ~Es.IsSame(I.Getch(), c) THEN I.NoDelim(k) END
    END;
    (* without -x, a character not a digit or ( is taken as its code,
       as in the C *)
    IF i = ORD("-") THEN j := -j END;
    INC(j, E.env.apts)
  ELSIF I.xflag # 0 THEN
    IF i = ORD("[") THEN i := ORD("]"); c := C.SetCbits(c, i) END;
    N.dfact := F.inch; N.dfactd := 72; N.res := N.hor;
    j := N.Inumb2(E.env.apts, k);
    IF N.nonumb THEN RETURN END;
    IF (j = 0) & (k = 0) THEN j := E.env.apts1 END;
    IF ~Es.IsSame(I.Getch(), c) THEN I.NoDelim(i) END
  END;
  Casps1(j)
END SetPs;

(* setht: \H'n', the height characters are set at *)
PROCEDURE SetHt(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  N.dfact := F.inch; N.dfactd := 72; N.res := N.vert;
  n := N.Inumb(E.env.apts);
  c := I.Getch();
  IF (n = 0) OR N.nonumb THEN n := E.env.apts END;
  c := C.SetSbits(C.SetFbits(C.With(C.CharHt, C.ZBit), E.env.font), n);
  RETURN c
END SetHt;

(* setslant: \S'n', the slant characters are set at *)
PROCEDURE SetSlant(): Tchar;
VAR n: INTEGER; c: Tchar;
BEGIN
  c := I.Getch();
  n := N.Inumb(0);
  c := I.Getch();
  IF N.nonumb THEN n := 0 END;
  c := C.SetSbits(C.SetFbits(C.With(C.Slant, C.ZBit), E.env.font), n + 180);
  RETURN c
END SetSlant;

(* Fonts *)

(* setfont: the font named next made the font now: by .ft's argument
   (request) or \f's. P or none is the font before; a font not mounted
   is mounted at the next position, as findft does. *)
PROCEDURE SetFont(request: BOOLEAN);
VAR i, j: INTEGER;
BEGIN
  IF request THEN i := I.Getrq({0, 1}) ELSE i := I.Getsn(TRUE) END;
  IF (i = 0) OR (i = ORD("P")) THEN j := E.env.font1
  ELSIF i = ORD("0") THEN RETURN
  ELSE
    j := F.FindFt(i, FALSE);
    IF j = -1 THEN
      (* The C then tried setfp(0, i), to mount it at 0. That reads the
         font file findft's setfp has just failed to read, so it fails
         too, and writes "Can't load font" a second time; here, it is
         written once (PLAN.md, Phase 7.5, chunk 1, #3b). *)
      IF I.xflag # 0 THEN E.env.font1 := E.env.font END;
      RETURN
    END
  END;
  E.env.font1 := E.env.font; E.env.font := j;
  Mchbits
END SetFont;

PROCEDURE SetFont0;
BEGIN
  SetFont(FALSE)
END SetFont0;

(* .ft name *)
PROCEDURE CaseFt;
BEGIN
  IF I.Skip(FALSE) THEN END;
  SetFont(TRUE)
END CaseFt;

(* .if F name: findft(name, 0) != -1 in the C, which mounted the font
   to find out; F.Known, which doesn't (#2b) *)
PROCEDURE FontExists(name: INTEGER): BOOLEAN;
BEGIN
  RETURN F.Known(name)
END FontExists;

(* \w *)

(* setwd: \w'...', the width of what is between the delimiters, read
   back as a number; ct, sb and st (and rst and rsb) set from it *)
PROCEDURE SetWd;
VAR base, wid, emsz, k, n, rst, rsb: INTEGER;
  savhp, savapts, savapts1, savfont, savfont1, savpts, savpts1, savlgf: INTEGER;
  i, delim, lasti: Tchar; hp, sb, st, ct: R.Reg; t: R.Chars; measure: BOOLEAN;
BEGIN
  sb := R.Get(R.SB); st := R.Get(R.ST); ct := R.Get(R.CT);
  base := 0; sb.val := 0; st.val := 0; wid := 0; ct.val := 0;
  rst := 0; rsb := 0; lasti := 0;
  i := I.Getch();
  IF C.IsMot(i) THEN RETURN END;
  delim := i;
  I.argdelim := SHORT(delim MOD 100000000H);
  n := I.noschr; I.noschr := 0;
  hp := R.Get(R.HP); savhp := hp.val; hp.val := 0;
  savapts := E.env.apts; savapts1 := E.env.apts1;
  savfont := E.env.font; savfont1 := E.env.font1;
  savpts := E.env.pts; savpts1 := E.env.pts1;
  savlgf := I.lgf; I.lgf := 0;
  INC(setwdf);
  LOOP
    i := I.Getch();
    IF Es.IsSame(i, delim) OR I.nlflg THEN EXIT END;
    k := Width(i);
    INC(k, KernAdjust(lasti, i));
    lasti := i;
    INC(wid, k);
    hp := R.Get(R.HP); INC(hp.val, k);
    measure := TRUE;
    IF ~C.IsMot(i) THEN emsz := Trunc((F.inch DIV 72) * U2pts(xpts))
    ELSIF C.IsVMot(i) THEN
      k := C.AbsMot(i);
      IF C.IsNMot(i) THEN k := -k END;
      DEC(base, k);
      emsz := 0
    ELSE measure := FALSE
    END;
    IF measure THEN
      sb := R.Get(R.SB); st := R.Get(R.ST);
      IF base < sb.val THEN sb.val := base END;
      k := base + emsz;
      IF k > st.val THEN st.val := k END;
      IF lastrst > rst THEN rst := lastrst END;
      IF lastrsb < rsb THEN rsb := lastrsb END
    END
  END;
  I.argdelim := 0;
  I.noschr := n;
  R.Clean(t); R.PutNumber(t, wid, 0, 0);
  IF ~Es.IsSame(i, delim) THEN
    I.NoDelim(SHORT(delim MOD 100H));
    (* Ended by the line's newline: in the C, the width was pushed back
       after it, so a request reading it (.nr a \w'abc) found its line
       ended and did nothing, and the width and the next line were
       text. Here the newline is put back after the width, so the width
       is read, and the line ends where it did (PLAN.md, Phase 7.5,
       chunk 1, #1a). *)
    IF I.nlflg THEN R.Put(t, i); I.nlflg := FALSE END
  END;
  IF t.n > 0 THEN I.Pushback(t.c^, t.n) END;
  R.Watched(R.Get(R.CT)); R.Watched(R.Get(R.SB)); R.Watched(R.Get(R.ST));
  R.SetNr("rst", rst, 0); R.SetNr("rsb", rsb, 0);
  hp := R.Get(R.HP); hp.val := savhp;
  E.env.apts := savapts; E.env.apts1 := savapts1;
  E.env.font := savfont; E.env.font1 := savfont1;
  E.env.pts := savpts; E.env.pts1 := savpts1;
  I.lgf := savlgf;
  Mchbits;
  setwdf := 0
END SetWd;

(* The registers *)

PROCEDURE RegS(VAR v: R.Value);
BEGIN
  v.kind := R.Real; v.r := SHORT(U2pts(E.env.pts))
END RegS;

PROCEDURE RegF(VAR v: R.Value);
BEGIN
  v.i := E.env.font
END RegF;

PROCEDURE RegW(VAR v: R.Value);
BEGIN
  v.i := FT.widthp
END RegW;

PROCEDURE RegB(VAR v: R.Value);
BEGIN
  v.i := FT.bd[E.env.font]
END RegB;

PROCEDURE RegAscender(VAR v: R.Value);
BEGIN
  v.i := Ascender()
END RegAscender;

PROCEDURE RegDescender(VAR v: R.Value);
BEGIN
  v.i := Descender()
END RegDescender;

PROCEDURE RegFp(VAR v: R.Value);
BEGIN
  v.i := F.NextFp()
END RegFp;

PROCEDURE RegSs(VAR v: R.Value);
BEGIN
  v.i := E.env.spacesz
END RegSs;

PROCEDURE RegSss(VAR v: R.Value);
BEGIN
  v.i := E.env.sesspsz
END RegSss;

PROCEDURE RegMinss(VAR v: R.Value);
BEGIN
  IF E.env.minspsz # 0 THEN v.i := E.env.minspsz ELSE v.i := E.env.spacesz END
END RegMinss;

PROCEDURE RegLetss(VAR v: R.Value);
BEGIN
  v.i := E.env.letspsz
END RegLetss;

PROCEDURE RegFzoom(VAR v: R.Value);
BEGIN
  v.kind := R.Real; v.r := F.pos[E.env.font].zoom
END RegFzoom;

PROCEDURE RegPs(VAR v: R.Value);
BEGIN
  v.i := E.env.pts
END RegPs;

PROCEDURE RegPsr(VAR v: R.Value);
BEGIN
  v.i := E.env.apts
END RegPsr;

PROCEDURE RegSr(VAR v: R.Value);
BEGIN
  v.kind := R.Real; v.r := SHORT(U2pts(E.env.apts))
END RegSr;

(* getch's backspace (n1.c): a backspace in the text is a motion back
   by a space's width in the current font and size *)
PROCEDURE Backspace(): Tchar;
BEGIN
  RETURN Es.Makem(-Width(C.SetCbits(E.env.chbits, Space)))
END Backspace;

(* Starting *)

(* ptinit's and init's settings: the device dev read from the font
   directory dir (RoffData.fontDir, or -F's) and its fonts mounted, the environment's sizes and spaces set from it, and the
   requests, escapes and registers of this module hooked in. FALSE,
   reported, if the device can't be read. *)
PROCEDURE Init*(dir: S.String; dev-: ARRAY OF CHAR): BOOLEAN;
VAR i: INTEGER;
BEGIN
  IF ~F.Init(dir, S.New(dev)) THEN RETURN FALSE END;
  widcache := NIL; Room(FT.nchars - 1);
  (* SPS and SES, EM/3, taken before pts is made units: 10 units *)
  E.env.sps := Trunc(EmPts(E.env.pts) / 3);
  E.env.ses := E.env.sps;
  FOR i := 0 TO 15 DO E.env.tabtab[i] := F.inch DIV 2 * (i + 1) END;
  E.env.spacesz := 12; E.env.sesspsz := 12;
  E.env.lss := 12 * F.inch DIV 72; E.env.lss1 := E.env.lss;
  E.env.ll := 65 * F.inch DIV 10; E.env.ll1 := E.env.ll;
  E.env.lt := E.env.ll; E.env.lt1 := E.env.ll;
  E.env.apts := Pts2u(E.env.apts); E.env.apts1 := Pts2u(E.env.apts1);
  E.env.pts := Pts2u(E.env.pts); E.env.pts1 := Pts2u(E.env.pts1);
  E.env.ics := Trunc(3 * (EmPts(E.env.pts) / 3));
  kern := I.xflag;
  N.em := Em;
  Es.setps := SetPs; Es.setfont := SetFont0; Es.setwd := SetWd;
  Es.setht := SetHt; Es.setslant := SetSlant; Es.width := Width;
  Es.mchbits := Mchbits; I.backspace := Backspace;
  F.zapwcache := ZapWCache;
  T.newCache := ZapSpace;
  Cond.fontExists := FontExists;
  T.Set("ft", CaseFt); T.Set("ps", CasePs);
  T.Set("vs", CaseVs);
  T.Set("ss", CaseSs); T.Set("minss", CaseMinss);
  T.Set("fp", F.CaseFp0); T.Set("fps", F.CaseFps);
  R.Enter(".s", RegS); R.Enter(".f", RegF); R.Enter(".w", RegW);
  R.Enter(".b", RegB); R.Enter(".ascender", RegAscender);
  R.Enter(".descender", RegDescender); R.Enter(".fp", RegFp);
  R.Enter(".ss", RegSs); R.Enter(".sss", RegSss);
  R.Enter(".minss", RegMinss); R.Enter(".letss", RegLetss);
  R.Enter(".fzoom", RegFzoom); R.Enter(".ps", RegPs);
  R.Enter(".psr", RegPsr); R.Enter(".sr", RegSr);
  Mchbits;
  RETURN TRUE
END Init;

BEGIN
  widcache := NIL; FT.widthp := 0; minflg := FALSE; minspc := 0;
  minWas := FALSE; rawwidth := 0; lasttrack := 0; lastkern := 0;
  lastrst := 0; lastrsb := 0; xfont := 0; xpts := 0; pfont := 0;
  ppts := 0; mfont := 0; mpts := 0; oldbits := -1; setwdf := 0;
  bd := 0; cs := 0; ccs := 0; lettrack := 0;
  horscale := 0; kern := 0; spacewidth := FALSE
END TroffWidth.

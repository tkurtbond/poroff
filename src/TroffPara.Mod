MODULE TroffPara;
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
(*	from OpenSolaris "n7.c	1.10	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n7.c	1.181 (gritter) 6/19/11
 *
 * Portions Copyright (c) 2014, 2015 Carsten Kunze
 *
 * Portions Copyright (c) 2017 Roy Fisher
 *)
(*
 * Copyright 1989 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n2.c	1.9	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n2.c	1.47 (gritter) 5/25/08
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
(* TroffPara: troff's paragraphs set at once (.ad p, .padj), Knuth and
   Plass's way. From n7.c: penalty, penalty_rf, addletadj, subletadj,
   subletspc, addletshpraw, is_exhyp, getrhang, parcomp,
   parlgzero, makepgpenal, parword, pbreak, parpr and parfmt; n2.c:
   done's paragraph not yet broken (donep). CDDL, as they are.

   TroffLine hands each word to parword (its hook) in place of movword
   while .ad p or .padj is on: the word goes into the paragraph's
   arrays (E.env.para, pgwordp and the others), split at its hyphen
   points and break characters into the pieces a line may end after.
   When the paragraph is broken (tbreak, also its hook), parfmt finds
   the breaks with the least cost (parcomp) and sets the lines
   (parpr), each through tbreak.

   The C's cost, hypc and brcnt are read at -1, so here their index is
   one more than the word's. The cost is the C's long double; here it
   is a LONGREAL, so a tie between two ways that differ only past a
   double's precision may go the other way.

   A trap sprung by one of its lines is read at once, in a main loop of
   its own (TroffMain.RunIn), as pbreak's mainloop does: parfmt pushes
   a frame for the paragraph that reads nothing (pushi(-2, 0,
   FLAG_PARAGRAPH)), the trap's macro is pushed above it, and when
   Popi comes down to the paragraph's frame it abandons the reads
   (TroffInput's landing, the C's longjmp to the frame's jmp), and the
   main loop returns to pbreak.

   A line's cost is penalty's under .wscalc 0, the C's own way, and
   penalty_rf's under the others (1 to 99: the C's curve with the
   newer settings, powers of the stretch, TeX's and Knuth and Plass's),
   with the room each line has for letter adjustment (addletadj and
   its kin), which .letpen weighs, and, but under .wscalc 0, the
   penalties for adjacent lines set very differently (.adjpenalty,
   .adjletpen). *)

IMPORT SYSTEM, RoffDiag, RoffReals, C := TroffChars, Dev := TroffDev, I := TroffInput,
  R := TroffRegs, E := TroffEnv, W := TroffWidth, F := TroffFonts,
  N := TroffNum, Msg := TroffMsg, L := TroffLine, Hy := TroffHyph,
  Lg := TroffLig, Ma := TroffMacros, T := TroffMain, FT := TroffFontTab;

CONST
  LaFact = 10000;  (* LAFACT *)
  InfPenalty0 = 1000000;  (* INFPENALTY0 *)
  InfPenalty = 1.0D9;  (* INFPENALTY *)
  MaxPenalty = 1.0D6;  (* MAXPENALTY *)
  PenalScale = 1.0D0 / 50;  (* PENALSCALE *)
  LsxMax = 250;  (* the looseness nodes kept *)
  Huge = MAX(LONGREAL);  (* HUGE_VAL *)

TYPE
  Tchar = C.Tchar;
  Reals = POINTER TO ARRAY OF LONGREAL;
  Ints = E.Ints;
  (* a line's or a word's room for letter adjustment: shrinking the
     letters (lsh) and spacing them (lsp), at the least and the most *)
  LetAdj = RECORD shmin, shmax, spmin, spmax: INTEGER END;
  LetAdjs = POINTER TO ARRAY OF LetAdj;

VAR
  donep*: BOOLEAN;  (* done is setting the paragraph not yet broken *)

(* t, a tchar holding a width, as an INTEGER *)
PROCEDURE Int(t: Tchar): INTEGER;
BEGIN
  RETURN SHORT(SHORT(t))
END Int;

(* the input's line number, .c *)
PROCEDURE LineNo(): INTEGER;
VAR r: R.Reg;
BEGIN
  r := R.Get(R.CD); RETURN r.val
END LineNo;

(* C's /, toward 0 *)
PROCEDURE CDiv(a, b: INTEGER): INTEGER;
BEGIN
  IF (a < 0) # (b < 0) THEN RETURN -((-a) DIV b) END;
  RETURN a DIV b
END CDiv;

PROCEDURE CDivAbs(a, b: INTEGER): INTEGER;
BEGIN
  IF b < 0 THEN RETURN CDiv(-a, -b) END;
  RETURN CDiv(a, b)
END CDivAbs;

(* getlsh: what c, w wide, adds to the room for letters' shrinking *)
PROCEDURE Getlsh(c: Tchar; w: INTEGER): INTEGER;
BEGIN
  IF Dev.dev.terminal THEN RETURN 0 END;  (* nroff's getlsh: 0 *)
  IF (E.env.ad = 0) OR (E.env.admod # 0) OR C.IsMot(c) OR C.IsZbit(c)
      OR (C.Cbits(c) <= ORD(" ")) THEN
    RETURN 0
  END;
  RETURN w
END Getlsh;

(* getlsh(c, rawwidth) * lshmin / LAFACT, as parword adds it *)
PROCEDURE Lsh(c: Tchar): INTEGER;
BEGIN
  RETURN CDivAbs(Getlsh(c, W.rawwidth) * E.env.lshmin, LaFact)
END Lsh;

(* wdpenal[q]: the penalty kept for the word's character q, or 0 *)
PROCEDURE WdPenal(q: INTEGER): INTEGER;
BEGIN
  IF (E.env.wdpenal # NIL) & (q >= 0) & (q < LEN(E.env.wdpenal^)) THEN
    RETURN E.env.wdpenal[q]
  END;
  RETURN 0
END WdPenal;

(* makepgpenal: a penalty as wdpenal keeps it (a \j's marked by
   L.PenalSet, the C's 0x80000000) as the paragraph's cost *)
PROCEDURE MakePgPenal(p: INTEGER): REAL;
BEGIN
  IF p >= L.PenalSet THEN DEC(p, L.PenalSet) END;
  DEC(p, InfPenalty0 + 1);
  IF p >= InfPenalty0 THEN RETURN SHORT(InfPenalty)
  ELSIF p <= -InfPenalty0 THEN RETURN -SHORT(InfPenalty)
  END;
  RETURN SHORT(p * PenalScale)
END MakePgPenal;

(* parlgzero: no ligature split at word i *)
PROCEDURE ParLgZero(i: INTEGER);
BEGIN
  E.env.pglgsc[i] := 0; E.env.pglgec[i] := 0; E.env.pglgsw[i] := 0;
  E.env.pglgew[i] := 0; E.env.pglgsh[i] := 0; E.env.pglgeh[i] := 0
END ParLgZero;

(* the paragraph's characters, with room for one more *)
PROCEDURE GrowPara;
VAR k: E.Tchars; j: INTEGER;
BEGIN
  IF E.env.pgchars + 1 >= E.env.pgcsize THEN
    INC(E.env.pgcsize, 600);
    NEW(k, E.env.pgcsize);
    FOR j := 0 TO E.env.pgchars - 1 DO k[j] := E.env.para[j] END;
    E.env.para := k
  END
END GrowPara;

(* and its spaces *)
PROCEDURE GrowSpaces;
VAR k: E.Tchars; j: INTEGER;
BEGIN
  IF E.env.pgspacs >= E.env.pgssize THEN
    INC(E.env.pgssize, 60);
    NEW(k, E.env.pgssize);
    FOR j := 0 TO E.env.pgspacs - 1 DO k[j] := E.env.parsp[j] END;
    E.env.parsp := k
  END
END GrowSpaces;

(* a new piece of word begun at pgwords, which has room after it *)
PROCEDURE NewWord;
VAR n: INTEGER;
BEGIN
  n := E.env.pgwords;
  E.env.pglno[n] := LineNo();
  E.env.pgspacp[n] := E.env.pgspacs;
  E.env.pgspacp[n + 1] := E.env.pgspacs;
  E.env.pgspacw[n] := 0; E.env.pgwordw[n] := 0; E.env.pghyphw[n] := 0;
  E.env.pgadspc[n] := 0; E.env.pglsphc[n] := 0; E.env.pgpenal[n] := 0;
  E.env.pgwdin[n] := E.env.in; E.env.pgwdll[n] := E.env.ll;
  E.env.pgflags[n] := 0
END NewWord;

(* parword: the word (at wordp, wch characters with the spaces before
   it) put in the paragraph, in place of movword: a piece ends at each
   hyphen point and after each character a line may break after *)
PROCEDURE Parword;
VAR a, c, w, wp, n, k, m: INTEGER; i, hc, e, s: Tchar; ip: Ma.Codes;
BEGIN
  IF E.env.pgwords + 1 >= E.env.pgsize THEN E.GrowPg END;
  IF E.env.shc # 0 THEN hc := E.env.shc ELSE hc := FT.cHyphen END;
  E.env.pglastw := E.env.pgwords;
  wp := E.env.wordp;
  a := 0; w := 0;
  n := E.env.pgwords;
  E.env.pglno[n] := LineNo();
  E.env.pgspacp[n] := E.env.pgspacs;
  E.env.pgpenal[n] := 0;
  E.env.pgwdin[n] := E.env.in;
  E.env.pgwdll[n] := E.env.ll;
  IF n = 0 THEN E.env.pgflags[n] := 0 END;
  E.env.un1 := -1;
  LOOP  (* the spaces before it *)
    i := L.WordAt(wp); INC(wp);
    c := C.Cbits(i);
    IF ((c # ORD(" ")) & (c # C.Stretch)) OR C.IsZbit(i) THEN EXIT END;
    DEC(E.env.wch);
    W.minflg := (E.env.minspsz # 0) & (E.env.ad # 0) & (E.env.admod = 0);
    INC(w, Dev.dev.Width(i));
    INC(a, W.minspc);
    INC(w, Dev.dev.KernAdjust(L.WordAt(wp - 1), L.WordAt(wp)));
    GrowSpaces;
    E.env.parsp[E.env.pgspacs] := i; INC(E.env.pgspacs);
    IF c = C.Stretch THEN E.env.pgpenal[n] := SHORT(InfPenalty)
    ELSIF WdPenal(wp - 1) # 0 THEN
      E.env.pgpenal[n] := MakePgPenal(WdPenal(wp - 1))
    END
  END;
  IF E.env.wch = 0 THEN RETURN END;
  E.env.pgspacp[n + 1] := E.env.pgspacs;
  DEC(wp);
  IF (wp > E.env.wordp) & (E.env.pgchars > 0) THEN
    (* the C kerns with wordp[0], the first space *)
    INC(w, Dev.dev.KernAdjust(E.env.para[E.env.pgchars - 1],
      L.WordAt(E.env.wordp)))
  END;
  DEC(E.env.wne, w);
  IF n # 0 THEN
    E.env.pgspacw[n] := w + a; E.env.pgadspc[n] := a
  ELSE
    E.env.pgspacw[n] := 0; E.env.pgadspc[n] := 0
  END;
  E.env.pghyphw[n] := 0;
  E.env.pglsphc[n] := 0;
  E.env.pgwordw[n] := 0;
  E.env.pgwordp[n] := E.env.pgchars;
  INC(E.env.pgne, E.env.pgspacw[n]);
  ParLgZero(n);
  ParLgZero(n + 1);
  IF E.env.wdhyf = -1 THEN E.env.wdhyf := E.env.hyf END;
  IF (E.env.hyoff = 0) & (E.env.wdhyf # 0) & (E.env.hlm # 0) THEN
    Hy.Hyphen(wp)
  END;
  L.hyp := 0;
  L.nhyp := 0;
  WHILE (L.hyp < E.NHYP) & (E.env.hyptr[L.hyp] # 0)
      & (E.env.hyptr[L.hyp] <= wp * 4) DO
    INC(L.hyp)
  END;
  WHILE E.env.wch # 0 DO
    n := E.env.pgwords;
    IF L.Ishyp(wp) & ~L.Maybreak(L.WordAt(wp - 1), TRUE) THEN
      i := L.Or(L.Sfmask(L.WordAt(wp - 1)), hc);
      w := Dev.dev.Width(i);
      INC(w, Dev.dev.KernAdjust(L.WordAt(wp - 1), i));
      E.env.pghyphw[n] := w;
      (* a hyphen point k letters into a ligature: the ligature is
         split there, its first letters (e) ending this piece before
         the hyphen, the rest (s) beginning the next. The C indexes
         lgrevtab[f] without checking that the font has one; Lg.Rev
         gives NIL then (decision 11). *)
      k := E.env.hyptr[L.hyp - 1] MOD 4;
      ip := NIL;
      IF (k # 0) & ~Dev.dev.terminal THEN  (* none under NROFF *)
        ip := Lg.Rev(C.Fbits(L.WordAt(wp)), C.Cbits(L.WordAt(wp)))
      END;
      IF ip # NIL THEN
        e := C.With(L.Or(Lg.Strlg(C.Fbits(L.WordAt(wp)), ip^, 0, k),
          L.Sfmask(L.WordAt(wp))), C.AutoLig);
        E.env.pglgec[n] := e;
        m := 0;
        WHILE (k + m < LEN(ip^)) & (ip[k + m] # 0) DO INC(m) END;
        s := C.With(L.Or(Lg.Strlg(C.Fbits(L.WordAt(wp)), ip^, k, m),
          L.Sfmask(L.WordAt(wp))), C.AutoLig);
        E.env.pglgsc[n + 1] := s;
        E.env.pglgew[n] := Dev.dev.Width(e);
        E.env.pglgeh[n] := Lsh(e);
        INC(E.env.pglgew[n], Dev.dev.KernAdjust(L.WordAt(wp - 1), e));
        INC(E.env.pghyphw[n], Dev.dev.KernAdjust(e, i));
        DEC(E.env.pghyphw[n], Dev.dev.KernAdjust(L.WordAt(wp - 1), i));
        E.env.pglgsw[n + 1] := Dev.dev.Width(s);
        E.env.pglgsh[n + 1] := Lsh(s);
        DEC(E.env.pglgsw[n + 1], Dev.dev.Width(L.WordAt(wp)));
        DEC(E.env.pglgsh[n + 1], Lsh(L.WordAt(wp)));
        INC(E.env.pglgsw[n + 1], Dev.dev.KernAdjust(s, L.WordAt(wp + 1)));
        DEC(E.env.pglgsw[n + 1],
          Dev.dev.KernAdjust(L.WordAt(wp), L.WordAt(wp + 1)))
      END
    END;
    IF (E.env.pghyphw[n] # 0)
        OR (wp > 0) & L.Maybreak(L.WordAt(wp - 1), TRUE) THEN
      IF E.env.pghyphw[n] # 0 THEN
        DEC(E.env.pghyphw[n], Dev.dev.KernAdjust(L.WordAt(wp - 1), L.WordAt(wp)))
      END;
      INC(E.env.pgne, E.env.pgwordw[n]);
      INC(E.env.pgwords); n := E.env.pgwords;
      E.env.pgwordp[n] := E.env.pgchars;
      IF n + 1 >= E.env.pgsize THEN E.GrowPg END;
      NewWord;
      ParLgZero(n + 1)
    END;
    i := L.WordAt(wp); INC(wp);
    w := Dev.dev.Width(i);
    INC(E.env.pglsphc[n], Lsh(i));
    INC(w, Dev.dev.KernAdjust(i, L.WordAt(wp)));
    DEC(E.env.wne, w);
    DEC(E.env.wch);
    INC(E.env.pgwordw[n], w);
    IF E.env.letsps # 0 THEN
      INC(E.env.pglsphc[n], CDivAbs(L.Getlsp(i) * E.env.lspmin, LaFact))
    END;
    GrowPara;
    E.env.para[E.env.pgchars] := i; INC(E.env.pgchars);
    IF WdPenal(wp - 1) # 0 THEN
      E.env.pgpenal[n] := MakePgPenal(WdPenal(wp - 1))
    END
  END;
  INC(E.env.pgne, E.env.pgwordw[E.env.pgwords]);
  INC(E.env.pgwords); n := E.env.pgwords;
  E.env.pgwordp[n] := E.env.pgchars;
  E.env.pgspacw[n] := 0; E.env.pgwordw[n] := 0; E.env.pghyphw[n] := 0;
  E.env.pgadspc[n] := 0; E.env.pglsphc[n] := 0; E.env.pgpenal[n] := 0;
  E.env.pgwdin[n] := E.env.in; E.env.pgwdll[n] := E.env.ll;
  E.env.pgflags[n] := 0;
  ParLgZero(n);
  IF E.env.spread # 0 THEN L.Tbreak END
END Parword;

(* penalty: the cost of a line k wide with s of space, the C's way
   (.wscalc 0); h, h2 and h3: it ends hyphenated, after a hyphenated
   line, or in the last word. In the C, a line not adjusted whose
   nel / 10 is 0 is divided by 0, as here, poc's reals being IEEE's
   and as silent as the C's: that gives infinity (MAXPENALTY, then)
   or, if the line fits exactly, a NaN, a cost no comparison takes *)
(* x rounded to a double (RoffReals.Double): the x87 on 32-bit x86
   keeps wider results in its registers *)
PROCEDURE D(x: LONGREAL): LONGREAL;
BEGIN RETURN RoffReals.Double(x)
END D;

PROCEDURE Penalty(k, s: INTEGER; h, h2, h3: BOOLEAN): LONGREAL;
(* each step rounded to a double, as the C's are where its doubles are
   SSE's: in nroff's cells costs tie often, and the x87's wider
   registers on 32-bit x86 would break the ties another way *)
VAR t, b: LONGREAL;
BEGIN
  t := E.env.nel - k;
  IF t >= 0 THEN t := D(D(t * 5) / 3) ELSE t := -t END;
  IF (E.env.ad # 0) & (E.env.admod = 0) THEN
    b := s;
    IF (k - s # 0)
        & ((E.env.letsps # 0) OR (E.env.lshmin # 0) OR (E.env.lshmax # 0))
    THEN
      b := D(b + D((k - s) / 100.0))
    END;
    IF b # 0 THEN t := D(t / b) END
  ELSE
    t := D(t / CDiv(E.env.nel, 10))
  END;
  IF h & (E.env.hypp # 0) THEN t := D(t + E.env.hypp) END;
  IF h2 & (E.env.hypp2 # 0) THEN t := D(t + E.env.hypp2) END;
  IF h3 & (E.env.hypp3 # 0) THEN t := D(t + E.env.hypp3) END;
  t := D(D(t * t) * t);
  IF t > MaxPenalty THEN t := MaxPenalty END;
  RETURN t
END Penalty;

(* is_exhyp: piece j ends in an explicit hyphen, which .exhyp counts as
   a hyphenation *)
PROCEDURE IsExhyp(j: INTEGER): BOOLEAN;
BEGIN
  RETURN (C.Cbits(E.env.para[E.env.pgwordp[j + 1] - 1]) = ORD("-"))
    & (E.env.exhyp # 0)
END IsExhyp;

(* getrhang: what a line ending in c may hang past its end: its track,
   its kerning with a space and its .rhang *)
PROCEDURE Getrhang(c: Tchar): INTEGER;
VAR x, r: INTEGER;
BEGIN
  x := Dev.dev.Width(c);
  r := W.lasttrack;
  INC(r, Dev.dev.KernAdjust(c, L.Or(ORD(" "), L.Sfmask(c))));
  IF (E.env.admod # 1) & ~C.IsMot(c) THEN
    x := F.Single(F.pos[W.xfont].rhang, C.Cbits(c));
    IF x # 0 THEN INC(r, W.Hang(x)) END
  END;
  RETURN r
END Getrhang;

(* C's (int) of a double: toward 0. Only for values an INTEGER holds *)
PROCEDURE Trunc(x: LONGREAL): INTEGER;
BEGIN
  IF x >= 0 THEN RETURN SHORT(ENTIER(x)) END;
  RETURN -SHORT(ENTIER(-x))
END Trunc;

(* addletadj: c's room for shrinking (lsh) and letter spacing (lsp)
   added to a's. The C adds getlsp(c) * lspmin to the room for
   spacing out (llspmax), not lspmax: wrong logic, fixed here *)
PROCEDURE AddLetAdj(c: Tchar; VAR a: LetAdj);
VAR w, sp: INTEGER;
BEGIN
  w := Dev.dev.Width(c);
  w := Getlsh(c, W.rawwidth); sp := L.Getlsp(c);
  INC(a.shmin, CDivAbs(w * E.env.lshmin, LaFact));
  INC(a.shmax, CDivAbs(w * E.env.lshmax, LaFact));
  INC(a.spmin, CDivAbs(sp * E.env.lspmin, LaFact));
  INC(a.spmax, CDivAbs(sp * E.env.lspmax, LaFact))
END AddLetAdj;

(* subletadj: c's room taken from a's, lspmax fixed as in AddLetAdj *)
PROCEDURE SubLetAdj(c: Tchar; VAR a: LetAdj);
VAR w, sp: INTEGER;
BEGIN
  w := Dev.dev.Width(c);
  w := Getlsh(c, W.rawwidth); sp := L.Getlsp(c);
  DEC(a.shmin, CDivAbs(w * E.env.lshmin, LaFact));
  DEC(a.shmax, CDivAbs(w * E.env.lshmax, LaFact));
  DEC(a.spmin, CDivAbs(sp * E.env.lspmin, LaFact));
  DEC(a.spmax, CDivAbs(sp * E.env.lspmax, LaFact))
END SubLetAdj;

(* subletspc: c's letter spacing taken from a's (the line's last
   letter has none after it), lspmax fixed as in AddLetAdj *)
PROCEDURE SubLetSpc(c: Tchar; VAR a: LetAdj);
VAR sp: INTEGER;
BEGIN
  sp := L.Getlsp(c);
  DEC(a.spmin, CDivAbs(sp * E.env.lspmin, LaFact));
  DEC(a.spmax, CDivAbs(sp * E.env.lspmax, LaFact))
END SubLetSpc;

(* addletshpraw: a hyphen wid wide's room for shrinking added to a's *)
PROCEDURE AddLetShpRaw(wid: INTEGER; VAR a: LetAdj);
BEGIN
  INC(a.shmin, CDivAbs(wid * E.env.lshmin, LaFact));
  INC(a.shmax, CDivAbs(wid * E.env.lshmax, LaFact))
END AddLetShpRaw;

(* penalty_rf: the cost of a line k wide with s of space, under
   .wscalc 1 to 99. h1: it ends hyphenated; h2: after a hyphenated
   line; h3: in the last word; h4: it is the last line, after a
   hyphenated one; h5: it ends in an explicit hyphen (.exhyp). la: its
   room for letter adjustment, spaces its spaces, chars its
   characters; rhang: what it may hang past its end. rj: how far it
   is stretched (> 0) or shrunk (< 0), 1 at the limits .wsupr and
   .wslwr set; ladrj: the share of its letter adjustment, so measured
   (the adjacent lines' penalties compare them) *)
PROCEDURE PenaltyRf(k, s: INTEGER; h1, h2, h3, h4, h5: BOOLEAN;
  la: LetAdj; spaces, chars, rhang: INTEGER;
  VAR rj, ladrj: LONGREAL): LONGREAL;
VAR t, arrj, p1, p2, p3, p4, adunits, adratio, ladpenalty: LONGREAL;
  charlen, ladratio, ladunits, larrj, u, z, p: LONGREAL;
  adjustednel, i, curvepwr: INTEGER;
  adjusting: BOOLEAN;

  (* C's int division of the letter calc 4's spaces' share, chars
     never 0 here (each word has a character) *)
  PROCEDURE Share(sp: INTEGER): INTEGER;
  BEGIN
    IF chars = 0 THEN RETURN 0 END;
    RETURN CDivAbs(spaces * sp, chars)
  END Share;

BEGIN
  adjusting := (E.env.ad # 0) & (E.env.admod = 0);
  adjustednel := E.env.nel + rhang;
  adunits := adjustednel - k;
  ladrj := 0; ladpenalty := 0;
  IF adjusting THEN
    IF s <= 0 THEN
      rj := InfPenalty; ladrj := InfPenalty; RETURN InfPenalty
    END;
    adratio := adunits / s;
    IF adratio > 0 THEN arrj := adratio / (E.env.wsupr - 1.0)
    ELSIF adratio < 0 THEN arrj := adratio / (1.0 - E.env.wslwr)
    ELSE arrj := 0
    END
  ELSE
    adratio := adunits / adjustednel;
    arrj := adratio / (1.0 - E.env.wslwr)
  END;
  t := ABS(arrj);
  IF (E.env.letsps # 0) & (E.env.letpen >= 1) & (E.env.letcalc > 0)
      & (s > 0) & adjusting & (adunits # 0) THEN
    charlen := k - s; ladunits := 0;
    IF (adratio > 0) & (la.shmax + la.spmax > 0) THEN
      u := la.shmax + la.spmax;
      CASE E.env.letcalc OF
      | 2, 4:
        IF E.env.letthreshupr > 1.0 THEN
          z := (E.env.letthreshupr - 1.0) * s;
          IF adunits > z THEN ladunits := adunits - z END
        ELSE ladunits := adunits
        END;
        IF E.env.letcalc = 4 THEN
          ladunits := ladunits * (u / (u + Share(la.spmax)
            + CDivAbs(s * E.env.lshmax, LaFact)))
        END
      | 1:
        IF adratio > E.env.wsupr - 0.01D0 - 1.0 THEN
          z := (E.env.wsupr - 0.01D0 - 1.0) * s;
          IF adunits > z THEN ladunits := adunits - z END
        END
      | 3:
        IF arrj >= 1.0 THEN ladunits := u
        ELSIF 1.0 + adratio > E.env.letthreshupr THEN
          z := (1.0 + adratio - E.env.letthreshupr)
            / (E.env.wsupr - E.env.letthreshupr);
          ladunits := z * u
        END
      ELSE
      END;
      IF ladunits # 0 THEN
        IF E.env.letstren > 0 THEN ladunits := ladunits * E.env.letstren
        ELSE ladunits := ladunits * charlen / k
        END;
        IF ladunits > u THEN ladunits := u END;
        IF ladunits > adunits THEN ladunits := adunits END;
        ladunits := Trunc(ladunits);
        IF ladunits < 0 THEN ladunits := 0 END;
        IF (E.env.letpen > 1) & (E.env.letpenupr > 0) THEN
          ladrj := ladunits / charlen / E.env.letpenupr;
          ladpenalty := ladrj * ladrj * E.env.letpen / 100.0
        ELSE ladrj := 0; ladpenalty := 0
        END
      END;
      ladratio := (adunits - ladunits) / s;
      larrj := ladratio / (E.env.wsupr - 1.0)
    ELSIF (adratio < 0) & (la.shmin + la.spmin > 0) THEN
      u := -(la.shmin + la.spmin);
      CASE E.env.letcalc OF
      | 2, 4:
        IF E.env.letthreshlwr < 1.0 THEN
          z := (E.env.letthreshlwr - 1.0) * s;
          IF adunits < z THEN ladunits := adunits - z END
        ELSE ladunits := adunits
        END;
        IF E.env.letcalc = 4 THEN
          ladunits := ladunits * (u / (u - Share(la.spmin)
            - CDivAbs(s * E.env.lshmin, LaFact)))
        END
      | 1:
        z := E.env.wslwr + 0.01D0 - 1.0;
        IF adratio < z THEN
          z := z * s;
          IF adunits < z THEN ladunits := adunits - z END
        END
      | 3:
        IF arrj <= -1.0 THEN ladunits := u
        ELSIF 1.0 + adratio < E.env.letthreshlwr THEN
          z := 1.0 + adratio - E.env.letthreshlwr;
          z := z / (E.env.wslwr - E.env.letthreshlwr);
          ladunits := z * u
        END
      ELSE
      END;
      IF ladunits # 0 THEN
        IF E.env.letstren > 0 THEN ladunits := ladunits * E.env.letstren
        ELSE ladunits := ladunits * charlen / k
        END;
        IF ladunits < u THEN ladunits := u END;
        IF ladunits < adunits THEN ladunits := adunits END;
        ladunits := Trunc(ladunits);
        IF ladunits > 0 THEN ladunits := 0 END;
        IF (E.env.letpen > 1) & (E.env.letpenlwr > 0) THEN
          ladrj := ladunits / charlen / E.env.letpenlwr;
          ladpenalty := ABS(ladrj * ladrj * E.env.letpen / 100.0);
          IF ladrj > 0 THEN ladrj := -ladrj END
        ELSE ladrj := 0; ladpenalty := 0
        END
      END;
      ladratio := (adunits - ladunits) / s;
      larrj := ladratio / (1.0 - E.env.wslwr)
    ELSE
      ladratio := adratio; larrj := arrj
    END;
    adratio := ladratio; arrj := larrj;
    t := ABS(arrj)
  END;
  (* the hyphens' penalties: hypp's are kept as the input * PENALSCALE
     (/ 50), so made back to the input / 100; under .wscalc 1, the C's
     way, back to / 50 again (but p4). h3 comes before h4 *)
  p1 := 0; p2 := 0; p3 := 0; p4 := 0;
  IF h1 & (E.env.hypp # 0) THEN p1 := E.env.hypp / PenalScale / 100.0
  ELSIF h5 & (E.env.exhyp # 0) THEN p1 := E.env.exhyp
  END;
  IF h2 & (E.env.hypp2 # 0) THEN p2 := E.env.hypp2 / PenalScale / 100.0 END;
  IF h3 & (E.env.hypp3 # 0) THEN p3 := E.env.hypp3 / PenalScale / 100.0
  ELSIF h4 & (E.env.hypp4 # 0) THEN p4 := E.env.hypp4 / PenalScale / 100.0
  END;
  IF E.env.wscalc <= 1 THEN
    (* the C's curve, with the letter adjustment and the rest *)
    t := t + (p1 + p2 + p3) * 100.0 * PenalScale;
    t := t * t * t + p4
  ELSIF (E.env.wscalc <= 9) OR (E.env.wscalc >= 20) THEN
    (* t to a power, 2 to 9; with two digits, the first for lines
       within the limits, the second for those beyond *)
    IF E.env.wscalc <= 9 THEN curvepwr := E.env.wscalc
    ELSE
      IF t <= 1.0 THEN curvepwr := E.env.wscalc DIV 10
      ELSE curvepwr := E.env.wscalc MOD 10
      END;
      IF curvepwr < 2 THEN curvepwr := 2 END
    END;
    p := t;
    FOR i := 2 TO curvepwr DO p := p * t END;
    t := p + p1 + p2 + p3 + p4
  ELSIF E.env.wscalc = 10 THEN
    (* TeX82's, in doubles *)
    t := E.env.linepenalty + t * t * t;
    t := t * t;
    t := t + p1 * p1 + p2 + p3 + p4
  ELSIF E.env.wscalc = 11 THEN
    (* Knuth and Plass's paper's *)
    t := E.env.linepenalty + t * t * t + p1;
    t := t * t;
    t := t + p2 + p3 + p4
  ELSIF E.env.wscalc = 12 THEN
    (* TeX's, without the line penalty *)
    t := 0.10D0 + t * t * t;
    t := t * t - 0.01D0;
    t := t + p1 + p2 + p3 + p4
  ELSE
    (* 13 to 19: a square *)
    t := t * t + p1 + p2 + p3 + p4
  END;
  t := t + ladpenalty;
  IF E.env.wsmin > 0 THEN
    IF adjusting THEN
      IF 1.0 + adratio < E.env.wsmin THEN t := t + MaxPenalty END
    ELSIF 1.0 - adratio < E.env.wsmin THEN t := t + MaxPenalty
    END
  END;
  rj := arrj;
  RETURN t
END PenaltyRf;

(* the class of a line stretched or shrunk by rj (penalty_rf's), for
   .adjpenalty: how many of .adjthreshold's steps (or, with .adjpenalty's
   upper threshold, of the steps the two thresholds make), -10 to 10.
   The C converts the quotient to an int before it is limited, which
   overflows for a line of one word (rj INFPENALTY) once a step is
   under 1e9 / 2^31: undefined, INT_MIN on x86 (so -10), INT_MAX on
   arm64. Limited first here, so 10 *)
PROCEDURE AdjClass(rj: LONGREAL): INTEGER;
VAR x: LONGREAL;
BEGIN
  IF (E.env.adjthreshupr > 1.0) & (E.env.adjthreshold < 1.0) THEN
    IF rj >= 0 THEN
      x := rj / ((E.env.adjthreshupr - 1.0) / (E.env.wsupr - 1.0))
    ELSE
      x := rj / ((1.0 - E.env.adjthreshold) / (1.0 - E.env.wslwr))
    END
  ELSE
    x := rj / E.env.adjthreshold
  END;
  IF x >= 10 THEN RETURN 10
  ELSIF x <= -10 THEN RETURN -10
  ELSIF x # x THEN RETURN 0  (* a NaN: INT_MIN on x86, 0 on arm64 *)
  END;
  RETURN Trunc(x)
END AdjClass;

(* parcomp's penalties for adjacent lines, added to t: .adjpenalty's,
   for a line set much looser or tighter than the one before (prevrj,
   of a line before it if prevbrcnt > 0), and .adjletpen's, for one
   whose letters are spaced out after one whose letters were shrunk,
   or so the other way *)
PROCEDURE AdjPenalties(VAR t: LONGREAL; rjay, lrj, prevrj, prevlrj: LONGREAL;
  prevbrcnt: INTEGER; last: BOOLEAN);
VAR cfc, pfc, afc: INTEGER; x, y: LONGREAL; tex: BOOLEAN;
BEGIN
  tex := (E.env.wscalc = 10) OR (E.env.wscalc = 11);
  IF (E.env.adjpenalty # 0) & (E.env.adjthreshold > 0) THEN
    cfc := AdjClass(rjay);
    IF (cfc # 0) OR last OR tex THEN
      IF prevbrcnt = 0 THEN prevrj := 0 END;
      pfc := AdjClass(prevrj);
      afc := ABS(cfc - pfc);
      IF tex THEN
        IF afc > 1 THEN t := t + E.env.adjpenalty END
      ELSIF afc > 1 THEN t := t + E.env.adjpenalty * (afc - 1)
      ELSIF (prevbrcnt = 0) & (afc = 1) THEN
        t := t + E.env.adjpenalty / 2.0
      END
    END
  END;
  IF (E.env.letpen > 1) & (E.env.adjlapenalty > 0)
      & (E.env.adjlathreshold > 0) & (prevbrcnt > 0)
      & ((lrj > 0) & (prevlrj < 0) OR (lrj < 0) & (prevlrj > 0)) THEN
    (* each to the sixth: 10^6 is MAXPENALTY *)
    x := lrj / E.env.adjlathreshold; x := x * x * x; x := x * x;
    y := prevlrj / E.env.adjlathreshold; y := y * y * y; y := y * y;
    t := t + E.env.adjlapenalty * (x + y) / 2.0
  END
END AdjPenalties;

(* the default characters .elpchar's penalty follows *)
PROCEDURE ElpDefault(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c = ORD(".")) OR (c = ORD(",")) OR (c = ORD(";"))
    OR (c = ORD(":")) OR (c = ORD("!")) OR (c = ORD("?"))
    OR (c = ORD("'")) OR (c = ORD('"')) OR (c = ORD(")"))
    OR (c = ORD("]")) OR (c = ORD("}"))
END ElpDefault;

(* parcomp under NROFF: the terminal's, with no letter adjustment,
   .wscalc, .elppen, .linepenalty, .overrunpenalty, .looseness or
   hanging punctuation, and an explicit hyphen not counted as a
   hyphenation; else as Parcomp, below *)
PROCEDURE ParcompN(start: INTEGER);
VAR cost: Reals; hypc, brcnt, prevbreak: Ints;
  t: LONGREAL; i, j, k, m, h, v, s, last, z: INTEGER; opt: Ints;
BEGIN
  NEW(cost, E.env.pgsize + 1); NEW(hypc, E.env.pgsize + 1);
  NEW(brcnt, E.env.pgsize + 1); NEW(prevbreak, E.env.pgsize);
  FOR i := 0 TO E.env.pgsize DO hypc[i] := 0; brcnt[i] := 0 END;
  FOR i := 0 TO E.env.pgsize - 1 DO prevbreak[i] := 0 END;
  last := E.env.pgwords - 1;
  (* the C's cost[i] is cost[i + 1] here, and so for hypc and brcnt *)
  FOR i := -1 TO start - 1 DO cost[i + 1] := 0 END;
  FOR i := start TO last DO cost[i + 1] := Huge END;
  FOR i := start TO last DO
    IF E.env.pshapes # 0 THEN
      j := brcnt[i];
      IF j >= E.env.pshapes THEN j := E.env.pshapes - 1 END;
      E.env.nel := E.env.pgll[j] - E.env.pgin[j]
    ELSIF E.env.un # E.env.in THEN
      E.env.nel := E.env.ll;
      IF i > start THEN DEC(E.env.nel, E.env.in)
      ELSE DEC(E.env.nel, E.env.un)
      END
    END;
    k := E.env.pgwordw[i] + Int(E.env.pglgsw[i]);
    m := E.env.pglsphc[i] + Int(E.env.pglgsh[i]);
    s := 0;
    j := i;
    LOOP
      IF j > last THEN EXIT END;
      IF j > i THEN
        INC(k, E.env.pgspacw[j] + E.env.pgwordw[j]);
        INC(m, E.env.pgadspc[j] + E.env.pglsphc[j]);
        INC(s, E.env.pgspacw[j])
      END;
      v := k + E.env.pghyphw[j] + Int(E.env.pglgew[j]);
      IF v - m - Int(E.env.pglgeh[j]) <= E.env.nel THEN
        IF (E.env.spread = 0) & (j = last) & (E.env.pgpenal[j] = 0) THEN
          t := 0
        ELSE
          t := Penalty(v, s, E.env.pghyphw[j] # 0,
            (E.env.pghyphw[j] # 0) & (hypc[i] # 0),
            (E.env.pghyphw[j] # 0) & (j >= E.env.pglastw))
        END;
        t := D(D(t + E.env.pgpenal[j]) + cost[i]);
        IF t <= cost[j + 1] THEN
          IF E.env.pghyphw[j] # 0 THEN h := hypc[i] + 1 ELSE h := 0 END;
          (* as the C says, not quite right, but good enough *)
          IF (E.env.hlm < 0) OR (h <= E.env.hlm) THEN
            hypc[j + 1] := h;
            cost[j + 1] := t;
            prevbreak[j] := i;
            brcnt[j + 1] := 1 + brcnt[i]
          END
        END
      ELSE
        IF j = i THEN
          cost[j + 1] := D(1 + cost[i]);
          prevbreak[j] := i;
          brcnt[j + 1] := 1 + brcnt[i]
        END;
        EXIT
      END;
      INC(j)
    END
  END;
  (* the breaks, from the last back, then moved to pglnout + 1 on *)
  E.env.pglines := 0;
  opt := E.env.pgopt;
  FOR z := E.env.pglnout TO E.env.pgsize - 1 DO opt[z] := 0 END;
  i := last; j := last;
  REPEAT
    INC(E.env.pglines);
    j := prevbreak[j];
    opt[i] := j; DEC(i); DEC(j)
  UNTIL (j < start) OR (i < E.env.pglnout);
  FOR z := 0 TO E.env.pglines - 1 DO
    IF i + 2 + z < E.env.pgsize THEN
      opt[E.env.pglnout + 1 + z] := opt[i + 2 + z]
    ELSE opt[E.env.pglnout + 1 + z] := 0
    END
  END;
  opt[E.env.pglnout] := start
END ParcompN;

(* parcomp: the paragraph's breaks from its piece start on, the ones
   of least cost, into pgopt from pglnout on, and pglines *)
PROCEDURE Parcomp(start: INTEGER);
VAR cost: Reals; hypc, brcnt, prevbreak: Ints;
  lscost: Reals; lsprevbreak, lsbrcnt: Ints;
  t, x, ratio: LONGREAL;
  i, j, k, m, h, v, s, lsx, lsxmax, rhangunits, last, z, em: INTEGER;
  c, hc: Tchar; cb: INTEGER; found: BOOLEAN;
  curlooseness, newprevbreak, optlinecount, lsdiff: INTEGER;
  bestcost: LONGREAL;
  opt: Ints;
  rjay, lrj: LONGREAL; rjays, lrjays: Reals;
  wordla: LetAdjs; wordlength: Ints;
  linela, dla: LetAdj; linenchars, linespaces, dlinechars: INTEGER;
BEGIN
  IF Dev.dev.terminal THEN ParcompN(start); RETURN END;
  NEW(cost, E.env.pgsize + 1); NEW(hypc, E.env.pgsize + 1);
  NEW(brcnt, E.env.pgsize + 1); NEW(prevbreak, E.env.pgsize);
  (* the C's are malloc'd, and a line too long for its measure (j = i,
     below) gets a count of breaks with no rjays: read after, it was
     whatever the heap held; here 0, as for a first line *)
  NEW(rjays, E.env.pgsize + 1); NEW(lrjays, E.env.pgsize + 1);
  NEW(wordla, E.env.pgwords + 1); NEW(wordlength, E.env.pgwords + 1);
  FOR i := 0 TO E.env.pgsize DO
    hypc[i] := 0; brcnt[i] := 0; rjays[i] := 0; lrjays[i] := 0
  END;
  FOR i := 0 TO E.env.pgsize - 1 DO prevbreak[i] := 0 END;
  lsx := 0; lsxmax := LsxMax;
  IF E.env.looseness # 0 THEN
    NEW(lscost, LsxMax + 1); NEW(lsprevbreak, LsxMax + 1);
    NEW(lsbrcnt, LsxMax + 1)
  END;
  last := E.env.pgwords - 1;
  (* each piece's room for letter adjustment, and its characters *)
  FOR i := start TO last DO
    wordla[i].shmin := 0; wordla[i].shmax := 0;
    wordla[i].spmin := 0; wordla[i].spmax := 0;
    wordlength[i] := 0;
    FOR z := E.env.pgwordp[i] TO E.env.pgwordp[i + 1] - 1 DO
      AddLetAdj(E.env.para[z], wordla[i]); INC(wordlength[i])
    END
  END;
  (* the C's cost[i] is cost[i + 1] here, and so for hypc, brcnt,
     rjays and lrjays *)
  FOR i := -1 TO start - 1 DO cost[i + 1] := 0 END;
  FOR i := start TO last DO cost[i + 1] := Huge END;
  FOR i := start TO last DO
    IF E.env.pshapes # 0 THEN
      j := brcnt[i];
      IF j >= E.env.pshapes THEN j := E.env.pshapes - 1 END;
      E.env.nel := E.env.pgll[j] - E.env.pgin[j]
    ELSIF E.env.un # E.env.in THEN
      E.env.nel := E.env.ll;
      IF i > start THEN DEC(E.env.nel, E.env.in)
      ELSE DEC(E.env.nel, E.env.un)
      END
    END;
    k := E.env.pgwordw[i] + Int(E.env.pglgsw[i]);
    m := E.env.pglsphc[i] + Int(E.env.pglgsh[i]);
    s := 0;
    linela := wordla[i]; linenchars := wordlength[i]; linespaces := 0;
    IF E.env.pglgsc[i] # 0 THEN
      (* a ligature split at the piece's start: its part here *)
      SubLetAdj(E.env.para[E.env.pgwordp[i]], linela);
      AddLetAdj(E.env.pglgsc[i], linela)
    END;
    j := i;
    LOOP
      IF j > last THEN EXIT END;
      rhangunits := 0;
      IF j > i THEN
        INC(k, E.env.pgspacw[j] + E.env.pgwordw[j]);
        INC(m, E.env.pgadspc[j] + E.env.pglsphc[j]);
        INC(s, E.env.pgspacw[j]);
        INC(linela.shmin, wordla[j].shmin);
        INC(linela.shmax, wordla[j].shmax);
        INC(linela.spmin, wordla[j].spmin);
        INC(linela.spmax, wordla[j].spmax);
        INC(linenchars, wordlength[j]);
        IF E.env.pgspacw[j] # 0 THEN INC(linespaces) END;
        IF E.env.rhanglevel > 0 THEN
          c := E.env.para[E.env.pgwordp[j + 1] - 1];
          IF E.env.pghyphw[j] # 0 THEN
            IF E.env.shc # 0 THEN hc := E.env.shc ELSE hc := FT.cHyphen END;
            c := L.Or(L.Sfmask(c), hc)
          END;
          rhangunits := Getrhang(c)
        END
      END;
      v := k + E.env.pghyphw[j] + Int(E.env.pglgew[j]);
      IF v - m - Int(E.env.pglgeh[j]) <= E.env.nel + rhangunits THEN
        rjay := 0; lrj := 0;
        IF E.env.lastlinestretch # 0 THEN em := N.em() DIV 2
        ELSE em := 0
        END;
        IF E.env.wscalc = 0 THEN
          IF (E.env.spread = 0) & (j = last) & (E.env.pgpenal[j] = 0) THEN
            t := 0
          ELSE
            t := Penalty(v, s, E.env.pghyphw[j] # 0,
              (E.env.pghyphw[j] # 0) & (hypc[i] # 0),
              (E.env.pghyphw[j] # 0) & (j >= E.env.pglastw))
          END
        ELSIF (E.env.spread = 0) & (j = last) & (E.env.pgpenal[j] = 0)
            & (v < E.env.nel - em) THEN
          (* a last line short enough costs only .hypp's fourth *)
          t := hypc[i] * E.env.hypp4 / PenalScale / 100.0
        ELSE
          (* what the line's end adds to its room: a ligature split
             there, a hyphen, or the last letter's spacing taken away *)
          dla.shmin := 0; dla.shmax := 0; dla.spmin := 0; dla.spmax := 0;
          dlinechars := 0;
          IF E.env.pglgew[j] # 0 THEN
            INC(dlinechars); AddLetAdj(E.env.pglgec[j], dla)
          END;
          IF E.env.pghyphw[j] # 0 THEN
            INC(dlinechars); AddLetShpRaw(E.env.pghyphw[j], dla)
          ELSE
            SubLetSpc(E.env.para[E.env.pgwordp[j + 1] - 1], dla)
          END;
          INC(dla.shmin, linela.shmin); INC(dla.shmax, linela.shmax);
          INC(dla.spmin, linela.spmin); INC(dla.spmax, linela.spmax);
          IF E.env.rhanglevel > 1 THEN z := rhangunits ELSE z := 0 END;
          t := PenaltyRf(v, s, E.env.pghyphw[j] # 0,
            (E.env.pghyphw[j] # 0) & (hypc[i] # 0),
            (E.env.pghyphw[j] # 0) & (j >= E.env.pglastw),
            (j = last) & (hypc[i] # 0), IsExhyp(j),
            dla, linespaces, linenchars + dlinechars, z, rjay, lrj)
        END;
        t := t + E.env.pgpenal[j];
        t := t + cost[i];
        IF E.env.wscalc # 0 THEN
          AdjPenalties(t, rjay, lrj, rjays[i], lrjays[i], brcnt[i],
            j = last)
        END;
        IF (E.env.elppen # 0) & (j < last) THEN
          cb := C.Cbits(E.env.para[E.env.pgwordp[j + 1] - 1]);
          IF E.env.elpch[0] # 0 THEN
            IF E.env.elpch[0] # C.Imp THEN
              z := 0; found := FALSE;
              WHILE ~found & (z < E.NSENT) & (E.env.elpch[z] # 0) DO
                found := cb = E.env.elpch[z]; INC(z)
              END;
              IF found THEN t := t + E.env.elppen END
            END
          ELSIF ElpDefault(cb) THEN t := t + E.env.elppen
          END
        END;
        (* the line's penalty for every line, but under .wscalc 10
           and 11 (TeX's) only for a last line not adjusted *)
        IF (E.env.wscalc # 10) & (E.env.wscalc # 11) THEN
          t := t + E.env.linepenalty
        ELSE
          IF (j = last) & (E.env.spread = 0) & (v < E.env.nel - em) THEN
            t := t + E.env.linepenalty * E.env.linepenalty
          END
        END;
        (* a last line too short *)
        IF (j = last) & (E.env.overrunpenalty > 0) THEN
          IF v < E.env.overrunmin THEN t := t + MaxPenalty
          ELSE
            ratio := v / E.env.nel;
            IF ratio < E.env.overrunthreshold THEN
              x := ratio / E.env.overrunthreshold;
              IF x < 0.001D0 THEN x := 0.001D0 END;
              t := t + E.env.overrunpenalty / x
            END
          END
        END;
        (* the nodes .looseness picks from *)
        IF (E.env.looseness # 0) & (j = last) & (lsxmax > 0) THEN
          IF lsx < lsxmax THEN
            INC(lsx);
            lscost[lsx] := t;
            lsprevbreak[lsx] := i;
            lsbrcnt[lsx] := 1 + brcnt[i]
          ELSE
            Msg.Begin;
            RoffDiag.String("maximum looseness nodes exceeded, using first ");
            RoffDiag.Int(lsx);
            Msg.End;
            lsxmax := -1
          END
        END;
        IF t <= cost[j + 1] THEN
          IF (E.env.pghyphw[j] # 0) OR IsExhyp(j) THEN h := hypc[i] + 1
          ELSE h := 0
          END;
          (* as the C says, not quite right: an earlier hyphen might
             be the one to leave out; but good enough *)
          IF (E.env.hlm < 0) OR (h <= E.env.hlm) THEN
            hypc[j + 1] := h;
            cost[j + 1] := t;
            prevbreak[j] := i;
            brcnt[j + 1] := 1 + brcnt[i];
            rjays[j + 1] := rjay;
            lrjays[j + 1] := lrj
          END
        END
      ELSE
        IF j = i THEN
          cost[j + 1] := 1 + cost[i];
          prevbreak[j] := i;
          brcnt[j + 1] := 1 + brcnt[i]
        END;
        EXIT
      END;
      INC(j)
    END
  END;
  IF E.env.looseness # 0 THEN
    curlooseness := 0; newprevbreak := -1;
    optlinecount := brcnt[last + 1];
    bestcost := Huge;
    FOR z := 1 TO lsx DO
      lsdiff := lsbrcnt[z] - optlinecount;
      IF (lsdiff = curlooseness) & (lscost[z] < bestcost)
          OR (E.env.looseness <= lsdiff) & (lsdiff < curlooseness)
          OR (E.env.looseness >= lsdiff) & (lsdiff > curlooseness) THEN
        newprevbreak := lsprevbreak[z];
        bestcost := lscost[z];
        curlooseness := lsdiff
      END
    END;
    IF newprevbreak >= 0 THEN prevbreak[last] := newprevbreak END;
    E.env.looseness := 0
  END;
  (* the breaks, from the last back, then moved to pglnout + 1 on *)
  E.env.pglines := 0;
  opt := E.env.pgopt;
  FOR z := E.env.pglnout TO E.env.pgsize - 1 DO opt[z] := 0 END;
  i := last; j := last;
  REPEAT
    INC(E.env.pglines);
    j := prevbreak[j];
    opt[i] := j; DEC(i); DEC(j)
  UNTIL (j < start) OR (i < E.env.pglnout);
  FOR z := 0 TO E.env.pglines - 1 DO
    IF i + 2 + z < E.env.pgsize THEN
      opt[E.env.pglnout + 1 + z] := opt[i + 2 + z]
    ELSE opt[E.env.pglnout + 1 + z] := 0
    END
  END;
  opt[E.env.pglnout] := start
END Parcomp;

(* pbreak: a line of the paragraph output, spread if sprd, and the
   traps it sprang read, in a main loop of their own, down to s, the
   paragraph's frame. lastf: the paragraph's last line. Abandoned
   after, troff exits or another paragraph's frame was come down to:
   the paragraph is left. *)
PROCEDURE Pbreak(sprd, lastf: BOOLEAN; s: I.Frame);
VAR j: INTEGER;
BEGIN
  IF sprd THEN
    E.env.adflg := ORD(SYSTEM.VAL(SET, E.env.adflg) + {0, 2})
  END;
  IF E.env.pshapes # 0 THEN
    j := E.env.pglnout;
    IF j >= E.env.pshapes THEN j := E.env.pshapes - 1 END;
    E.env.un := E.env.pgin[j]
  END;
  I.nlflg := TRUE;
  L.Tbreak;
  INC(E.env.pglnout);
  IF L.trap & ~I.abandoned THEN
    I.nlflg := TRUE;
    (* done's paragraph (DoneBegin): its last page's traps *)
    IF donep & lastf THEN I.donef := -1 END;
    T.RunIn(s)
  END
END Pbreak;

(* the line's hyphen, after its last piece's characters (and a
   ligature's first letters), as parpr stores it *)
PROCEDURE StoreHyphen(i: INTEGER; hc: Tchar; VAR lgs: Tchar);
VAR e, c: Tchar; w: INTEGER;
BEGIN
  e := E.env.pglgec[i - 1];
  IF e # 0 THEN
    w := Dev.dev.Width(e);
    L.Storelsh(e, W.rawwidth);
    INC(w, Dev.dev.KernAdjust(E.env.para[E.env.pgwordp[i] - 1], e));
    L.Storeline(e, w);
    IF E.env.letsps # 0 THEN L.Storelsp(e, FALSE) END;
    lgs := E.env.pglgsc[i]
  ELSE
    e := E.env.para[E.env.pgwordp[i] - 1]
  END;
  c := L.Or(L.Sfmask(e), hc);
  w := Dev.dev.Width(c);
  L.Storelsh(c, W.rawwidth);
  INC(w, Dev.dev.KernAdjust(e, c));
  L.Storeline(c, w);
  IF E.env.letsps # 0 THEN L.Storelsp(c, FALSE) END
END StoreHyphen;

(* parpr: the paragraph's lines set and output, the breaks found again
   wherever the indent or the line length changes *)
PROCEDURE Parpr(s: I.Frame);
VAR i, j, k, nw, w, stretches, spread0, savll, savin, savcd, lastin,
  lastll, curin, curll, em, wc: INTEGER;
  c, lastc, lgs, hc: Tchar; cd: R.Reg;
BEGIN
  spread0 := E.env.spread;
  savll := E.env.ll; savin := E.env.in;
  curin := 0; lastin := 0; curll := -1; lastll := 0;
  cd := R.Get(R.CD);
  savcd := cd.val;
  IF E.env.shc # 0 THEN hc := E.env.shc ELSE hc := FT.cHyphen END;
  k := 0; nw := 0;
  i := 0;
  WHILE i < E.env.pgwords DO
    lgs := 0;
    cd.val := E.env.pglno[i];
    IF (i = 0) OR ODD(E.env.pgflags[i] DIV E.PgNewIn) THEN lastin := E.env.pgwdin[i] END;
    IF (i = 0) OR ODD(E.env.pgflags[i] DIV E.PgNewLl) THEN
      lastll := E.env.pgwdll[i]
    END;
    IF (k = 0) OR (E.env.pgopt[k] = i) THEN
      INC(k);
      IF k > 1 THEN
        IF E.env.pghyphw[i - 1] # 0 THEN StoreHyphen(i, hc, lgs) END;
        Pbreak(TRUE, FALSE, s);
        IF I.abandoned THEN RETURN END
      END;
      IF E.env.pshapes # 0 THEN
        IF k = 1 THEN Parcomp(0) END;
        j := k - 1;
        IF j >= E.env.pshapes THEN j := E.env.pshapes - 1 END;
        E.env.ll := E.env.pgll[j];
        E.env.un := E.env.pgin[j];
        E.env.nel := E.env.ll - E.env.un
      ELSIF (k > 1) & ((E.env.in # curin) OR (E.env.ll # curll)) THEN
        savin := E.env.in; curin := savin; lastin := savin;
        savll := E.env.ll; curll := savll; lastll := savll;
        E.env.un := E.env.in;
        E.env.nel := E.env.ll - E.env.un;
        Parcomp(i)
      ELSIF (lastin # curin) OR (lastll # curll) THEN
        savin := lastin; E.env.in := lastin; curin := lastin;
        savll := lastll; E.env.ll := lastll; curll := lastll;
        IF k > 1 THEN E.env.un := E.env.in END;
        E.env.nel := E.env.ll - E.env.un;
        Parcomp(i)
      END;
      E.env.nel := E.env.ll - E.env.un;
      nw := 1; E.env.nwd := 1;
      L.Leftend(E.env.para[E.env.pgwordp[i]],
        (E.env.admod # 1) & (E.env.admod # 2), TRUE)
    ELSE
      FOR j := E.env.pgspacp[i] TO E.env.pgspacp[i + 1] - 1 DO
        c := E.env.parsp[j];
        W.minflg := (E.env.minspsz # 0) & (E.env.ad # 0)
          & (E.env.admod = 0);
        w := Dev.dev.Width(c);
        INC(E.env.adspc, W.minspc);
        IF (j = E.env.pgspacp[i]) & (i > 0) THEN
          INC(w, Dev.dev.KernAdjust(E.env.para[E.env.pgwordp[i] - 1], c))
        END;
        IF j = E.env.pgspacp[i + 1] - 1 THEN
          INC(w, Dev.dev.KernAdjust(c, E.env.para[E.env.pgwordp[i]]))
        END;
        L.Storeline(c, w);
        E.env.spbits := L.Sfmask(c)
      END;
      IF E.env.pgspacp[i] # E.env.pgspacp[i + 1] THEN INC(E.env.nwd) END
    END;
    stretches := 0;
    lastc := 0;
    FOR j := E.env.pgwordp[i] TO E.env.pgwordp[i + 1] - 1 DO
      IF lgs # 0 THEN c := lgs ELSE c := E.env.para[j] END;
      lgs := 0;
      w := Dev.dev.Width(c);
      L.Storelsh(c, W.rawwidth);
      IF (j = E.env.pgwordp[i]) & (i > 0) & (nw > 1)
          & (E.env.pgspacp[i] = E.env.pgspacp[i + 1]) THEN
        INC(w, Dev.dev.KernAdjust(E.env.para[j - 1], c))
      END;
      IF j < E.env.pgwordp[i + 1] - 1 THEN
        INC(w, Dev.dev.KernAdjust(c, E.env.para[j + 1]))
      END;
      L.Storeline(c, w);
      IF (C.Cbits(c) = C.Stretch) & (C.Cbits(lastc) # C.Stretch) THEN
        INC(stretches)
      END;
      lastc := c;
      IF E.env.letsps # 0 THEN L.Storelsp(c, FALSE) END
    END;
    INC(E.env.nwd, stretches);
    INC(nw);
    INC(i)
  END;
  (* nroff's parpr has no .lastlinestretch *)
  IF (E.env.lastlinestretch # 0) & ~Dev.dev.terminal THEN em := N.em() DIV 2
  ELSE em := 0
  END;
  Pbreak((E.env.nel - E.env.adspc < em) & (E.env.nwd > 1)
    OR (spread0 # 0), TRUE, s);
  IF I.abandoned THEN RETURN END;
  wc := E.env.pgwords;
  IF ODD(E.env.pgflags[wc] DIV E.PgNewIn) THEN savin := E.env.pgwdin[wc] END;
  IF ODD(E.env.pgflags[wc] DIV E.PgNewLl) THEN savll := E.env.pgwdll[wc] END;
  E.env.pgwords := 0; E.env.pgchars := 0; E.env.pgspacs := 0;
  E.env.pglines := 0; E.env.pgne := 0; E.env.pglastw := 0;
  E.env.ll := savll;
  E.env.in := savin; E.env.un := savin;
  cd.val := savcd
END Parpr;

(* parfmt: the paragraph set and output, and what is left of .pshape's
   shape kept for the next one, if it was broken by .brp *)
PROCEDURE Parfmt;
VAR nlflg: BOOLEAN; spread0, j, n: INTEGER; s: I.Frame;
BEGIN
  nlflg := I.nlflg;
  spread0 := E.env.spread;
  IF E.env.pgchars = 0 THEN RETURN END;
  E.SetNel;
  E.env.pglnout := 0;
  s := I.frame;
  I.PushParagraph;
  Parpr(I.frame);
  (* abandoned, troff exits, or another paragraph's frame was come
     down to: the C longjmp'd past *)
  IF I.abandoned THEN RETURN END;
  WHILE I.frame # s DO I.ch := I.Popi() END;
  I.nlflg := nlflg;
  n := E.env.pglnout;
  IF (spread0 = 1) & (E.env.pshapes > n) THEN
    FOR j := 0 TO E.env.pshapes - n - 1 DO
      E.env.pgin[j] := E.env.pgin[j + n];
      E.env.pgll[j] := E.env.pgll[j + n]
    END;
    DEC(E.env.pshapes, n)
  ELSE
    E.env.pshapes := 0
  END
END Parfmt;

(* done's: a paragraph not yet broken is set out *)
PROCEDURE DoneBegin;
BEGIN
  IF (E.env.pgchars # 0) & (E.env.pglines = 0) THEN
    donep := TRUE;
    L.Tbreak;
    donep := FALSE
  END
END DoneBegin;

PROCEDURE Init*;
BEGIN
  L.parword := Parword;
  L.parfmt := Parfmt;
  I.doneBegin := DoneBegin
END Init;

BEGIN
  donep := FALSE
END TroffPara.

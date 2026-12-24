MODULE TroffLig;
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
(* TroffLig: ligatures. From t6.c: getlg, strlg, caselg, addlig,
   dellig, setlig, getflig, caseflig and casefdeferlig; t10.c: ptinit's
   setlig of every position. CDDL, as they are.

   A font's ligatures are a tree for each first character (the C's
   lgtab[f][c], struct lgtab): a node's link is its first child, the
   ligatures one character longer, and its next the node's sibling; a
   node's to is the ligature's code, 0 where the sequence is only a
   step to a longer one, or -1 for .fdeferlig's, which is never made.
   The C's lgrevtab[f][to] is the other way: the characters a ligature
   stands for, which .asciify, .unformat, the hyphenation and a
   ligature broken at a hyphen read (TroffMacros' ligature hook, Rev).

   The C keeps both tables NCHARS long, grown by morechars; here they
   are grown to the code they are given, and a code past their end has
   no ligature, which is what the C's zeroed entries say.

   getch reads a ligature through TroffInput's ligature hook; mounting
   a font sets its ligatures through TroffFonts' setlig hook, as setfp
   and loadafm call setlig. *)

IMPORT SYSTEM, S := RoffStrings, C := TroffChars, I := TroffInput,
  Msg := TroffMsg, N := TroffNum, Ma := TroffMacros, F := TroffFonts,
  T := TroffMain, RoffDev, FT := TroffFontTab;

CONST
  NC = 1024;  (* the C's NC: from[]'s and pb[]'s room *)
  Nl = 0AH;

TYPE
  Tchar = C.Tchar;
  Node = POINTER TO NodeDesc;  (* struct lgtab *)
  NodeDesc = RECORD
    next, link: Node;
    from, to: INTEGER
  END;
  Nodes = POINTER TO ARRAY OF Node;  (* lgtab[f], by first character *)
  Revs = POINTER TO ARRAY OF Ma.Codes;  (* lgrevtab[f], by ligature *)
  NodeTable = POINTER TO ARRAY OF Nodes;
  RevTable = POINTER TO ARRAY OF Revs;

VAR
  lg*: INTEGER;  (* .lg's: 0 none, 2 at most three characters (lgn) *)
  lgtab: NodeTable;  (* by position *)
  lgrevtab: RevTable;

PROCEDURE Warn(s-: ARRAY OF CHAR);
BEGIN
  IF Msg.Warns(Msg.WarnFont) THEN Msg.Error(s) END
END Warn;

(* The tables made long enough for the position f *)
PROCEDURE GrowFonts(f: INTEGER);
VAR n, k: INTEGER; t: NodeTable; r: RevTable;
BEGIN
  IF f < LEN(lgtab^) THEN RETURN END;
  n := SHORT(LEN(lgtab^));
  WHILE n <= f DO n := n * 2 END;
  NEW(t, n); NEW(r, n);
  FOR k := 0 TO n - 1 DO t[k] := NIL; r[k] := NIL END;
  FOR k := 0 TO SHORT(LEN(lgtab^)) - 1 DO
    t[k] := lgtab[k]; r[k] := lgrevtab[k]
  END;
  lgtab := t; lgrevtab := r
END GrowFonts;

(* The tree of f's ligatures beginning with c: &lgtab[f][c] if lgtab[f]
   is there and its entry has been made, else NIL; made, if make *)
PROCEDURE Root(f, c: INTEGER; make: BOOLEAN): Node;
VAR t, u: Nodes; n, k: INTEGER;
BEGIN
  IF (f < 0) OR (c < 0) THEN RETURN NIL END;
  IF f >= LEN(lgtab^) THEN
    IF ~make THEN RETURN NIL END;
    GrowFonts(f)
  END;
  t := lgtab[f];
  IF (t = NIL) OR (c >= LEN(t^)) THEN
    IF ~make THEN RETURN NIL END;
    n := FT.nchars;
    WHILE n <= c DO n := n * 2 END;
    NEW(u, n);
    FOR k := 0 TO n - 1 DO u[k] := NIL END;
    IF t # NIL THEN
      FOR k := 0 TO SHORT(LEN(t^)) - 1 DO u[k] := t[k] END
    END;
    lgtab[f] := u; t := u
  END;
  IF (t[c] = NIL) & make THEN
    NEW(t[c]); t[c].next := NIL; t[c].link := NIL;
    t[c].from := 0; t[c].to := 0
  END;
  RETURN t[c]
END Root;

(* lgrevtab[f][m]: the characters the ligature m of f stands for, ended
   by a 0, or NIL *)
PROCEDURE Rev*(f, m: INTEGER): Ma.Codes;
VAR r: Revs;
BEGIN
  IF (f < 0) OR (f >= LEN(lgrevtab^)) OR (m < 0) THEN RETURN NIL END;
  r := lgrevtab[f];
  IF (r = NIL) OR (m >= LEN(r^)) THEN RETURN NIL END;
  RETURN r[m]
END Rev;

(* lgrevtab[f][m] := s *)
PROCEDURE SetRev(f, m: INTEGER; s: Ma.Codes);
VAR r, u: Revs; n, k: INTEGER;
BEGIN
  GrowFonts(f);
  r := lgrevtab[f];
  IF (r = NIL) OR (m >= LEN(r^)) THEN
    IF s = NIL THEN RETURN END;
    n := FT.nchars;
    WHILE n <= m DO n := n * 2 END;
    NEW(u, n);
    FOR k := 0 TO n - 1 DO u[k] := NIL END;
    IF r # NIL THEN
      FOR k := 0 TO SHORT(LEN(r^)) - 1 DO u[k] := r[k] END
    END;
    lgrevtab[f] := u; r := u
  END;
  r[m] := s
END SetRev;

(* i's size and font, with the ligature to *)
PROCEDURE Lig(i: Tchar; to: INTEGER): Tchar;
VAR t: Tchar;
BEGIN
  t := to;
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, C.SetSfbits(0, C.Sfbits(i)))
    + SYSTEM.VAL(SYSTEM.SET64, t) + {C.AutoLig})
END Lig;

(* getlg: i, or the ligature that begins with it and the characters
   read after it, those read past the ligature pushed back. A
   .fdeferlig ligature pushes back all it read, and gives i. *)
PROCEDURE Getlg*(i: Tchar): Tchar;
VAR j, k: Tchar; lp: Node; c, f, n, lgn, m: INTEGER;
  pb: ARRAY NC OF Tchar;
BEGIN
  f := C.Fbits(i); c := C.Cbits(i);
  lp := Root(f, c, FALSE);
  IF (lp = NIL) OR (lp.from # c) OR (lp.link = NIL) THEN RETURN i END;
  lp := lp.link;
  k := i; n := 1;
  IF lg = 2 THEN lgn := 2 ELSE lgn := 1000 END;
  LOOP
    j := I.Getch0();
    (* the C's bound is sizeof pb, in bytes: past pb's end (decision
       11); a chain is at most four long, so it is never reached *)
    IF n <= NC THEN pb[n - 1] := j END;
    c := C.Cbits(j);
    WHILE (lp # NIL) & (lp.from # c) DO lp := lp.next END;
    IF (lp = NIL) OR (lp.to = 0) THEN
      I.Unget(j);
      RETURN k
    END;
    IF lp.to = -1 THEN  (* .fdeferlig's *)
      IF n > NC - 1 THEN n := NC - 1 END;
      (* pushback stops at a 0 *)
      m := 0;
      WHILE (m < n) & (pb[m] # 0) DO INC(m) END;
      I.Pushback(pb, m);
      RETURN i
    END;
    k := Lig(i, lp.to);
    INC(n);  (* the characters k is made of *)
    (* .lg 2: two-character ligatures only, as the manual says and
       groff does. The C's test is n > lgn, which lets a third
       character (ffi) through (PLAN.md, Phase 7.7, chunk 3, #1b). *)
    IF (lp.link = NIL) OR (n >= lgn) THEN RETURN k END;
    lp := lp.link
  END
END Getlg;

(* strlg: the ligature of f for the n characters tp[at..], or 0; a
   single character is itself *)
PROCEDURE Strlg*(f: INTEGER; tp-: ARRAY OF INTEGER; at, n: INTEGER): INTEGER;
VAR lp: Node; k: INTEGER;
BEGIN
  IF n = 1 THEN RETURN tp[at] END;
  lp := Root(f, tp[at], FALSE);
  IF (lp = NIL) OR (lp.from # tp[at]) THEN RETURN 0 END;
  FOR k := 1 TO n - 1 DO
    lp := lp.link;
    IF lp = NIL THEN RETURN 0 END;
    WHILE (lp # NIL) & (lp.from # tp[at + k]) DO lp := lp.next END;
    IF (lp = NIL) OR (lp.to = 0) THEN RETURN 0 END
  END;
  IF lp.to > 0 THEN RETURN lp.to END;
  RETURN 0
END Strlg;

(* caselg: .lg N, 1 with none *)
PROCEDURE CaseLg;
BEGIN
  lg := 1;
  IF I.Skip(FALSE) THEN RETURN END;
  lg := N.Hatoi()
END CaseLg;

(* f's charlib character code, if to is it or from spells it, hidden
   (fitab 0) where the font has only the charlib's substitute, a code
   below 32: .flig is for expert fonts, whose ligatures replace it *)
PROCEDURE Hide(f, code, to: INTEGER; spells: BOOLEAN);
VAR p: F.Pos; x: INTEGER;
BEGIN
  p := F.pos[f];
  (* the C indexes fitab[f][code - 32] even if the device has no such
     character, code 0 (decision 11) *)
  IF ((to = code) OR spells) & (code >= 32) & (p.fitab # NIL)
      & (code - 32 < LEN(p.fitab^)) THEN
    x := p.fitab[code - 32];
    (* the C's codetab is unsigned: NOCODE, -1 here, is not below 32 *)
    IF (p.code # NIL) & (x >= 0) & (x < LEN(p.code^)) & (p.code[x] >= 0)
        & (p.code[x] < 32) THEN
      p.fitab[code - 32] := 0
    END
  END
END Hide;

(* addlig: the ligature to (-1: deferred) of f for the characters from,
   ended by a 0, of two to four *)
PROCEDURE AddLig(f: INTEGER; from-: ARRAY OF Tchar; to: INTEGER);
VAR i, j, n: INTEGER; lp, q: Node; s: Ma.Codes;

  PROCEDURE Cb(k: INTEGER): INTEGER;
  BEGIN
    RETURN C.Cbits(from[k])
  END Cb;

BEGIN
  IF (from[0] = 0) OR (from[1] = 0) THEN
    Warn("short ligature has no effect");
    RETURN
  END;
  i := Cb(0);
  lp := Root(f, i, TRUE);
  I.Mark(i, I.LgBit, TRUE);
  lp.from := i;
  j := 1;
  LOOP
    i := Cb(j);
    IF lp.link = NIL THEN
      IF from[j + 1] # 0 THEN
        Warn("ligature step missing");
        RETURN
      END;
      NEW(q); q.next := NIL; q.link := NIL; q.from := i; q.to := to;
      lp.link := q;
      EXIT
    END;
    lp := lp.link;
    INC(j);
    IF j >= 4 THEN
      Warn("ignoring ligature of length >4");
      RETURN
    END;
    WHILE (lp.from # i) & (lp.next # NIL) DO lp := lp.next END;
    IF lp.from # i THEN
      IF from[j] # 0 THEN
        Warn("ligature step missing");
        RETURN
      END;
      NEW(q); q.next := NIL; q.link := NIL; q.from := i; q.to := 0;
      lp.next := q; lp := q
    END;
    IF from[j] = 0 THEN
      lp.to := to;
      EXIT
    END
  END;
  IF to >= 0 THEN
    n := 0;
    WHILE from[n] # 0 DO INC(n) END;
    NEW(s, n + 1);
    FOR j := 0 TO n - 1 DO s[j] := Cb(j) END;
    s[n] := 0;
    SetRev(f, to, s)
  END;
  Hide(f, FT.cFf, to, (Cb(0) = ORD("f")) & (Cb(1) = ORD("f")) & (Cb(2) = 0));
  Hide(f, FT.cFfi, to, (Cb(0) = ORD("f")) & (Cb(1) = ORD("f"))
    & (Cb(2) = ORD("i")) & (Cb(3) = 0));
  Hide(f, FT.cFfl, to, (Cb(0) = ORD("f")) & (Cb(1) = ORD("f"))
    & (Cb(2) = ORD("l")) & (Cb(3) = 0))
END AddLig;

(* dellig: f's ligature for the characters from taken out, with those
   longer that go through it *)
PROCEDURE DelLig(f: INTEGER; from-: ARRAY OF Tchar);
VAR lp, lq: Node; i, j: INTEGER;
BEGIN
  IF (from[0] = 0) OR (from[1] = 0) THEN RETURN END;
  (* the C's zeroed entry of lgtab[f] has no link, as NIL here *)
  lp := Root(f, C.Cbits(from[0]), FALSE);
  IF lp = NIL THEN RETURN END;
  lq := lp;
  j := 1;
  LOOP
    i := C.Cbits(from[j]);
    IF lp.link = NIL THEN EXIT END;
    lq := lp;
    lp := lp.link;
    WHILE (lp.from # i) & (lp.next # NIL) DO
      lq := lp;
      lp := lp.next
    END;
    IF lp.from # i THEN EXIT END;
    INC(j);
    IF from[j] = 0 THEN
      IF lq.link = lp THEN lq.link := lp.next
      ELSIF lq.next = lp THEN lq.next := lp.next
      END;
      IF lp.link # NIL THEN Warn("deleted ligature cuts chain") END;
      (* the C frees lgrevtab[f][lp->to] even when to is -1, or f has
         no lgrevtab, .fdeferlig's having made none (decision 11) *)
      IF lp.to >= 0 THEN SetRev(f, lp.to, NIL) END;
      EXIT
    END
  END
END DelLig;

(* setlig: f's ligatures those of the set j, of RoffDev.LFF .. LFFL,
   and no others *)
PROCEDURE SetLig*(f: INTEGER; j: SET);
VAR from: ARRAY 5 OF Tchar;
BEGIN
  GrowFonts(f);
  lgtab[f] := NIL; lgrevtab[f] := NIL;
  from[0] := ORD("f"); from[1] := ORD("f");
  from[2] := 0; from[3] := 0; from[4] := 0;
  IF RoffDev.LFF IN j THEN AddLig(f, from, FT.cFf) END;
  from[1] := ORD("i");
  IF RoffDev.LFI IN j THEN AddLig(f, from, FT.cFi) END;
  from[1] := ORD("l");
  IF RoffDev.LFL IN j THEN AddLig(f, from, FT.cFl) END;
  from[1] := ORD("f"); from[2] := ORD("i");
  IF RoffDev.LFFI IN j THEN AddLig(f, from, FT.cFfi) END;
  from[2] := ORD("l");
  IF RoffDev.LFFL IN j THEN AddLig(f, from, FT.cFfl) END
END SetLig;

(* The font f's own ligatures, as mounting it sets them *)
PROCEDURE SetFontLig(f: INTEGER);
BEGIN
  SetLig(f, F.pos[f].ligatures)
END SetFontLig;

(* getflig: one of .flig's or .fdeferlig's ligatures, for f: mode -1 a
   deferred one (no code read), else the mode'th, whose first may be
   the old form, a number of setlig's bits (LFF ...). FALSE at the
   line's end, or after the old form. *)
PROCEDURE GetFlig(f, mode: INTEGER): BOOLEAN;
VAR c: Tchar; from: ARRAY NC OF Tchar; delete, allnum: BOOLEAN;
  i, j, to: INTEGER; number: ARRAY NC OF CHAR; p: LONGINT;
BEGIN
  IF I.Skip(FALSE) THEN RETURN FALSE END;
  c := I.Getch();
  delete := FALSE;
  CASE C.Cbits(c) OF
  | ORD("-"): c := I.Getch(); delete := TRUE
  | ORD("+"): c := I.Getch()
  | 0: RETURN FALSE
  ELSE
  END;
  allnum := TRUE;
  i := 0;
  LOOP
    (* the C's bound is sizeof from - 2, in bytes, past from's end, and
       it leaves from unended there (decision 11): here from ends at
       NC - 2 characters, and the one read after them is read next *)
    IF i >= NC - 2 THEN from[i] := 0; I.ch := c; EXIT END;
    from[i] := c;
    j := C.Cbits(c);
    IF (c = 0) OR C.IsMot(c) OR (j = ORD(" ")) OR (j = Nl) THEN
      from[i] := 0;
      I.ch := j;  (* as the C's ch = j: the code alone *)
      EXIT
    END;
    IF (j < ORD("0")) OR (j > ORD("9")) THEN allnum := FALSE END;
    c := I.Getch();
    INC(i)
  END;
  IF (mode = 0) & allnum THEN  (* the old form, a number *)
    IF ~I.Skip(FALSE) THEN  (* the C's goto new: a ligature of digits *)
      to := C.Cbits(I.Getch());
      AddLig(f, from, to);
      RETURN TRUE
    END;
    (* the C copies from[i + 1] too, never set; strtol stops at from[i] *)
    FOR j := 0 TO i DO number[j] := CHR(C.Cbits(from[j]) MOD 100H) END;
    p := 0;
    j := S.Strtol(number, p);
    SetLig(f, SYSTEM.VAL(SET, j));
    RETURN FALSE
  END;
  IF ~delete THEN
    IF mode >= 0 THEN
      IF I.Skip(TRUE) THEN RETURN FALSE END;
      to := C.Cbits(I.Getch())
    ELSE to := -1
    END;
    AddLig(f, from, to)
  ELSE DelLig(f, from)
  END;
  RETURN TRUE
END GetFlig;

(* caseflig: .flig F a b ..., or .fdeferlig F a ... if defer. As in the
   C, lgf++ is never undone. *)
PROCEDURE CaseFlig(defer: BOOLEAN);
VAR i, j: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN RETURN END;
  j := F.FindFt(I.Getrq({1}), TRUE);
  IF j < 0 THEN RETURN END;
  i := 0;
  IF defer THEN
    WHILE GetFlig(j, -1) DO END
  ELSE
    WHILE GetFlig(j, i) DO INC(i) END
  END
END CaseFlig;

PROCEDURE CaseFlig0;
BEGIN
  CaseFlig(FALSE)
END CaseFlig0;

PROCEDURE CaseFdeferlig;
BEGIN
  CaseFlig(TRUE)
END CaseFdeferlig;

(* getch's: getlg, where .lg allows *)
PROCEDURE Ligature(VAR i: Tchar): BOOLEAN;
BEGIN
  IF lg = 0 THEN RETURN FALSE END;
  i := Getlg(i);
  RETURN TRUE
END Ligature;

(* ptinit's setlig of every position, the hooks, and the requests *)
PROCEDURE Init*;
VAR f: INTEGER;
BEGIN
  lg := 1;
  NEW(lgtab, 16); NEW(lgrevtab, 16);
  FOR f := 0 TO 15 DO lgtab[f] := NIL; lgrevtab[f] := NIL END;
  I.ligature := Ligature;
  Ma.ligature := Rev;
  F.setlig := SetFontLig;
  FOR f := 0 TO FT.nfonts DO SetFontLig(f) END;
  T.Set("lg", CaseLg); T.Set("flig", CaseFlig0);
  T.Set("fdeferlig", CaseFdeferlig)
END Init;

BEGIN
  lg := 1; lgtab := NIL; lgrevtab := NIL
END TroffLig.

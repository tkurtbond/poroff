MODULE TroffFill;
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
(* TroffFill: troff's requests for filling and adjusting, from n5.c:
   casead, casena, cerj, casece, caserj, _brnl, casebrnl, casebrpnl,
   chkin, casein, casell, caselt, caseti, casebrp, casespreadwarn,
   casecu, caseul, caseuf, caseit, caseitc, propchar and the five class
   requests it serves (.sentchar, .transchar, .breakchar, .nhychar,
   .connectchar, .elpchar), casemc, casenm, getnm, casenn, casepadj
   and casepshape; and n4.c's registers .j .k .kc .ce .rj .brnl .brpnl
   .cht .cdp .in .lt .padj and those of the classes. CDDL, as they
   are.

   Under .ad p and .padj, .in and .ti break the paragraph first if
   none of its lines is out, .in and .ll mark the word they come
   before for TroffPara, and .k gives -mm a fake value. *)

IMPORT C := TroffChars, Dev := TroffDev, I := TroffInput, N := TroffNum, R := TroffRegs,
  E := TroffEnv, T := TroffMain,
  Msg := TroffMsg, L := TroffLine, Es := TroffEscapes, RoffDiag,
  FT := TroffFontTab;

CONST
  UlFont = 2;  (* ULFONT: .ul's font, at first *)
  Nl = 10;

VAR
  ulfont*: INTEGER;  (* .uf's *)

(* .ad *)
PROCEDURE CaseAd;
VAR i: INTEGER;
BEGIN
  E.env.ad := 1;
  (* admod is left as it is *)
  IF I.Skip(FALSE) THEN RETURN END;
  E.env.pa := 0;
  LOOP
    i := C.Cbits(I.Getch());
    CASE i OF
    | ORD("r"): E.env.admod := 2  (* adjusted right, ragged left *)
    | ORD("l"): E.env.admod := 0; E.env.ad := 0  (* as .na *)
    | ORD("c"): E.env.admod := 1
    | ORD("b"), ORD("n"): E.env.admod := 0
    | ORD("0"), ORD("2"), ORD("4"):
      E.env.ad := 0; E.env.admod := (i - ORD("0")) DIV 2
    | ORD("1"), ORD("3"), ORD("5"): E.env.admod := (i - ORD("0")) DIV 2
    | ORD("p"), ORD("7"):
      (* under -x the paragraphs, whose setting is Phase 8.3's, and
         the next letter read as well *)
      IF I.xflag = 0 THEN EXIT END;
      E.env.pa := 1;
      E.env.admod := 0
    ELSE EXIT
    END;
    IF (i # ORD("p")) & (i # ORD("7")) THEN EXIT END
  END
END CaseAd;

PROCEDURE CaseNa;
BEGIN
  E.env.ad := 0
END CaseNa;

(* cerj: .ce, or .rj (rj) *)
PROCEDURE CeRj(rj: BOOLEAN);
VAR i: INTEGER;
BEGIN
  INC(N.noscale);
  IF I.Skip(FALSE) THEN END;
  i := N.Hatoi();
  IF i < 0 THEN i := 0 END;
  IF N.nonumb THEN i := 1 END;
  L.Tbreak;
  N.noscale := 0;
  IF I.abandoned THEN RETURN END;
  IF rj THEN E.env.rj := i; E.env.ce := 0
  ELSE E.env.ce := i; E.env.rj := 0
  END
END CeRj;

PROCEDURE CaseCe; BEGIN CeRj(FALSE) END CaseCe;

PROCEDURE CaseRj;
BEGIN
  IF I.xflag # 0 THEN CeRj(TRUE) END
END CaseRj;

(* _brnl: .brnl, or .brpnl (p). With a bad number each keeps its own
   value (the user's choice, Phase 7.5, chunk 3, #2b): the C's
   "p ? brpnl : brpnl" took brpnl's for either *)
PROCEDURE Brnl(p: BOOLEAN);
VAR n: INTEGER;
BEGIN
  INC(N.noscale);
  IF I.Skip(FALSE) THEN n := MAX(INTEGER)
  ELSE
    n := N.Hatoi();
    IF N.nonumb OR (n < 0) THEN
      IF p THEN n := E.env.brpnl ELSE n := E.env.brnl END
    END
  END;
  DEC(N.noscale);
  L.Tbreak;
  IF I.abandoned THEN RETURN END;
  IF p THEN E.env.brpnl := n; E.env.brnl := 0
  ELSE E.env.brnl := n; E.env.brpnl := 0
  END
END Brnl;

PROCEDURE CaseBrnl; BEGIN Brnl(FALSE) END CaseBrnl;
PROCEDURE CaseBrpnl; BEGIN Brnl(TRUE) END CaseBrpnl;

(* chkin: warns of an indent past the line length less a tenth of an
   inch *)
PROCEDURE Chkin(indent, linelength: INTEGER; note: ARRAY OF CHAR);
BEGIN
  IF (indent > linelength - N.inch DIV 10) & Msg.Warns(Msg.WarnRange) THEN
    Msg.Begin;
    RoffDiag.String("excess of "); RoffDiag.String(note);
    RoffDiag.String("indent");
    Msg.End
  END
END Chkin;

(* the paragraph's next word marked as after .in or .ll (flag) *)
PROCEDURE Mark(flag: INTEGER);
VAR f: INTEGER;
BEGIN
  f := E.env.pgflags[E.env.pgwords];
  IF ~ODD(f DIV flag) THEN E.env.pgflags[E.env.pgwords] := f + flag END
END Mark;

(* the paragraph set at once has text, but no line out yet *)
PROCEDURE ParaPending(): BOOLEAN;
BEGIN
  RETURN ((E.env.pa # 0) OR (L.padj # 0)) & (E.env.pglines = 0)
    & (E.env.pgchars # 0)
END ParaPending;

PROCEDURE CaseIn;
VAR i: INTEGER;
BEGIN
  IF ParaPending() THEN
    L.Tbreak;
    IF I.abandoned THEN RETURN END
  END;
  IF I.Skip(FALSE) THEN i := E.env.in1
  ELSE
    i := N.Hnumb(E.env.in);
    IF i < 0 THEN i := 0 END
  END;
  L.Tbreak;
  IF I.abandoned THEN RETURN END;
  E.env.in1 := E.env.in;
  E.env.in := i;
  Chkin(E.env.in, E.env.ll, "");
  IF (E.env.nc = 0) & (E.env.pgwords = 0) THEN
    E.env.un := E.env.in;
    E.SetNel
  ELSIF E.env.pgwords # 0 THEN
    Mark(E.PgNewIn);
    E.env.pgwdin[E.env.pgwords] := E.env.in
  END
END CaseIn;

PROCEDURE CaseLl;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN i := E.env.ll1
  ELSE
    i := N.Hnumb(E.env.ll);
    IF i < N.inch DIV 10 THEN i := N.inch DIV 10 END
  END;
  E.env.ll1 := E.env.ll;
  E.env.ll := i;
  Chkin(E.env.in, E.env.ll, "");
  E.SetNel;
  IF E.env.pgwords # 0 THEN
    Mark(E.PgNewLl);
    E.env.pgwdll[E.env.pgwords] := E.env.ll
  END
END CaseLl;

PROCEDURE CaseLt;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN i := E.env.lt1
  ELSE
    i := N.Hnumb(E.env.lt);
    IF i < 0 THEN i := 0 END
  END;
  E.env.lt1 := E.env.lt;
  E.env.lt := i
END CaseLt;

PROCEDURE CaseTi;
VAR i: INTEGER;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  IF ParaPending() THEN
    L.Tbreak;
    IF I.abandoned THEN RETURN END
  END;
  i := N.Hnumb(E.env.in);
  IF i < 0 THEN i := 0 END;
  L.Tbreak;
  IF I.abandoned THEN RETURN END;
  E.env.un1 := i;
  Chkin(i, E.env.ll, "temporary ");
  E.SetNel
END CaseTi;

(* .brp: the line so far, adjusted, and the rest of the input line
   thrown away; a paragraph set at once is set, its last line adjusted *)
PROCEDURE CaseBrp;
BEGIN
  IF (E.env.nc # 0) OR (E.env.pgchars # 0) THEN
    E.env.spread := 2;
    I.Flushi;
    IF E.env.pgchars # 0 THEN L.Tbreak
    ELSE
      INC(E.env.pendt);
      L.Text
    END
  ELSE L.Tbreak
  END
END CaseBrp;

PROCEDURE CaseSpreadwarn;
BEGIN
  IF I.Skip(FALSE) THEN L.spreadwarn := ~L.spreadwarn
  ELSE
    N.dfact := N.em();
    L.spreadlimit := N.Inumb(L.spreadlimit);
    L.spreadwarn := TRUE
  END
END CaseSpreadwarn;

PROCEDURE CaseUl;
VAR i: INTEGER;
BEGIN
  INC(N.noscale);
  IF I.Skip(FALSE) THEN i := 1 ELSE i := N.Hatoi() END;
  IF (E.env.ul # 0) & (i = 0) THEN
    E.env.font := L.sfont;
    E.env.ul := 0; E.env.cu := 0
  END;
  IF i # 0 THEN
    IF E.env.ul = 0 THEN
      L.sfont := E.env.font;
      E.env.font := ulfont
    END;
    E.env.ul := i
  END;
  N.noscale := 0;
  Dev.dev.Mchbits
END CaseUl;

PROCEDURE CaseCu;
BEGIN
  INC(E.env.cu);
  CaseUl
END CaseCu;

PROCEDURE CaseUf;
VAR i, j: INTEGER;
BEGIN
  j := -1;
  IF ~I.Skip(FALSE) THEN
    i := I.Getrq({1});
    IF (i # 0) & (i # ORD("S")) THEN j := Dev.dev.FindFt(i, TRUE) END
  END;
  IF j = -1 THEN ulfont := UlFont ELSE ulfont := j END;
  (* a terminal can't underline in R, its font 1 *)
  IF Dev.dev.terminal & (ulfont = 1) THEN ulfont := UlFont END
END CaseUf;

(* caseit: .it, or .itc (c) *)
PROCEDURE It(c: BOOLEAN);
VAR i: INTEGER;
BEGIN
  INC(I.lgf);
  E.env.it := 0; E.env.itc := 0; E.env.itmac := 0;
  INC(N.noscale);
  IF I.Skip(FALSE) THEN END;
  i := N.Hatoi();
  IF I.Skip(FALSE) THEN END;
  IF ~N.nonumb THEN
    E.env.itmac := I.Getrq({0});
    IF E.env.itmac # 0 THEN
      E.env.it := i;
      IF c THEN E.env.itc := 1 END
    END
  END;
  N.noscale := 0
END It;

PROCEDURE CaseIt; BEGIN It(FALSE) END CaseIt;
PROCEDURE CaseItc; BEGIN It(TRUE) END CaseItc;

(* propchar: a class's characters, the arguments' codes, up to
   NSENT - 1, or with no argument none at all (Imp). The C's test that
   a code is not a motion (ismot) is of the code, never one *)
PROCEDURE Propchar(VAR tp: ARRAY OF INTEGER);
VAR c, n: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN tp[0] := C.Imp; RETURN END;
  n := 0;
  REPEAT
    LOOP
      c := C.Cbits(I.Getch());
      IF I.abandoned THEN RETURN END;
      IF (c = ORD(" ")) OR (c = Nl) THEN EXIT END;
      IF n < E.NSENT - 1 THEN tp[n] := c; INC(n) END
    END
  UNTIL I.Skip(FALSE);
  tp[n] := 0
END Propchar;

PROCEDURE CaseSentchar; BEGIN Propchar(E.env.sentch) END CaseSentchar;
PROCEDURE CaseTranschar; BEGIN Propchar(E.env.transch) END CaseTranschar;
PROCEDURE CaseBreakchar; BEGIN Propchar(E.env.breakch) END CaseBreakchar;
PROCEDURE CaseNhychar; BEGIN Propchar(E.env.nhych) END CaseNhychar;
PROCEDURE CaseElpchar; BEGIN Propchar(E.env.elpch) END CaseElpchar;

(* .padj n: the paragraphs set at once (padj), 1 with no n *)
PROCEDURE CasePadj;
VAR n: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN L.padj := 1
  ELSE
    n := N.Hatoi();
    IF ~N.nonumb THEN L.padj := n END
  END
END CasePadj;

(* .pshape in ll in ll ...: the indents and lengths of a paragraph's
   lines (pgin, pgll), each relative to the last; an ll left out is
   .ll's. A bad number ends the list *)
PROCEDURE CasePshape;
VAR i, l, lastin, lastll: INTEGER;
BEGIN
  lastin := E.env.in; lastll := E.env.ll;
  E.env.pshapes := 0;
  IF I.Skip(FALSE) THEN RETURN END;
  REPEAT
    i := N.Hnumb(lastin);
    IF i < 0 THEN i := 0 END;
    IF N.nonumb THEN RETURN END;
    IF I.Skip(FALSE) THEN l := E.env.ll
    ELSE
      l := N.Hnumb(lastll);
      IF l < N.inch DIV 10 THEN l := N.inch DIV 10 END;
      IF N.nonumb THEN RETURN END
    END;
    IF E.env.pshapes >= E.env.pgsize THEN E.GrowPg END;
    Chkin(i, l, "");
    E.env.pgin[E.env.pshapes] := i; E.env.pgll[E.env.pshapes] := l;
    INC(E.env.pshapes);
    lastin := i; lastll := l
  UNTIL I.Skip(FALSE)
END CasePshape;
PROCEDURE CaseConnectchar;
BEGIN
  Propchar(E.env.connectch)
END CaseConnectchar;

(* The registers *)

PROCEDURE RegJ(VAR v: R.Value);
BEGIN
  v.i := E.env.ad + 2 * E.env.admod + E.env.pa * 70
END RegJ;

(* .k: the line's width so far, and under -g the word or the space
   waiting. Under .ad p and .padj, before a line of the paragraph is
   out, a fake value for -mm: the paragraph's width so far, modulo the
   line's. With .ll as .in, where the C divides by 0, it is the width
   (decision 11) *)
PROCEDURE RegK(VAR v: R.Value);
BEGIN
  IF ((E.env.pa # 0) OR (L.padj # 0)) & (E.env.pglines = 0) THEN
    IF E.env.ll = E.env.in THEN v.i := E.env.pgne
    ELSE
      v.i := ABS(E.env.pgne) MOD ABS(E.env.ll - E.env.in);  (* C's % *)
      IF E.env.pgne < 0 THEN v.i := -v.i END
    END;
    IF (v.i = 0) & (E.env.pgne # 0) THEN v.i := 1 END
  ELSE v.i := E.env.ne + E.env.adspc
  END;
  IF I.gflag # 0 THEN
    IF (E.env.ce # 0) OR (E.env.rj # 0) OR (E.env.fi = 0) THEN
      IF E.env.pendnf # 0 THEN INC(v.i, E.env.wne - E.env.wsp) END
    ELSIF E.env.pendw # E.Nil THEN INC(v.i, E.env.wne - E.env.wsp)
    ELSIF (E.env.nwd # 0) OR (E.env.pgchars # 0) THEN
      INC(v.i, E.env.sps);
      IF (E.env.seflg # 0) OR (E.env.spflg # 0) THEN INC(v.i, E.env.ses) END
    END
  END
END RegK;

PROCEDURE RegKc(VAR v: R.Value); BEGIN v.i := E.env.wne - E.env.wsp END RegKc;
PROCEDURE RegCe(VAR v: R.Value); BEGIN v.i := E.env.ce END RegCe;
PROCEDURE RegRj(VAR v: R.Value); BEGIN v.i := E.env.rj END RegRj;
PROCEDURE RegBrnl(VAR v: R.Value); BEGIN v.i := E.env.brnl END RegBrnl;
PROCEDURE RegBrpnl(VAR v: R.Value); BEGIN v.i := E.env.brpnl END RegBrpnl;
PROCEDURE RegCht(VAR v: R.Value); BEGIN v.i := E.env.cht END RegCht;
PROCEDURE RegCdp(VAR v: R.Value); BEGIN v.i := E.env.cdp END RegCdp;
PROCEDURE RegIn(VAR v: R.Value); BEGIN v.i := E.env.un END RegIn;
PROCEDURE RegLt(VAR v: R.Value); BEGIN v.i := E.env.lt END RegLt;

(* a class's characters, as its request set them *)
PROCEDURE Class(VAR v: R.Value; VAR a: ARRAY OF INTEGER);
VAR i: INTEGER;
BEGIN
  v.kind := R.Text;
  i := 0;
  WHILE (i < E.NSENT) & (a[i] # 0) DO R.Put(v.text, a[i]); INC(i) END
END Class;

PROCEDURE RegPadj(VAR v: R.Value); BEGIN v.i := L.padj END RegPadj;

PROCEDURE RegElpchar(VAR v: R.Value);
BEGIN
  IF E.env.elpch[0] = 0 THEN
    v.kind := R.Text; R.PutString(v.text, ".,;:!?'");
    R.Put(v.text, 22H); R.PutString(v.text, ")]}")
  ELSIF E.env.elpch[0] = C.Imp THEN v.kind := R.Text
  ELSE Class(v, E.env.elpch)
  END
END RegElpchar;

PROCEDURE RegSentchar(VAR v: R.Value);
BEGIN
  IF E.env.sentch[0] = 0 THEN v.kind := R.Text; R.PutString(v.text, ".?!:")
  ELSIF E.env.sentch[0] = C.Imp THEN v.kind := R.Text
  ELSE Class(v, E.env.sentch)
  END
END RegSentchar;

PROCEDURE RegTranschar(VAR v: R.Value);
BEGIN
  IF E.env.transch[0] = 0 THEN
    (* the C pushes the dagger back after the rest, so it is read
       first *)
    v.kind := R.Text; R.Put(v.text, FT.cDagger); R.Put(v.text, 22H);
    R.PutString(v.text, "')]*")
  ELSIF E.env.transch[0] = C.Imp THEN v.kind := R.Text
  ELSE Class(v, E.env.transch)
  END
END RegTranschar;

PROCEDURE RegBreakchar(VAR v: R.Value);
BEGIN
  IF E.env.breakch[0] = 0 THEN
    v.kind := R.Text; R.Put(v.text, FT.cEmdash); R.Put(v.text, ORD("-"))
  ELSIF E.env.breakch[0] = C.Imp THEN v.kind := R.Text
  ELSE Class(v, E.env.breakch)
  END
END RegBreakchar;

PROCEDURE RegNhychar(VAR v: R.Value);
BEGIN
  IF E.env.nhych[0] = 0 THEN
    v.kind := R.Text;
    IF E.env.hyext = 0 THEN
      R.Put(v.text, FT.cEmdash); R.Put(v.text, ORD("-"))
    END
  ELSIF E.env.nhych[0] = C.Imp THEN v.kind := R.Text
  ELSE Class(v, E.env.nhych)
  END
END RegNhychar;

PROCEDURE RegConnectchar(VAR v: R.Value);
BEGIN
  IF E.env.connectch[0] = 0 THEN
    v.kind := R.Text; R.Put(v.text, 22H);
    R.PutString(v.text, "\(ru\(ul\(rn")
  ELSIF E.env.connectch[0] = C.Imp THEN v.kind := R.Text
  ELSE Class(v, E.env.connectch)
  END
END RegConnectchar;

(* casemc: .mc's margin character and its distance from the line's
   right end. icf counts the lines it has been put on: .mc alone
   removes it, but from a line already begun only once that line is
   out (tbreak clears ic when icf is 0) *)
PROCEDURE CaseMc;
VAR i: INTEGER;
BEGIN
  IF E.env.icf > 1 THEN E.env.ic := 0 END;
  E.env.icf := 0;
  IF I.Skip(FALSE) THEN RETURN END;
  E.env.ic := I.Getch();
  E.env.icf := 1;
  IF I.Skip(FALSE) THEN END;
  i := N.Hnumb0();
  IF i < 0 THEN i := 0 END;
  IF ~N.nonumb THEN E.env.ics := i END
END CaseMc;

(* getnm: one of .nm's numbers into p, at least min, if given *)
PROCEDURE Getnm(VAR p: INTEGER; min: INTEGER);
VAR i: INTEGER; c: C.Tchar;
BEGIN
  c := Es.Eat(ORD(" "));
  IF I.Skip(FALSE) THEN RETURN END;
  i := N.Int(N.Atoi0());
  IF N.nonumb THEN RETURN END;
  IF i < min THEN i := min END;
  p := i
END Getnm;

(* casenm: .nm's line numbers on, from the number given (or ln as it
   is), with its step, separation and indent; off with no argument *)
PROCEDURE CaseNm;
VAR i: INTEGER; ln: R.Reg;
BEGIN
  E.env.lnmod := 0; E.env.nn := 0;
  IF I.Skip(FALSE) THEN RETURN END;
  E.env.lnmod := 1;
  INC(N.noscale);
  ln := R.Get(R.LN);
  i := N.Inumb(ln.val);
  IF ~N.nonumb THEN
    IF i < 0 THEN i := 0 END;
    ln.val := i
  END;
  R.Watched(ln);
  Getnm(E.env.ndf, 1);
  Getnm(E.env.nms, 0);
  Getnm(E.env.ni, 0);
  N.noscale := 0;
  E.env.nmbits := E.env.chbits
END CaseNm;

(* casenn: the next n lines not numbered, 1 at least *)
PROCEDURE CaseNn;
VAR i: INTEGER;
BEGIN
  INC(N.noscale);
  IF I.Skip(FALSE) THEN END;
  i := N.Hatoi();
  IF i < 1 THEN i := 1 END;
  E.env.nn := i;
  N.noscale := 0
END CaseNn;

(* the requests and registers; after TroffLine's Init *)
PROCEDURE Init*;
BEGIN
  ulfont := UlFont;
  T.Set("ad", CaseAd); T.Set("na", CaseNa); T.Set("ce", CaseCe);
  T.Set("rj", CaseRj); T.Set("brnl", CaseBrnl); T.Set("brpnl", CaseBrpnl);
  T.Set("in", CaseIn); T.Set("ll", CaseLl); T.Set("lt", CaseLt);
  T.Set("ti", CaseTi); T.Set("brp", CaseBrp);
  T.Set("spreadwarn", CaseSpreadwarn); T.Set("cu", CaseCu);
  T.Set("ul", CaseUl); T.Set("uf", CaseUf); T.Set("it", CaseIt);
  T.Set("itc", CaseItc); T.Set("sentchar", CaseSentchar);
  T.Set("transchar", CaseTranschar); T.Set("breakchar", CaseBreakchar);
  T.Set("nhychar", CaseNhychar); T.Set("connectchar", CaseConnectchar);
  T.Set("mc", CaseMc); T.Set("nm", CaseNm); T.Set("nn", CaseNn);
  T.Set("elpchar", CaseElpchar); T.Set("padj", CasePadj);
  T.Set("pshape", CasePshape);
  R.Enter(".j", RegJ); R.Enter(".k", RegK); R.Enter(".kc", RegKc);
  R.Enter(".ce", RegCe); R.Enter(".rj", RegRj); R.Enter(".brnl", RegBrnl);
  R.Enter(".brpnl", RegBrpnl); R.Enter(".cht", RegCht);
  R.Enter(".cdp", RegCdp); R.Enter(".in", RegIn); R.Enter(".lt", RegLt);
  R.Enter(".sentchar", RegSentchar); R.Enter(".transchar", RegTranschar);
  R.Enter(".breakchar", RegBreakchar); R.Enter(".nhychar", RegNhychar);
  R.Enter(".connectchar", RegConnectchar);
  R.Enter(".elpchar", RegElpchar); R.Enter(".padj", RegPadj)
END Init;

BEGIN
  ulfont := UlFont
END TroffFill.

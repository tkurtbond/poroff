MODULE TroffPage;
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
(* TroffPage: troff's requests of the page. From n5.c: casepl, casepn,
   casebp, casene, casesv, caseos, casemk, casert, casers, casens,
   chkt, _casewh, casewh, casedwh, _casech, casech, casedch and
   casevpt; n3.c: casedi, caseda, casebox, caseboxa, casedt, casetl,
   caseasciify and caseunformat; n4.c: setn's .z. CDDL, as they are. .po is TroffOut's, .vs TroffWidth's.

   The diversions being made are a stack, dip on top, each with its
   prev; TroffCopy's dilev counts them, as copy mode needs. *)

IMPORT RoffDiag, C := TroffChars, Dev := TroffDev, I := TroffInput, Ma := TroffMacros, Cp := TroffCopy,
  Nm := TroffNames, Msg := TroffMsg, N := TroffNum, R := TroffRegs, E := TroffEnv,
  T := TroffMain, L := TroffLine, O := TroffOut,
  Str := TroffStrings, FT := TroffFontTab;

CONST
  Nl = 0AH;

VAR
  asciify: BOOLEAN;  (* .asciify is rewriting a diversion, not .unformat *)
  sv: INTEGER;  (* the space .sv saved for later: .os's *)

(* casepl: .pl, the page length; the default 11i, or .papersize's *)
PROCEDURE CasePl;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN END;
  i := N.Vnumb(L.pl);
  IF i = 0 THEN
    IF L.defaultpl # 0 THEN L.pl := L.defaultpl ELSE L.pl := 11 * N.inch END
  ELSE L.pl := i
  END;
  IF L.NL() > L.pl THEN
    L.SetNL(L.pl);
    R.Watched(R.Get(R.NL))
  END
END CasePl;

(* casepn: .pn, the next page's number *)
PROCEDURE CasePn;
VAR i: INTEGER; pn: R.Reg;
BEGIN
  IF I.Skip(TRUE) THEN END;
  INC(N.noscale);
  pn := R.Get(R.PN);
  i := N.Inumb(pn.val);
  IF i < 0 THEN i := 0 END;
  R.Watched(pn);
  N.noscale := 0;
  IF ~N.nonumb THEN
    L.npn := i;
    L.npnflg := TRUE
  END
END CasePn;

(* casebp: .bp [n], a break and a new page, numbered n *)
PROCEDURE CaseBp;
VAR i: INTEGER; savframe: I.Frame; pn: R.Reg;
BEGIN
  IF O.dip # O.d THEN RETURN END;
  savframe := I.frame;
  IF I.Skip(FALSE) THEN i := -1
  ELSE
    pn := R.Get(R.PN);
    i := N.Inumb(pn.val);
    IF i < 0 THEN i := 0 END;
    IF N.nonumb THEN i := -1 END
  END;
  L.Tbreak;
  IF I.abandoned THEN RETURN END;
  IF i >= 0 THEN
    L.npn := i;
    L.npnflg := TRUE
  ELSIF (O.dip.nls # 0) & (I.donef < 1) THEN RETURN
  END;
  L.Eject(savframe.tailCnt)
END CaseBp;

(* casene: .ne d, a new page if less than d is left before the next
   trap. Before the first page begins, a trap at its top (every macro
   package's) is always too near: the C moves to it as if it were a
   page's foot, and the text up to the next page is set on no page and
   lost. The first page is begun instead, as groff does (PLAN.md,
   Phase 17.17, #1a). *)
PROCEDURE CaseNe;
VAR i, j: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN END;
  i := N.Vnumb0();
  IF N.nonumb THEN i := E.env.lss END;
  j := L.Findt1();
  IF (i > j) & (O.dip = O.d) & (L.NL() = -1) THEN L.Newline(TRUE)
  ELSIF i > j THEN
    i := E.env.lss;
    E.env.lss := j;
    O.dip.nls := 0;
    L.Newline(FALSE);
    IF I.abandoned THEN RETURN END;
    E.env.lss := i
  END
END CaseNe;

(* caseos: .os, the space .sv saved, if it fits before the next trap *)
PROCEDURE CaseOs;
VAR savlss: INTEGER;
BEGIN
  IF sv <= L.Findt1() THEN
    savlss := E.env.lss;
    E.env.lss := sv;
    L.Newline(FALSE);
    IF I.abandoned THEN RETURN END;
    E.env.lss := savlss;
    sv := 0
  END
END CaseOs;

(* casesv: .sv d, d of space now if it fits, else kept for .os *)
PROCEDURE CaseSv;
VAR i: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN END;
  i := N.Vnumb0();
  IF i < 0 THEN RETURN END;
  IF N.nonumb THEN i := 1 END;
  INC(sv, i);
  CaseOs
END CaseSv;

(* casemk: .mk [r], where the page is, kept for .rt or in r *)
PROCEDURE CaseMk;
VAR i, j: INTEGER; np: R.Reg;
BEGIN
  IF O.dip # O.d THEN j := O.dip.dnl ELSE j := L.NL() END;
  IF I.Skip(FALSE) THEN
    O.dip.mkline := j;
    RETURN
  END;
  i := I.Getrq({0});
  IF i = 0 THEN RETURN END;
  np := R.FindR(i);
  np.val := j;
  R.Watched(np)
END CaseMk;

(* casert: .rt [d], back up the page to d, or to .mk's place *)
PROCEDURE CaseRt;
VAR a, p: INTEGER;
BEGIN
  IF I.Skip(FALSE) THEN END;
  IF O.dip # O.d THEN p := O.dip.dnl ELSE p := L.NL() END;
  a := N.Vnumb(p);
  IF N.nonumb THEN a := O.dip.mkline END;
  IF (a < 0) OR (a >= p) THEN RETURN END;
  INC(E.env.nb);
  L.CaseSp(a - p)
END CaseRt;

(* casers, casens: .rs and .ns, space restored or not *)
PROCEDURE CaseRs;
BEGIN
  O.dip.nls := 0
END CaseRs;

PROCEDURE CaseNs;
BEGIN
  INC(O.dip.nls)
END CaseNs;

(* The traps *)

(* chkt: a warning of a trap at n <= 0 in a diversion, never reached *)
PROCEDURE Chkt(dp: O.Div; n: INTEGER);
BEGIN
  IF (n <= 0) & (dp # O.d) & Msg.Warns(Msg.WarnRange) THEN
    Msg.Begin;
    RoffDiag.String("trap at "); RoffDiag.Int(n);
    RoffDiag.String(" not effective in diversion");
    Msg.End
  END
END Chkt;

(* _casewh: .wh n [m], dp's trap at n made m's, or removed if no m *)
PROCEDURE Wh(dp: O.Div);
VAR i, j, k: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  i := N.Vnumb0();
  IF N.nonumb THEN RETURN END;
  IF I.Skip(FALSE) THEN END;
  j := I.Getrq({0});
  k := L.Findn(dp, i);
  IF k # O.NTrap THEN
    dp.mlist[k] := j;
    RETURN
  END;
  k := 0;
  WHILE (k < O.NTrap) & (dp.mlist[k] # 0) DO INC(k) END;
  IF k = O.NTrap THEN
    O.Flusho;
    Msg.Error("cannot plant trap.");
    RETURN
  END;
  dp.mlist[k] := j;
  dp.nlist[k] := i;
  Chkt(dp, i)
END Wh;

PROCEDURE CaseWh; BEGIN Wh(O.d) END CaseWh;
PROCEDURE CaseDwh; BEGIN Wh(O.dip) END CaseDwh;

(* _casech: .ch m [n], dp's trap of m moved to n, or removed if no n *)
PROCEDURE Ch(dp: O.Div);
VAR i, j, k: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  j := I.Getrq({});
  IF j = 0 THEN RETURN END;
  k := 0;
  WHILE (k < O.NTrap) & (dp.mlist[k] # j) DO INC(k) END;
  IF k = O.NTrap THEN RETURN END;
  IF I.Skip(FALSE) THEN END;
  i := N.Vnumb0();
  IF N.nonumb THEN dp.mlist[k] := 0 END;
  dp.nlist[k] := i;
  Chkt(dp, i)
END Ch;

PROCEDURE CaseCh; BEGIN Ch(O.d) END CaseCh;
PROCEDURE CaseDch; BEGIN Ch(O.dip) END CaseDch;

(* casevpt: .vpt n, the traps sprung if n is not 0 *)
PROCEDURE CaseVpt;
BEGIN
  IF I.Skip(TRUE) THEN RETURN END;
  IF N.Hatoi() # 0 THEN L.vpt := 1 ELSE L.vpt := 0 END
END CaseVpt;

(* The diversions *)

(* casedi: .di [x], .da [x], .box [x], .boxa [x]: the output diverted
   to x, which is cleared first unless append (.da, .boxa); with no x,
   the diversion being made ended. box (.box, .boxa) makes it in an
   environment of its own, a copy of the current one with no line
   begun, and the current one is back as it was at its end. *)
PROCEDURE Di(box, append: BOOLEAN);
VAR i: INTEGER; p: O.Div; r: R.Reg;
BEGIN
  INC(I.lgf);
  IF I.Skip(FALSE) THEN i := 0 ELSE i := I.Getrq({0}) END;
  IF I.abandoned THEN RETURN END;
  IF i = 0 THEN
    IF Cp.dilev > 0 THEN
      p := O.dip;
      Ma.Put(p.def, 0);
      r := R.Get(R.DN); r.val := p.dnl;
      r := R.Get(R.DL); r.val := p.maxl;
      R.Watched(R.Get(R.DN)); R.Watched(R.Get(R.DL));
      IF p.boxenv # NIL THEN E.Release(E.env); E.env := p.boxenv^ END;
      Ma.PrWatch(p.def.soff, p.curd, TRUE);
      O.dip := p.prev; DEC(Cp.dilev)
    ELSIF Msg.Warns(Msg.WarnDi) THEN
      Msg.Error(".di outside active diversion")
    END
  ELSE
    (* the diversion made in ends where this one begins, until it goes
       on: the C's wbt(0), at a place it does not move past *)
    IF O.dip # O.d THEN
      Ma.Put(O.dip.def, 0); DEC(O.dip.def.pos)
    END;
    p := O.NewDiv();
    IF Ma.Diversion(i, append, p.def) THEN
      p.curd := i; p.prev := O.dip; O.dip := p; INC(Cp.dilev);
      IF box THEN
        NEW(p.boxenv); p.boxenv^ := E.env; E.Copy(p.boxenv^)
      END
    END
  END
END Di;

PROCEDURE CaseDi; BEGIN Di(FALSE, FALSE) END CaseDi;
PROCEDURE CaseDa; BEGIN Di(FALSE, TRUE) END CaseDa;
PROCEDURE CaseBox; BEGIN Di(TRUE, FALSE) END CaseBox;
PROCEDURE CaseBoxa; BEGIN Di(TRUE, TRUE) END CaseBoxa;

(* casetl: .tl 'left'centre'right', a title of three parts across
   .lt, with .pc's character as the page number *)
PROCEDURE CaseTl;
VAR j, k, oev: INTEGER; w: ARRAY 3 OF INTEGER;
  i, delim, nexti: C.Tchar; buf, t: R.Chars; hp, pc: R.Reg;

  (* the part beginning at buf.c[k] output; k then past its end *)
  PROCEDURE Part;
  BEGIN
    WHILE buf.c[k] # 0 DO O.Pchar(buf.c[k]); INC(k) END;
    INC(k)
  END Part;

  (* C's /, toward 0 *)
  PROCEDURE Half(a: INTEGER): INTEGER;
  BEGIN
    IF a >= 0 THEN RETURN a DIV 2 ELSE RETURN -((-a) DIV 2) END
  END Half;

BEGIN
  O.dip.nls := 0;
  IF I.Skip(TRUE) THEN END;
  delim := I.Getch();
  IF C.IsMot(delim) THEN I.ch := delim; delim := ORD("'")
  ELSE delim := C.Cbits(delim)
  END;
  I.noschr := 0;
  I.argdelim := SHORT(delim);
  buf.n := 0; buf.c := NIL; t.n := 0; t.c := NIL;
  hp := R.Get(R.HP); hp.val := 0;
  w[0] := 0; w[1] := 0; w[2] := 0;
  j := 0;
  nexti := I.Getch();
  WHILE C.Cbits(nexti) # Nl DO
    i := nexti;
    IF C.Cbits(i) = delim THEN
      hp := R.Get(R.HP);
      IF j < 3 THEN w[j] := hp.val END;
      hp.val := 0;
      INC(j);
      R.Put(buf, 0);
      nexti := I.Getch()
    ELSIF C.Cbits(i) = Str.pagech THEN
      (* setn1: the page number, read next in the character's font *)
      hp := R.Get(R.PN); pc := R.FindR(ORD("%")); R.Clean(t);
      R.PutNumber(t, hp.val, pc.fmt, L.Sfmask(i));
      IF t.n > 0 THEN I.Pushback(t.c^, t.n) END;
      nexti := I.Getch()
    ELSE
      hp := R.Get(R.HP); INC(hp.val, Dev.dev.Width(i));
      oev := E.ev;
      nexti := I.Getch();
      IF E.ev = oev THEN
        hp := R.Get(R.HP); INC(hp.val, Dev.dev.KernAdjust(i, nexti))
      END;
      R.Put(buf, i)
    END
  END;
  I.argdelim := 0;
  hp := R.Get(R.HP);
  IF j < 3 THEN w[j] := hp.val END;
  R.Put(buf, 0); R.Put(buf, 0); R.Put(buf, 0);
  k := 0;
  (* nroff's title begins at the page offset (its lines get it in
     newline, troff's at output), and under gemu it is centred as
     groff does, a character to the right *)
  IF Dev.dev.terminal THEN L.Horiz(O.po) END;
  Part;
  j := 0;
  IF (w[1] # 0) OR (w[2] # 0) THEN
    IF Dev.dev.terminal & N.gemu THEN
      j := N.Quant(Half(E.env.lt + N.hor - w[1]) - w[0], N.hor)
    ELSE
      j := N.Quant(Half(E.env.lt - w[1]) - w[0], N.hor)
    END;
    L.Horiz(j)
  END;
  Part;
  IF w[2] # 0 THEN
    L.Horiz(E.env.lt - w[0] - w[1] - w[2] - j);
    Part
  END;
  L.Newline(FALSE);
  IF L.Place() > O.dip.hnl THEN O.dip.hnl := L.Place() END
END CaseTl;

(* caseunformat's loop: a diversion's text t[0..n-1] as text again,
   its spaces as they were before adjusting, its motions of adjusting,
   line spacing and letter spacing gone, and a line ended by a hyphen
   of hyphenation (HYPHED after it) joined to the next, without the
   hyphen or the newline. .asciify also takes away each character's
   font and size. As in the C, the test for the line's end is of c,
   the character before this one, as the last pass left it. *)
PROCEDURE Unformat(VAR t: ARRAY OF C.Tchar; n: INTEGER; VAR d: Ma.Def);
VAR j, f, k: INTEGER; c: C.Tchar; noout, skip: BOOLEAN; lig: Ma.Codes;
BEGIN
  c := 0; noout := FALSE; j := 0;
  WHILE j < n DO
    IF ~C.IsMot(c) & (C.Cbits(c) = Nl) THEN noout := FALSE
    ELSIF (j + 1 < n) & C.IsXFunc(t[j+1], C.Hyphed) THEN noout := TRUE
    END;
    c := t[j]; skip := FALSE;
    (* .asciify's .char characters (charout): Phase 7.7 *)
    IF C.IsAdjSpc(c) THEN
      IF C.Cbits(c) = C.WordSp THEN c := C.SetCbits(c, ORD(" ")) END;
      c := C.Without(c, C.AdjBit)
    ELSIF (c = C.WordSp) OR (c = C.Flss) THEN
      INC(j); skip := TRUE  (* and the motion after it *)
    ELSIF C.Cbits(c) = C.XFunc THEN
      f := C.Fbits(c);
      IF f = C.FldMark THEN c := C.Sbits(c); skip := c = 0
      ELSIF (f = C.LetSp) OR (f = C.NLetSp) OR (f = C.LetSh)
          OR (f = C.NLetSh) OR (f = C.Indent) THEN
        skip := TRUE
      END
    ELSIF C.IsAdjMot(c) THEN skip := TRUE
    ELSIF C.Cbits(c) = C.Presc THEN
      IF ~noout THEN Ma.Put(d, Ma.eschar); Ma.Put(d, ORD("e")) END;
      skip := TRUE
    END;
    IF ~skip THEN
      IF asciify & ~C.IsMot(c) & (C.Cbits(c) # C.Slant) THEN
        lig := NIL;
        IF C.IsLig(c) & (Ma.ligature # NIL) THEN
          lig := Ma.ligature(C.Fbits(c), C.Cbits(c))
        END;
        IF lig # NIL THEN  (* a ligature as its letters (lgrevtab) *)
          k := 0;
          WHILE lig[k] # 0 DO
            IF ~noout THEN Ma.Put(d, lig[k]) END;
            INC(k)
          END;
          skip := TRUE
        ELSE
          c := C.Cbits(c)
        END
      END
    END;
    IF ~skip THEN
      (* .trin's character back for the one it made. The C reads
         trintab[c] of \/ (SLANT) too, with its font and size, past the
         table (decision 11): here only a code in the table is. *)
      IF asciify & ~C.IsMot(c) & (FT.trintab # NIL) & (c >= 0)
          & (c < LEN(FT.trintab^))
          & (FT.trintab[C.Cbits(c)] # 0) THEN
        c := FT.trintab[C.Cbits(c)]
      END;
      IF ~noout THEN Ma.Put(d, c) END
    END;
    INC(j)
  END
END Unformat;

(* caseunformat: .unformat name, or .asciify name if ascii *)
PROCEDURE Unformat0(ascii: BOOLEAN);
VAR i: INTEGER;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  i := I.Getrq({});
  IF i # 0 THEN asciify := ascii; Ma.Rewrite(i, Unformat) END
END Unformat0;

PROCEDURE CaseUnformat; BEGIN Unformat0(FALSE) END CaseUnformat;
PROCEDURE CaseAsciify; BEGIN Unformat0(TRUE) END CaseAsciify;

(* casedt: .dt [n m], the diversion's trap: m at depth n, or none *)
PROCEDURE CaseDt;
BEGIN
  INC(I.lgf);
  O.dip.dimac := 0; O.dip.ditrap := 0; O.dip.ditf := FALSE;
  IF I.Skip(FALSE) THEN END;
  O.dip.ditrap := N.Vnumb0();
  IF N.nonumb THEN RETURN END;
  IF I.Skip(FALSE) THEN END;
  O.dip.dimac := I.Getrq({0})
END CaseDt;

(* \n(.z: the name of the diversion being made, empty if none *)
PROCEDURE RegZ(VAR v: R.Value);
VAR s: Nm.String;
BEGIN
  s := Nm.Name(O.dip.curd); v.kind := R.Text; R.PutString(v.text, s^)
END RegZ;

PROCEDURE RegDilev(VAR v: R.Value); BEGIN v.i := Cp.dilev END RegDilev;

PROCEDURE Init*;
BEGIN
  T.Set("di", CaseDi); T.Set("da", CaseDa); T.Set("box", CaseBox);
  T.Set("boxa", CaseBoxa); T.Set("dt", CaseDt);
  T.Set("tl", CaseTl); T.Set("unformat", CaseUnformat);
  T.Set("asciify", CaseAsciify);
  R.Enter(".z", RegZ); R.Enter(".dilev", RegDilev);
  T.Set("pl", CasePl); T.Set("pn", CasePn); T.Set("bp", CaseBp);
  T.Set("ne", CaseNe); T.Set("sv", CaseSv); T.Set("os", CaseOs);
  T.Set("mk", CaseMk); T.Set("rt", CaseRt); T.Set("rs", CaseRs);
  T.Set("ns", CaseNs); T.Set("wh", CaseWh); T.Set("ch", CaseCh);
  T.Set("dwh", CaseDwh); T.Set("dch", CaseDch); T.Set("vpt", CaseVpt)
END Init;

BEGIN
  sv := 0
END TroffPage.

MODULE TroffLine;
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

(* TroffLine: troff's output lines and pages. From n7.c: tbreak, text
   (as far as no-fill text), nofill, callsp, ckul, storeline, newline
   (without its traps), chkpn, findt, findt1, eject, horiz, adjbit,
   sethtdp, leftend and setrhang (without .lhang's and .rhang's
   tables); n5.c: casesp, casenf, casefi, casels, casefl, and .br
   (tbreak); n4.c's registers .v .p .t .o .l .i .n .a .h .d .u .L .P
   .vpt .pn .int .ns; n2.c's done and done1, as TroffInput's hooks.
   CDDL, as they are.

   Not here yet, each with the chunk or phase that brings it: filled
   text (getword, movword, the adjusting in text, Phase 7.5, chunk 3),
   the paragraphs (parfmt, pgchars), .nm's numbers (donum), .blm
   (blmac), the traps (newline's after nl2, .wh, .ch, .dt, .it), the
   diversions (dip # d: Phase 7.6), .lhang and .rhang, .char's
   characters in the letter spacing, -s's stops (dostop) and -o's
   list, which is only pnlist's first -1 so far.

   storeline's "Line overflow." is the C's message when realloc fails,
   which here would halt; it is left out. *)

IMPORT C := TroffChars, I := TroffInput, N := TroffNum, R := TroffRegs,
  E := TroffEnv, Es := TroffEscapes, W := TroffWidth, T := TroffMain,
  Cond := TroffCond, Msg := TroffMsg, O := TroffOut;

CONST
  LnSize = 680;  (* LNSIZE: line's first size *)
  LaFact = 10000;  (* LAFACT *)
  NPN = 20;  (* the numbers in -o's list *)
  PnEnd = -32767;  (* the list's end *)
  Nl = 10;

TYPE
  Tchar = C.Tchar;
  Tchars = E.Tchars;

VAR
  pl*: INTEGER;  (* the page length: .pl's *)
  vpt*: INTEGER;  (* the traps are sprung (.vpt): 1, 0, or -1 once a
    page was ejected with them off *)
  ejf: INTEGER;  (* a page is to end: eject's *)
  ejl: INTEGER;  (* the tail_cnt of the frame it ends at *)
  trap*: BOOLEAN;  (* a trap was sprung *)
  brflg: INTEGER;  (* the break's kind: 1 adjusts, 2 is no-fill's *)
  totout: INTEGER;  (* the lines output since the last unadjusted one *)
  pfrom, pto: INTEGER;  (* the pages to print, -o's *)
  pnlist: ARRAY NPN OF INTEGER;
  pnp: INTEGER;  (* in pnlist *)
  npn*: INTEGER;  (* the next page's number, .pn's *)
  npnflg*: BOOLEAN;  (* and it is set *)
  nofeed*: BOOLEAN;  (* no trailer at the end (-q's kin) *)
  chompend: BOOLEAN;  (* .chomp's line was joined: nofill starts no new
    line *)
  over: BOOLEAN;  (* line overflowed: storeline's *)
  sfont*: INTEGER;  (* the font before .ul and .cu *)

(* C's /, toward 0 *)
PROCEDURE CDiv(a, b: INTEGER): INTEGER;
BEGIN
  IF (a >= 0) = (b > 0) THEN RETURN ABS(a) DIV ABS(b)
  ELSE RETURN -(ABS(a) DIV ABS(b))
  END
END CDiv;

(* numtab[NL].val *)
PROCEDURE NL(): INTEGER;
VAR r: R.Reg;
BEGIN
  r := R.Get(R.NL); RETURN r.val
END NL;

PROCEDURE SetNL(v: INTEGER);
VAR r: R.Reg;
BEGIN
  r := R.Get(R.NL); r.val := v
END SetNL;

PROCEDURE AddHP(v: INTEGER);
VAR r: R.Reg;
BEGIN
  r := R.Get(R.HP); INC(r.val, v)
END AddHP;

(* horiz: a horizontal motion of i output *)
PROCEDURE Horiz(i: INTEGER);
BEGIN
  N.vflag := 0;
  IF i # 0 THEN O.Pchar(Es.Makem(i)) END
END Horiz;

(* adjbit: c marked as a space adjusted, a plain one as a word space *)
PROCEDURE AdjBit(c: Tchar): Tchar;
BEGIN
  IF C.Cbits(c) = ORD(" ") THEN c := C.SetCbits(c, C.WordSp) END;
  RETURN C.With(c, C.AdjBit)
END AdjBit;

(* sethtdp: the line's height and depth, after the width of a
   character *)
PROCEDURE Sethtdp;
BEGIN
  E.env.cht := W.lastrst;
  IF E.env.cht > E.env.maxcht THEN E.env.maxcht := E.env.cht END;
  E.env.cdp := -W.lastrsb;
  IF E.env.cdp > E.env.maxcdp THEN E.env.maxcdp := E.env.cdp END
END Sethtdp;

(* storeline: c, w wide, put in the line *)
PROCEDURE Storeline(c: Tchar; w: INTEGER);
VAR k: Tchars; j: INTEGER;
BEGIN
  IF (E.env.linep = E.Nil) OR (E.env.linep >= E.env.lnsize - 4) THEN
    IF over THEN RETURN END;
    IF E.env.lnsize # 0 THEN INC(E.env.lnsize, 100)
    ELSE E.env.lnsize := LnSize
    END;
    NEW(k, E.env.lnsize);
    IF E.env.linep = E.Nil THEN E.env.linep := 0
    ELSE
      FOR j := 0 TO E.env.linep - 1 DO k[j] := E.env.line[j] END
    END;
    E.env.line := k
  END;
  IF w = -1 THEN
    W.minflg := (E.env.minspsz # 0) & (E.env.ad # 0) & (E.env.admod = 0);
    w := W.Width(c)
  END;
  INC(E.env.ne, w);
  DEC(E.env.nel, w);
  E.env.line[E.env.linep] := c; INC(E.env.linep);
  INC(E.env.nc)
END Storeline;

(* setlhang: a left-hanging character's motion; .lhang's table is not
   here yet *)
PROCEDURE Setlhang(c: Tchar);
END Setlhang;

(* setrhang: the line's end, less the last character's track and its
   kerning with a space (and its hang, with .rhang, not here yet) *)
PROCEDURE Setrhang;
VAR j: INTEGER; c: Tchar;
BEGIN
  IF E.env.nc > 0 THEN
    c := 0;
    j := E.env.nc - 1;
    WHILE j >= 0 DO
      c := E.env.line[j];
      IF c # C.Imp THEN j := -1 ELSE DEC(j) END
    END;
    j := W.Width(c);
    j := W.lasttrack;
    INC(j, W.KernAdjust(c, C.SetSfbits(ORD(" "), C.Sfbits(c))));
    DEC(E.env.ne, j);
    INC(E.env.nel, j)
  END
END Setrhang;

(* leftend: .lpfx's prefix stored at the line's start, if dolpfx, and
   c's hang, if hang *)
PROCEDURE Leftend(c: Tchar; hang, dolpfx: BOOLEAN);
VAR k, w: INTEGER;
BEGIN
  IF dolpfx & (E.env.lpfx # NIL) & (E.env.lpfx[0] # 0) THEN
    IF hang THEN Setlhang(E.env.lpfx[0]) END;
    k := 0;
    WHILE (k < LEN(E.env.lpfx^)) & (E.env.lpfx[k] # 0) DO
      w := W.Width(E.env.lpfx[k]);
      IF k > 0 THEN INC(w, W.KernAdjust(E.env.lpfx[k - 1], E.env.lpfx[k])) END;
      Storeline(E.env.lpfx[k], w);
      INC(k)
    END;
    IF k > 0 THEN
      w := W.KernAdjust(E.env.lpfx[k - 1], c);
      DEC(E.env.nel, w);
      INC(E.env.ne, w)
    END
  ELSIF hang THEN Setlhang(c)
  END
END Leftend;

(* ckul: .ul's and .it's count of lines, one less *)
PROCEDURE Ckul;
BEGIN
  IF E.env.ul # 0 THEN
    DEC(E.env.ul);
    IF E.env.ul = 0 THEN
      E.env.cu := 0; E.env.font := sfont; W.Mchbits
    END
  END;
  IF (E.env.it # 0) & (E.env.pglines = 0)
      & ((E.env.itc = 0) OR (E.env.pendw = E.Nil) & (E.env.pendnf = 0))
  THEN
    DEC(E.env.it);
    IF (E.env.it = 0) & (E.env.itmac # 0) THEN
      IF I.Control(E.env.itmac, FALSE) THEN END
    END
  END
END Ckul;

(* The page *)

(* findt: the distance from a to the next trap, or the page's end *)
PROCEDURE Findt(a: INTEGER): INTEGER;
VAR k: INTEGER;
BEGIN
  k := MAX(INTEGER);  (* the traps: not here yet *)
  IF pl - a < k THEN k := pl - a END;
  RETURN k
END Findt;

(* findt1: the distance to the next trap from where the page is *)
PROCEDURE Findt1(): INTEGER;
BEGIN
  RETURN Findt(NL())
END Findt1;

(* chkpn: the next pages to print, from -o's list *)
PROCEDURE Chkpn;
BEGIN
  IF pnp < NPN THEN pto := pnlist[pnp]; INC(pnp) ELSE pto := PnEnd END;
  IF pto >= 0 THEN pfrom := pto ELSE pfrom := -pto END;
  IF pto = PnEnd THEN
    O.Flusho;
    I.EndLastPage(0);
    IF I.abandoned THEN RETURN END
  END;
  IF pto < 0 THEN
    pto := -pto;
    INC(O.print);
    pfrom := 0
  END
END Chkpn;

(* newline: the line output, and the place on the page moved past it
   (a FALSE); a new page begun if it is at its end, or if a is TRUE *)
PROCEDURE Newline*(a: BOOLEAN);
VAR j, nlss, opn: INTEGER; pn: R.Reg;
BEGIN
  IF ~a THEN
    (* dip # d: the diversions, Phase 7.6 *)
    j := E.env.lss;
    IF I.flss # 0 THEN E.env.lss := SHORT(I.flss) END;
    nlss := O.dip.alss + O.dip.blss + E.env.lss;
    SetNL(NL() + nlss);
    IF O.ascii THEN O.dip.alss := 0; O.dip.blss := 0 END;
    O.Pchar1(Nl);
    I.flss := 0;
    E.env.lss := j;
    a := (vpt # 0) & (NL() >= pl)
  END;
  IF a THEN
    (* nl1: a new page *)
    ejf := 0; O.dip.hnl := 0; SetNL(0);
    ejl := I.frame.tailCnt;
    IF (I.donef # 0)
        OR I.ndone & (E.env.pgchars # 0) & (E.env.pglines = 0) THEN
      IF (E.env.nc = 0) & (E.env.wch = 0) & (E.env.pglines = 0)
          OR I.ndone THEN
        I.EndLastPage(0);
        IF I.abandoned THEN RETURN END
      END;
      I.ndone := TRUE;
      I.donef := 0;
      IF I.frame = I.stk THEN I.nflush := TRUE END
    END;
    pn := R.Get(R.PN);
    opn := pn.val;
    INC(pn.val);
    IF npnflg THEN
      pn.val := npn;
      npn := 0; npnflg := FALSE
    END;
    R.Watched(pn);
    LOOP  (* nlpn *)
      IF pn.val = pfrom THEN
        INC(O.print);
        pfrom := -1;
        EXIT
      ELSIF opn = pto THEN
        O.print := 0;
        opn := -1;
        Chkpn;
        IF I.abandoned THEN RETURN END
      ELSE EXIT
      END
    END;
    IF O.print # 0 THEN O.NewPage(pn.val) END
    (* -s's stops: not here yet *)
  END;
  (* nl2 *)
  trap := FALSE
  (* nlt: the traps, not here yet *)
END Newline;

(* eject: the page ended, at the frame whose tail_cnt is tailCnt *)
PROCEDURE Eject*(tailCnt: INTEGER);
VAR savlss: INTEGER;
BEGIN
  (* dip # d: Phase 7.6 *)
  IF vpt = 0 THEN
    IF I.donef = 0 THEN
      Msg.Error("page not ejected because traps are disabled");
      RETURN
    END;
    Msg.Error("page forcefully ejected although traps are disabled");
    vpt := -1
  END;
  INC(ejf);
  ejl := tailCnt;
  IF trap THEN RETURN END;
  REPEAT  (* e1 *)
    savlss := E.env.lss;
    E.env.lss := Findt(NL());
    Newline(FALSE);
    IF I.abandoned THEN RETURN END;
    E.env.lss := savlss
  UNTIL (NL() = 0) OR trap
END Eject;

(* Breaks *)

PROCEDURE ^ Text;

(* tbreak: the line output, adjusted if brflg is 1 *)
PROCEDURE Tbreak*;
VAR pad, k, p, resol: INTEGER; j, c: Tchar; cb: INTEGER; minflg: BOOLEAN;

  (* line[q], or 0 past the line's end, as the 0 tbreak puts there *)
  PROCEDURE At(q: INTEGER): Tchar;
  BEGIN
    IF (q >= 0) & (q < E.env.linep) THEN RETURN E.env.line[q] END;
    RETURN 0
  END At;

BEGIN
  trap := FALSE;
  IF E.env.nb # 0 THEN RETURN END;
  IF NL() = -1 THEN Newline(TRUE); RETURN END;  (* dip = d *)
  IF (E.env.nc = 0) & (E.env.pgchars = 0) THEN
    E.SetNel;
    IF E.env.wch = 0 THEN RETURN END
    (* a word waiting: getword and movword, chunk 3 *)
  ELSIF (E.env.pendw # E.Nil) & (brflg = 0) THEN
    (* getword and movword, chunk 3 *)
  ELSIF (brflg = 0) & ODD(E.env.adflg) THEN
    IF ~ODD(E.env.adflg DIV 2) THEN INC(E.env.adflg, 2) END;
    Text;
    RETURN
  END;
  (* the paragraphs (parfmt): not here yet *)
  IF (E.env.minspsz # 0) & (brflg = 0) & (E.env.ad # 0)
      & (E.env.admod = 0) THEN
    INC(E.env.ne, E.env.adspc)
  END;
  IF (E.env.line # NIL) & (E.env.linep >= 0)
      & (E.env.linep < LEN(E.env.line^)) THEN
    E.env.line[E.env.linep] := 0
  END;
  O.dip.nls := 0;
  (* .nm's numbers (donum): not here yet *)
  E.env.lastl := E.env.ne;
  IF brflg # 1 THEN
    totout := 0;
    E.env.hlc := 0
  ELSIF E.env.ad # 0 THEN
    E.env.lastl := E.env.ll - E.env.un + E.env.rhang + E.env.lsplast;
    IF E.env.lastl < E.env.ne THEN E.env.lastl := E.env.ne END
  END;
  IF (E.env.admod # 0) & (E.env.ad # 0) & (brflg # 2) THEN
    E.env.lastl := E.env.ne;
    E.env.adsp := 0; E.env.adrem := 0;
    IF E.env.admod = 1 THEN
      INC(E.env.un, N.Quant(CDiv(E.env.nel, 2), N.hor))
    ELSIF E.env.admod = 2 THEN INC(E.env.un, E.env.nel)
    END
  END;
  minflg := (E.env.minspsz # 0) & (E.env.admod = 0) & (E.env.ad # 0)
    & (brflg = 1) & ODD(E.env.adflg DIV 4);
  INC(totout);
  brflg := 0;
  IF E.env.lastl + E.env.un > O.dip.maxl THEN
    O.dip.maxl := E.env.lastl + E.env.un
  END;
  Horiz(E.env.un);
  IF E.env.un # 0 THEN O.Pchar(Es.MkXFunc(C.Indent, E.env.un)) END;
  resol := N.hor;
  E.env.adrem := CDiv(E.env.adrem, resol) * resol;
  p := 0;
  WHILE E.env.nc > 0 DO
    j := At(p); INC(p);
    cb := C.Cbits(j);
    IF ((cb = ORD(" ")) OR (cb = C.Stretch))
        & ~C.IsZbit(j) & ~C.IsAdjSpc(j) THEN
      (* (xflag && !fi && dilev) also goes to std: the diversions'
         levels, Phase 7.6 *)
      pad := 0;
      IF p > 1 THEN INC(pad, W.KernAdjust(At(p - 2), At(p - 1))) END;
      REPEAT
        IF I.xflag # 0 THEN O.Pchar(AdjBit(j)) END;
        W.minflg := minflg;
        INC(pad, W.Width(j));
        DEC(E.env.nc);
        j := At(p); INC(p);
        cb := C.Cbits(j)
      UNTIL (cb # ORD(" ")) & (cb # C.Stretch);
      INC(pad, W.KernAdjust(At(p - 2), At(p - 1)));
      DEC(p);
      INC(pad, E.env.adsp);
      DEC(E.env.nwd);
      IF E.env.adrem # 0 THEN
        IF E.env.adrem < 0 THEN
          DEC(pad, resol);
          INC(E.env.adrem, resol)
        ELSIF ODD(totout) OR (CDiv(E.env.adrem, resol) >= E.env.nwd) THEN
          INC(pad, resol);
          DEC(E.env.adrem, resol)
        END
      END;
      O.Pchar(C.WordSp);
      Horiz(pad)
    ELSE  (* std *)
      IF ~C.IsMot(j) & C.IsXFunc(j, C.FldMark) THEN DEC(E.env.fldcnt)
      ELSIF (E.env.fldcnt = 0) & (E.env.nc # 0) & ~C.IsMot(j)
          & ~C.IsZbit(j) THEN
        (* .char's characters, in the letter spacing: not here yet *)
        IF (E.env.lspcur # 0) & (cb > ORD(" ")) THEN
          k := CDiv(C.Sbits(j) DIV 2 * E.env.lspcur, LaFact);
          IF k >= 0 THEN c := Es.MkXFunc(C.LetSp, k)
          ELSE c := Es.MkXFunc(C.NLetSp, -k)
          END;
          O.Pchar(c)
        END;
        IF (E.env.lshcur # 0) & (cb > ORD(" ")) THEN
          k := E.env.lshcur;
          IF k >= 0 THEN c := Es.MkXFunc(C.LetSh, k)
          ELSE c := Es.MkXFunc(C.NLetSh, -k)
          END;
          O.Pchar(c)
        END
      END;
      O.Pchar(j);
      DEC(E.env.nc)
    END
  END;
  IF E.env.hlc # 0 THEN O.Pchar(Es.MkXFunc(C.Hyphed, 0)) END;
  IF E.env.ic # 0 THEN
    k := E.env.ll - E.env.un - E.env.lastl + E.env.ics;
    IF k > 0 THEN Horiz(k) END;
    O.Pchar(E.env.ic)
  END;
  IF E.env.icf # 0 THEN INC(E.env.icf) ELSE E.env.ic := 0 END;
  E.env.ne := 0; E.env.nwd := 0;
  E.env.un := E.env.in;
  E.SetNel;
  Newline(FALSE);
  IF I.abandoned THEN RETURN END;
  (* dip = d *)
  IF NL() > O.dip.hnl THEN O.dip.hnl := NL() END;
  k := E.env.ls - 1;
  WHILE (k > 0) & ~trap DO
    Newline(FALSE);
    IF I.abandoned THEN RETURN END;
    DEC(k)
  END;
  E.env.spread := 0;
  E.env.spbits := 0
END Tbreak;

(* casesp: .sp's space, or a's if not 0 *)
PROCEDURE CaseSp*(a: INTEGER);
VAR i, j, savlss: INTEGER;
BEGIN
  Tbreak;
  IF I.abandoned THEN RETURN END;
  IF (O.dip.nls # 0) OR trap THEN RETURN END;
  i := Findt1();
  IF a = 0 THEN
    IF I.Skip(FALSE) THEN END;
    j := N.Vnumb0();
    IF N.nonumb THEN j := E.env.lss END
  ELSE j := a
  END;
  IF j = 0 THEN RETURN END;
  IF i < j THEN j := i END;
  savlss := E.env.lss;
  i := NL();  (* dip = d *)
  IF i + j < 0 THEN j := -i END;
  E.env.lss := j;
  Newline(FALSE);
  IF I.abandoned THEN RETURN END;
  E.env.lss := savlss
END CaseSp;

(* callsp: the space of an empty line, flss's if \x set it *)
PROCEDURE Callsp;
VAR i: INTEGER;
BEGIN
  IF I.flss # 0 THEN i := SHORT(I.flss) ELSE i := E.env.lss END;
  I.flss := 0;
  (* .blm's macro: not here yet *)
  CaseSp(i)
END Callsp;

(* nofill: a line of no-fill text, or .ce's or .rj's *)
PROCEDURE Nofill;
VAR j, k, oev: INTEGER; i, nexti: Tchar;
BEGIN
  IF chompend THEN chompend := FALSE
  ELSIF (E.env.pendnf = 0) & ~Cond.chomp THEN
    over := FALSE;
    Tbreak;
    IF I.abandoned THEN RETURN END;
    IF trap THEN E.env.pendnf := 0; I.nflush := FALSE; RETURN END;
    IF I.nlflg THEN
      I.ch := 0; I.nflush := FALSE;
      Callsp;
      RETURN
    END;
    E.env.adsp := 0; E.env.adrem := 0;
    E.env.nwd := 10000
  END;
  nexti := I.Getch();
  IF I.abandoned THEN RETURN END;
  Leftend(nexti, (E.env.ce = 0) & (E.env.rj = 0) & (E.env.pendnf = 0),
    ~C.IsDi(nexti));
  LOOP
    i := nexti; j := C.Cbits(i);
    IF j = Nl THEN EXIT END;
    IF (E.env.stopch # 0) & Es.IsSame(i, E.env.stopch) THEN EXIT END;
    IF j = E.env.ohc THEN
      nexti := I.Getch()
    ELSIF j = C.Cont THEN
      INC(E.env.pendnf);
      I.nflush := FALSE;
      I.Flushi;
      Ckul;
      RETURN
    ELSE
      j := W.Width(i);
      W.widthp := j;
      Sethtdp;
      AddHP(j);
      Storeline(i, j);
      oev := E.ev;
      nexti := I.Getch();
      IF E.ev = oev THEN
        k := W.KernAdjust(i, nexti);
        INC(E.env.ne, k);
        DEC(E.env.nel, k);
        AddHP(k)
      END
    END;
    IF I.abandoned THEN RETURN END
  END;
  IF Cond.chomp THEN RETURN END;
  IF E.env.ce > 0 THEN
    DEC(E.env.ce);
    k := N.Quant(CDiv(E.env.nel, 2), N.hor);
    IF k > 0 THEN INC(E.env.un, k) END
  END;
  IF E.env.rj > 0 THEN
    DEC(E.env.rj);
    Setrhang;
    IF E.env.nel > 0 THEN INC(E.env.un, E.env.nel) END
  END;
  IF E.env.nc = 0 THEN Storeline(C.Filler, 0) END;
  brflg := 2;
  Tbreak;
  IF I.abandoned THEN RETURN END;
  Ckul;
  E.env.pendnf := 0; I.nflush := FALSE
END Nofill;

(* text: a text line, which begins at TroffInput.ch *)
PROCEDURE Text;
VAR hp: R.Reg;
BEGIN
  (* adflg's 2, the adjusting of a filled line: chunk 3 *)
  E.env.adflg := 0;
  I.nflush := TRUE;
  hp := R.Get(R.HP); hp.val := 0;
  IF NL() = -1 THEN  (* dip = d *)
    Newline(TRUE)
  ELSE
    E.SetNel;
    IF (E.env.ce # 0) OR (E.env.rj # 0) OR (E.env.fi = 0) THEN Nofill
    ELSE
      (* filled text: chunk 3. The line is read past. *)
      I.nflush := FALSE; I.Flushi; I.nflush := FALSE
    END
  END;
  IF I.abandoned THEN RETURN END;
  IF Cond.chomp THEN
    Cond.chomp := FALSE;
    chompend := TRUE
  END
END Text;

(* The requests *)

PROCEDURE CaseBr;
BEGIN
  Tbreak
END CaseBr;

PROCEDURE CaseSp0;
BEGIN
  CaseSp(0)
END CaseSp0;

PROCEDURE CaseFi;
BEGIN
  Tbreak;
  IF I.abandoned THEN RETURN END;
  INC(E.env.fi);
  E.env.pendnf := 0
END CaseFi;

PROCEDURE CaseNf;
BEGIN
  Tbreak;
  IF I.abandoned THEN RETURN END;
  E.env.fi := 0
END CaseNf;

PROCEDURE CaseLs;
VAR i: INTEGER;
BEGIN
  INC(N.noscale);
  IF I.Skip(FALSE) THEN i := E.env.ls1
  ELSE
    i := N.Inumb(E.env.ls);
    IF i < 1 THEN i := 1 END
  END;
  E.env.ls1 := E.env.ls;
  E.env.ls := i;
  N.noscale := 0
END CaseLs;

PROCEDURE CaseFl;
BEGIN
  Tbreak;
  IF I.abandoned THEN RETURN END;
  O.Flusho
END CaseFl;

(* The hooks *)

(* mainloop's: a page to end at a macro's end *)
PROCEDURE EjectDue(tailCnt: INTEGER): BOOLEAN;
BEGIN
  RETURN (O.dip = O.d) & (ejf # 0) & (tailCnt <= ejl)
END EjectDue;

PROCEDURE MainEject;
BEGIN
  trap := FALSE;
  Eject(I.frame.tailCnt)
END MainEject;

PROCEDURE NoEject;
BEGIN
  ejf := 0
END NoEject;

(* getch's: a text's end waits for the page's *)
PROCEDURE EjectWait(tailCnt: INTEGER): BOOLEAN;
BEGIN
  RETURN (ejf # 0) & (tailCnt < ejl) & (O.dip = O.d)
END EjectWait;

(* done's *)
PROCEDURE DoneWords;
BEGIN
  O.dip := O.d;
  (* .wbt's word (wbt) and a word waiting (getword(1)): chunk 3 *)
  E.env.pendnf := 0
END DoneWords;

PROCEDURE DoneBreak;
BEGIN
  IF ejf = 0 THEN Tbreak END
END DoneBreak;

PROCEDURE DoneEject;
BEGIN
  Eject(I.frame.tailCnt)
END DoneEject;

(* done1's *)
PROCEDURE NextPage(): BOOLEAN;
BEGIN
  IF NL() # 0 THEN
    trap := FALSE;
    Eject(I.frame.tailCnt);
    RETURN TRUE
  END;
  RETURN FALSE
END NextPage;

PROCEDURE Trailer(): BOOLEAN;
BEGIN
  IF nofeed THEN
    O.Ptlead; O.Flusho;
    RETURN FALSE
  END;
  O.Pttrailer;
  RETURN TRUE
END Trailer;

(* The registers *)

PROCEDURE RegV(VAR v: R.Value); BEGIN v.i := E.env.lss END RegV;
PROCEDURE RegP(VAR v: R.Value); BEGIN v.i := pl END RegP;
PROCEDURE RegT(VAR v: R.Value); BEGIN v.i := Findt1() END RegT;
PROCEDURE RegO(VAR v: R.Value); BEGIN v.i := O.po END RegO;
PROCEDURE RegL(VAR v: R.Value); BEGIN v.i := E.env.ll END RegL;
PROCEDURE RegI(VAR v: R.Value); BEGIN v.i := E.env.in END RegI;
PROCEDURE RegN(VAR v: R.Value); BEGIN v.i := E.env.lastl END RegN;
PROCEDURE RegA(VAR v: R.Value); BEGIN v.i := O.ralss END RegA;
PROCEDURE RegH(VAR v: R.Value); BEGIN v.i := O.dip.hnl END RegH;
PROCEDURE RegD(VAR v: R.Value); BEGIN v.i := NL() END RegD;  (* dip = d *)
PROCEDURE RegU(VAR v: R.Value); BEGIN v.i := E.env.fi END RegU;
PROCEDURE RegLs(VAR v: R.Value); BEGIN v.i := E.env.ls END RegLs;
PROCEDURE RegVpt(VAR v: R.Value); BEGIN v.i := vpt END RegVpt;
PROCEDURE RegNs(VAR v: R.Value); BEGIN v.i := O.dip.nls END RegNs;

PROCEDURE RegPrint(VAR v: R.Value);
BEGIN
  v.i := O.print
END RegPrint;

PROCEDURE RegPn(VAR v: R.Value);
VAR r: R.Reg;
BEGIN
  r := R.Get(R.PN);
  IF npnflg THEN v.i := npn ELSE v.i := r.val + 1 END
END RegPn;

PROCEDURE RegInt(VAR v: R.Value);
BEGIN
  IF (E.env.ce # 0) OR (E.env.rj # 0) OR (E.env.fi = 0) THEN
    v.i := E.env.pendnf
  ELSIF E.env.pendw # E.Nil THEN v.i := 1
  ELSE v.i := 0
  END
END RegInt;

(* ptinit's page length, the requests, registers and hooks; after
   TroffOut's Init *)
PROCEDURE Init*;
BEGIN
  pl := 11 * N.inch;
  SetNL(-1);  (* init0, init2: no page begun *)
  T.Set("br", CaseBr); T.Set("sp", CaseSp0); T.Set("fi", CaseFi);
  T.Set("nf", CaseNf); T.Set("ls", CaseLs); T.Set("fl", CaseFl);
  R.Enter(".v", RegV); R.Enter(".p", RegP); R.Enter(".t", RegT);
  R.Enter(".o", RegO); R.Enter(".l", RegL); R.Enter(".i", RegI);
  R.Enter(".n", RegN); R.Enter(".a", RegA); R.Enter(".h", RegH);
  R.Enter(".d", RegD); R.Enter(".u", RegU); R.Enter(".L", RegLs);
  R.Enter(".P", RegPrint); R.Enter(".vpt", RegVpt);
  R.Enter(".pn", RegPn); R.Enter(".int", RegInt); R.Enter(".ns", RegNs);
  T.text := Text; T.ejectDue := EjectDue; T.eject := MainEject;
  T.noEject := NoEject;
  I.doneWords := DoneWords; I.doneBreak := DoneBreak;
  I.eject := DoneEject; I.nextPage := NextPage; I.trailer := Trailer;
  I.ejectWait := EjectWait
END Init;

BEGIN
  pl := 0; vpt := 1; ejf := 0; ejl := 0; trap := FALSE; brflg := 0;
  totout := 0; pfrom := 1; pto := 10000;
  pnlist[0] := -1;
  FOR pnp := 1 TO NPN - 1 DO pnlist[pnp] := 0 END;
  pnp := 0; npn := 1; npnflg := FALSE; nofeed := FALSE;
  chompend := FALSE; over := FALSE; sfont := 0
END TroffLine.

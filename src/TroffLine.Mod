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

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* TroffLine: troff's output lines and pages. From n7.c: tbreak, text,
   nofill, callsp, ckul, storeline, newline (its traps, not yet its
   diversions'), chkpn, findn1, findt, _findt, findt1, eject, horiz,
   adjbit, sethtdp, leftend, setlhang and setrhang; n5.c: findn, casesp, casenf, casefi, casels, casefl, and
   .br (tbreak); n4.c's registers .v .p .t .o .l .i .n .a .h .d .u .L
   .P .vpt .pn .int .ns, lss and lsn; n2.c's done and done1, as
   TroffInput's hooks. CDDL, as they are.

   And n7.c's filling: getword, movword, storeword, text, setnel's
   use, .it's count of input lines, and the character classes
   (maybreak, nhychar, the sentence ends), with getlsp, storelsp and
   storelsh.

   And n7.c's donum, .nm's line numbers.

   And n7.c's letter spacing's and shapes' adjusting: letshrink,
   letgrow, their _gr and _rf ways, let_spclen and lspcomp; and
   text's .wsmark and .wswarn, and n5.c's caselsm (lsmac).

   The paragraphs set at once (.ad p, .padj) are TroffPara's, through
   the hooks parword and parfmt; tbreak sets one going, and getword
   and storeword keep the penalties (\j, \J) and .padj's stretches.

   Not here yet, each with the chunk or phase that brings it: .wbt's
   word at the end (Phase 7.6, chunk 4), and .char's characters in the
   letter spacing.

   storeline's "Line overflow." is the C's message when realloc fails,
   which here would halt; it is left out. *)

IMPORT SYSTEM, RoffDiag, RoffReals, C := TroffChars, Dev := TroffDev, I := TroffInput,
  N := TroffNum, R := TroffRegs, E := TroffEnv, Es := TroffEscapes,
  W := TroffWidth, F := TroffFonts, T := TroffMain, Cond := TroffCond,
  Msg := TroffMsg, O := TroffOut, Hy := TroffHyph, Cp := TroffCopy,
  Ma := TroffMacros, Lg := TroffLig,
  CT := TroffCharTab, FT := TroffFontTab, Pic := TroffPic;

CONST
  LnSize = 680;  (* LNSIZE: line's first size *)
  WdSize = 540;  (* WDSIZE: word's first size *)
  LaFact = 10000;  (* LAFACT *)
  NPN* = 20;  (* the numbers in -o's list *)
  PnEnd* = -32767;  (* the list's end *)
  Nl = 10;
  InfPenalty = 1000000000;  (* INFPENALTY *)
  PenalSet* = 40000000H;  (* in wdpenal: a \j's penalty, the C's
    0x80000000; sbits are 23 bits, so it stays apart *)

TYPE
  Tchar = C.Tchar;
  Tchars = E.Tchars;

VAR
  lvmot: INTEGER;  (* nroff's: the vertical motions stored in the line
    since the last newline, the C's lvmot *)
  getText*: PROCEDURE (): C.Tchar;  (* GETCH: the reads of text,
    getword's and nofill's, getch on the typesetter and nroff's gettch
    (TroffTerminal), which underlines only letters and digits *)
  pl*: INTEGER;  (* the page length: .pl's *)
  defaultpl*: INTEGER;  (* .papersize's length, .pl's default if not 0 *)
  vpt*: INTEGER;  (* the traps are sprung (.vpt): 1, 0, or -1 once a
    page was ejected with them off *)
  ejf: INTEGER;  (* a page is to end: eject's *)
  ejl: INTEGER;  (* the tail_cnt of the frame it ends at *)
  trap*: BOOLEAN;  (* a trap was sprung *)
  padj*: INTEGER;  (* .padj's: the paragraphs set at once, troff's,
    not the environment's *)
  brflg: INTEGER;  (* the break's kind: 1 adjusts, 2 is no-fill's *)
  totout: INTEGER;  (* the lines output since the last unadjusted one *)
  pfrom, pto: INTEGER;  (* the pages to print, -o's *)
  pnlist: ARRAY NPN OF INTEGER;
  pnp: INTEGER;  (* in pnlist *)
  npn*: INTEGER;  (* the next page's number, .pn's *)
  npnflg*: BOOLEAN;  (* and it is set: TRUE at first, as in the C, so
    the first page is npn whatever % is *)
  nofeed*: BOOLEAN;  (* no trailer at the end, nor at -s's stops (-a,
    -f) *)
  stop*: INTEGER;  (* -s: stop after so many pages, or 0 *)
  dpn: INTEGER;  (* the pages since the last stop *)
  blmac: INTEGER;  (* .blm's macro, called for an empty line, or 0 *)
  lsmac: INTEGER;  (* .lsm's, called for a line begun with spaces, or 0 *)
  wsbin: Tchar;  (* .wsmark's or .wswarn's bin for the line being broken,
    or 0: the C puts it in .mc's ic, where it stayed under .mc, on lines
    it didn't describe and in place of .mc's own character, an upstream
    bug fixed (the user's #1b): tbreak puts it in place of ic for its
    line only *)
  parword*: PROCEDURE;  (* .ad p's and .padj's: the word put in the
    paragraph (TroffPara's) *)
  parfmt*: PROCEDURE;  (* and the paragraph set and output *)
  chompend: BOOLEAN;  (* .chomp's line was joined: nofill starts no new
    line *)
  over: BOOLEAN;  (* line overflowed: storeline's *)
  sfont*: INTEGER;  (* the font before .ul and .cu *)
  spreadwarn*: BOOLEAN;  (* .spreadwarn's: warn of wide spaces *)
  spreadlimit*: INTEGER;  (* and how wide *)
  spcnt: INTEGER;  (* the spaces that begin a line: text's *)
  glss, lsn: INTEGER;  (* their width and number: \n[lss], \n[lsn] *)
  hyp*: INTEGER;  (* in E.env.hyptr *)
  nhyp*: INTEGER;  (* the hyphen points movword has put in the line *)

(* C's /, toward 0 *)
PROCEDURE CDiv(a, b: INTEGER): INTEGER;
BEGIN
  IF (a >= 0) = (b > 0) THEN RETURN ABS(a) DIV ABS(b)
  ELSE RETURN -(ABS(a) DIV ABS(b))
  END
END CDiv;

(* C's %, its sign a's *)
PROCEDURE Rem(a, b: INTEGER): INTEGER;
BEGIN
  RETURN a - CDiv(a, b) * b
END Rem;

(* numtab[NL].val *)
PROCEDURE NL*(): INTEGER;
VAR r: R.Reg;
BEGIN
  r := R.Get(R.NL); RETURN r.val
END NL;

PROCEDURE SetNL*(v: INTEGER);
VAR r: R.Reg;
BEGIN
  r := R.Get(R.NL); r.val := v
END SetNL;

(* where the output is: the depth of the diversion being made, or the
   place on the page *)
PROCEDURE Place*(): INTEGER;
BEGIN
  IF O.dip # O.d THEN RETURN O.dip.dnl ELSE RETURN NL() END
END Place;

PROCEDURE AddHP(v: INTEGER);
VAR r: R.Reg;
BEGIN
  r := R.Get(R.HP); INC(r.val, v)
END AddHP;

(* horiz: a horizontal motion of i output *)
PROCEDURE Horiz*(i: INTEGER);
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
PROCEDURE Storeline*(c: Tchar; w: INTEGER);
VAR k: Tchars; j: INTEGER; nl: R.Reg;
BEGIN
  IF Dev.dev.terminal & C.IsMot(c) & C.IsVMot(c) THEN
    (* nroff's: the line's vertical motions summed, for newline to
       undo; the basic motion bits, as the C's c & BMBITS *)
    IF C.IsNMot(c) THEN DEC(lvmot, C.AbsMot(c) MOD 200000H)
    ELSE INC(lvmot, C.AbsMot(c) MOD 200000H)
    END
  ELSIF Pic.ndraw & ~C.IsMot(c) & (C.Cbits(c) < 10000H) THEN
    nl := R.Get(R.NL);
    Pic.Store(c, nl.val + lvmot, O.po + E.env.in + E.env.ne)
  END;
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
    w := Dev.dev.Width(c)
  END;
  INC(E.env.ne, w);
  DEC(E.env.nel, w);
  E.env.line[E.env.linep] := c; INC(E.env.linep);
  INC(E.env.nc)
END Storeline;

(* setlhang: c hung into the left margin by its .lhang, a motion put
   before it *)
PROCEDURE Setlhang(c: Tchar);
VAR k, w: INTEGER;
BEGIN
  IF Dev.dev.terminal THEN RETURN END;  (* nroff's: none *)
  IF ~C.IsMot(c) & (C.Cbits(c) # C.Slant) & (C.Cbits(c) # C.XFunc) THEN
    k := F.Single(F.pos[C.Fbits(c)].lhang, C.Cbits(c));
    IF k # 0 THEN
      w := Dev.dev.Width(c);  (* sets xpts *)
      k := W.Hang(k);
      DEC(E.env.nel, k);
      Storeline(Es.Makem(k), 0)
    END
  END
END Setlhang;

(* setrhang: the line's end, less the last character's track and its
   kerning with a space, and its .rhang, if the line isn't centered *)
PROCEDURE Setrhang;
VAR j, k: INTEGER; c: Tchar;
BEGIN
  IF Dev.dev.terminal THEN RETURN END;  (* nroff's: none *)
  IF E.env.nc > 0 THEN
    c := 0;
    j := E.env.nc - 1;
    WHILE j >= 0 DO
      c := E.env.line[j];
      IF c # C.Imp THEN j := -1 ELSE DEC(j) END
    END;
    j := Dev.dev.Width(c);
    j := W.lasttrack;
    INC(j, Dev.dev.KernAdjust(c, C.SetSfbits(ORD(" "), C.Sfbits(c))));
    IF (E.env.admod # 1) & ~C.IsMot(c) THEN
      k := F.Single(F.pos[W.xfont].rhang, C.Cbits(c));
      IF k # 0 THEN
        E.env.rhang := W.Hang(k);
        INC(j, E.env.rhang)
      END
    END;
    DEC(E.env.ne, j);
    INC(E.env.nel, j)
  END
END Setrhang;

(* leftend: .lpfx's prefix stored at the line's start, if dolpfx, and
   c's hang, if hang *)
PROCEDURE Leftend*(c: Tchar; hang, dolpfx: BOOLEAN);
VAR k, w: INTEGER;
BEGIN
  IF dolpfx & (E.env.lpfx # NIL) & (E.env.lpfx[0] # 0) THEN
    IF hang THEN Setlhang(E.env.lpfx[0]) END;
    k := 0;
    WHILE (k < LEN(E.env.lpfx^)) & (E.env.lpfx[k] # 0) DO
      w := Dev.dev.Width(E.env.lpfx[k]);
      IF k > 0 THEN INC(w, Dev.dev.KernAdjust(E.env.lpfx[k - 1], E.env.lpfx[k])) END;
      Storeline(E.env.lpfx[k], w);
      INC(k)
    END;
    IF k > 0 THEN
      w := Dev.dev.KernAdjust(E.env.lpfx[k - 1], c);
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
      E.env.cu := 0; E.env.font := sfont; Dev.dev.Mchbits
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

(* _findt: Findt's, and newline's with maydi FALSE, so that a
   diversion's .dt trap is not counted *)
PROCEDURE Findt0(dp: O.Div; a: INTEGER; maydi: BOOLEAN): INTEGER;
VAR i, j, k: INTEGER;
BEGIN
  k := MAX(INTEGER);
  IF (O.dip # O.d) & maydi THEN
    i := O.dip.ditrap - a;
    IF (O.dip.dimac # 0) & (i > 0) THEN k := i END
  END;
  FOR i := 0 TO O.NTrap - 1 DO
    IF dp.mlist[i] # 0 THEN
      j := dp.nlist[i];
      IF (j < 0) & (dp = O.d) THEN INC(j, pl) END;
      DEC(j, a);
      IF (j > 0) & (j < k) THEN k := j END
    END
  END;
  IF (dp = O.d) & (pl - a < k) THEN k := pl - a END;
  RETURN k
END Findt0;

(* findt: the distance from a to the next trap of dp, or to the page's
   end *)
PROCEDURE Findt*(dp: O.Div; a: INTEGER): INTEGER;
BEGIN
  RETURN Findt0(dp, a, TRUE)
END Findt;

(* findt1: the distance to the next trap from where the page, or the
   diversion, is *)
PROCEDURE Findt1*(): INTEGER;
BEGIN
  RETURN Findt(O.dip, Place())
END Findt1;

(* findn: the trap of dp planted at i, or NTrap *)
PROCEDURE Findn*(dp: O.Div; i: INTEGER): INTEGER;
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE (k < O.NTrap) & ~((dp.nlist[k] = i) & (dp.mlist[k] # 0)) DO
    INC(k)
  END;
  RETURN k
END Findn;

(* findn1: the trap of dp at a, a page's traps planted from its foot
   counted from its top, or NTrap *)
PROCEDURE Findn1(dp: O.Div; a: INTEGER): INTEGER;
VAR i, j: INTEGER;
BEGIN
  i := 0;
  LOOP
    IF i = O.NTrap THEN EXIT END;
    IF dp.mlist[i] # 0 THEN
      j := dp.nlist[i];
      IF (j < 0) & (dp = O.d) THEN INC(j, pl) END;
      IF j = a THEN EXIT END
    END;
    INC(i)
  END;
  RETURN i
END Findn1;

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

(* the end of getpn (n1.c): -o's list, ended by PnEnd, made the pages
   to print. Called once the output is set up (O.Init), which sets
   print to 1. *)
PROCEDURE SetPages*(list-: ARRAY OF INTEGER);
VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE (k < NPN) & (k < LEN(list)) DO pnlist[k] := list[k]; INC(k) END;
  O.print := 0; pnp := 0;
  IF pnlist[0] # PnEnd THEN Chkpn END
END SetPages;

(* newline: the line output, and the place on the page moved past it
   (a FALSE); a new page begun if it is at its end, or if a is TRUE *)
PROCEDURE Newline*(a: BOOLEAN);
VAR i, j, nl, nlss, opn: INTEGER; pn: R.Reg;
BEGIN
  IF lvmot # 0 THEN
    (* nroff's: back to the line's baseline, from where its vertical
       motions left it (lvmot is only nroff's) *)
    IF lvmot < 0 THEN O.Pchar1(C.With(C.With(C.SAbsMot(-lvmot), C.Mot), C.VMot))
    ELSE O.Pchar1(C.With(C.With(C.With(C.SAbsMot(lvmot), C.Mot), C.VMot), C.NMot))
    END;
    lvmot := 0
  END;
  nlss := 0;
  IF ~a & (O.dip # O.d) THEN
    (* Into the diversion go the line's spaces, each as an FLSS, its
       space and a newline, which read back are the space flss *)
    j := E.env.lss;
    O.Pchar1(C.Flss);
    IF I.flss # 0 THEN E.env.lss := SHORT(I.flss) END;
    i := E.env.lss + O.dip.blss; nlss := i;
    INC(O.dip.dnl, i);
    O.Pchar1(i);
    O.Pchar1(Nl);
    E.env.lss := j;
    O.dip.blss := 0; I.flss := 0;
    IF O.dip.alss # 0 THEN
      O.Pchar1(C.Flss);
      O.Pchar1(O.dip.alss);
      O.Pchar1(Nl);
      INC(O.dip.dnl, O.dip.alss);
      INC(nlss, O.dip.alss);
      O.dip.alss := 0
    END;
    (* .dt's trap, sprung once; trap is left as it was if not *)
    IF (vpt > 0) & (O.dip.ditrap # 0) & ~O.dip.ditf
        & (O.dip.dnl >= O.dip.ditrap) & (O.dip.dimac # 0) THEN
      IF I.Control(O.dip.dimac, FALSE) THEN
        trap := TRUE; O.dip.ditf := TRUE
      END
    END
  ELSIF ~a THEN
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
    IF O.print # 0 THEN Dev.dev.NewPage(pn.val) END;
    IF (stop # 0) & (O.print # 0) THEN
      INC(dpn);
      IF dpn >= stop THEN dpn := 0; Dev.dev.Dostop(nofeed) END
    END
  END;
  IF O.dip = O.d THEN (* nl2 *) trap := FALSE END;
  (* nlt: the trap at the line's new place, or passed by its space *)
  nl := Place();
  IF vpt <= 0 THEN (* no traps *)
  ELSIF nl = 0 THEN
    j := Findn(O.dip, 0);
    IF j # O.NTrap THEN
      IF I.Control(O.dip.mlist[j], FALSE) THEN trap := TRUE END
    END
  ELSE
    i := Findt0(O.dip, nl - nlss, FALSE);
    IF i <= nlss THEN
      j := Findn1(O.dip, nl - nlss + i);
      IF j = O.NTrap THEN
        O.Flusho;
        Msg.Error("Trap botch.");
        I.EndOutput(-5);
        RETURN
      END;
      IF I.Control(O.dip.mlist[j], FALSE) THEN trap := TRUE END
    END
  END;
  (* \P's macros, the last first, once the line is on the page *)
  IF (O.nolt > 0) & (O.dip = O.d) THEN
    FOR i := O.nolt - 1 TO 0 BY -1 DO
      IF I.Control(O.olt[i], FALSE) THEN trap := TRUE END
    END;
    O.nolt := 0; O.olt := NIL
  END
END Newline;

(* eject: the page ended, at the frame whose tail_cnt is tailCnt *)
PROCEDURE Eject*(tailCnt: INTEGER);
VAR savlss: INTEGER;
BEGIN
  IF Pic.ndraw THEN Pic.Npic(FALSE) END;
  IF O.dip # O.d THEN RETURN END;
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
    E.env.lss := Findt(O.d, NL());
    Newline(FALSE);
    IF I.abandoned THEN RETURN END;
    E.env.lss := savlss
  UNTIL (NL() = 0) OR trap
END Eject;

(* Words: getword, storeword and movword, with maybreak, nhychar,
   ishyp, and the letter spacing's sums (storelsp, storelsh) *)

(* t's bits and u's *)
PROCEDURE Or*(t, u: Tchar): Tchar;
BEGIN
  RETURN SYSTEM.VAL(Tchar, SYSTEM.VAL(SYSTEM.SET64, t)
    + SYSTEM.VAL(SYSTEM.SET64, u))
END Or;

(* sfmask: t's size and font alone (a .char's character's, those of
   the character it stands for), or the environment's (chbits) if it
   has none, or is XFUNC or SLANT *)
PROCEDURE Sfmask*(t: Tchar): Tchar;
BEGIN
  t := CT.Ch(t);
  IF (t = C.XFunc) OR (t = C.Slant) OR (C.Sfbits(t) = 0) THEN
    RETURN E.env.chbits
  END;
  RETURN C.SetSfbits(0, C.Sfbits(t))
END Sfmask;

(* line[q], or 0 where the line has nothing *)
PROCEDURE LineAt(q: INTEGER): Tchar;
BEGIN
  IF (E.env.line # NIL) & (q >= 0) & (q < LEN(E.env.line^)) THEN
    RETURN E.env.line[q]
  END;
  RETURN 0
END LineAt;

PROCEDURE PutLine(q: INTEGER; c: Tchar);
BEGIN
  IF (E.env.line # NIL) & (q >= 0) & (q < LEN(E.env.line^)) THEN
    E.env.line[q] := c
  END
END PutLine;

(* word[q], or 0 where the word has nothing *)
PROCEDURE WordAt*(q: INTEGER): Tchar;
BEGIN
  IF (E.env.word # NIL) & (q >= 0) & (q < LEN(E.env.word^)) THEN
    RETURN E.env.word[q]
  END;
  RETURN 0
END WordAt;

PROCEDURE PutWord(q: INTEGER; c: Tchar);
BEGIN
  IF (E.env.word # NIL) & (q >= 0) & (q < LEN(E.env.word^)) THEN
    E.env.word[q] := c
  END
END PutWord;

(* adflg with the bits b set *)
PROCEDURE SetAdflg(b: SET);
BEGIN
  E.env.adflg := ORD(SYSTEM.VAL(SET, E.env.adflg) + b)
END SetAdflg;

PROCEDURE ClearAdflg(b: SET);
BEGIN
  E.env.adflg := ORD(SYSTEM.VAL(SET, E.env.adflg) - b)
END ClearAdflg;

(* getlsp: what c adds to the letter spacing's room (.lspmin,
   .lspmax); a .char's character, what the character it stands for
   does *)
PROCEDURE Getlsp*(c: Tchar): INTEGER;
BEGIN
  IF Dev.dev.terminal THEN RETURN 0 END;  (* nroff's: none *)
  IF (E.env.ad = 0) OR (E.env.admod # 0) OR C.IsMot(c) OR C.IsZbit(c)
      OR (C.Cbits(c) <= ORD(" ")) & ~C.IsXFunc(c, C.Char) THEN
    RETURN 0
  END;
  RETURN C.Sbits(CT.Ch(c)) DIV 2
END Getlsp;

(* storelsp: c's letter spacing added to the line's (taken away, if
   neg) *)
PROCEDURE Storelsp*(c: Tchar; neg: BOOLEAN);
VAR s: INTEGER;
BEGIN
  IF Dev.dev.terminal THEN RETURN END;  (* nroff's: none *)
  IF C.IsXFunc(c, C.FldMark) THEN
    E.env.lsplow := 0; E.env.lsphigh := 0; E.env.lspnc := 0;
    IF neg THEN DEC(E.env.fldcnt) ELSE INC(E.env.fldcnt) END
  ELSE
    s := Getlsp(c);
    IF s # 0 THEN
      IF neg THEN s := -s END;
      INC(E.env.lsplow, CDiv(s * E.env.lspmin, LaFact));
      INC(E.env.lsphigh, CDiv(s * E.env.lspmax, LaFact));
      IF neg THEN DEC(E.env.lspnc) ELSE INC(E.env.lspnc) END
    END
  END
END Storelsp;

(* storelsh: c, w wide, added to the room for the letters' shrinking
   and growing (.lshmin, .lshmax) *)
PROCEDURE Storelsh*(c: Tchar; w: INTEGER);
BEGIN
  IF Dev.dev.terminal THEN RETURN END;  (* nroff's: none *)
  IF C.IsXFunc(c, C.FldMark) THEN
    E.env.lshlow := 0; E.env.lshhigh := 0; E.env.lshwid := 0
  ELSIF (E.env.ad # 0) & (E.env.admod = 0) & ~C.IsMot(c) & ~C.IsZbit(c)
      & (C.Cbits(c) > ORD(" ")) & (w # 0) THEN  (* getlsh *)
    INC(E.env.lshwid, w);
    E.env.lshlow := CDiv(E.env.lshwid * E.env.lshmin, LaFact);
    E.env.lshhigh := CDiv(E.env.lshwid * E.env.lshmax, LaFact)
  END
END Storelsh;

(* the characters of a class (.breakchar and the others): IMP first
   if it is empty, 0 first if it is the default *)
PROCEDURE InClass(VAR a: ARRAY OF INTEGER; k: INTEGER): BOOLEAN;
VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < E.NSENT) & (a[i] # 0) DO
    IF a[i] = k THEN RETURN TRUE END;
    INC(i)
  END;
  RETURN FALSE
END InClass;

(* maybreak: a line may break after c. dv: the character before is a
   letter or a digit, which matters with gemu *)
PROCEDURE Maybreak*(c: Tchar; dv: BOOLEAN): BOOLEAN;
VAR k: INTEGER;
BEGIN
  IF C.IsBlbit(c) THEN RETURN TRUE END;
  IF C.IsZbit(c) THEN RETURN FALSE END;
  k := C.Cbits(c);
  IF E.env.breakch[0] = C.Imp THEN RETURN FALSE
  ELSIF E.env.breakch[0] = 0 THEN
    RETURN (~N.gemu OR dv) & ((k = ORD("-")) OR (k = FT.cEmdash))
  END;
  RETURN InClass(E.env.breakch, k)
END Maybreak;

(* nhychar: a word with c in it is not hyphenated *)
PROCEDURE Nhychar(c: Tchar): BOOLEAN;
VAR k: INTEGER;
BEGIN
  k := C.Cbits(c);
  IF E.env.nhych[0] = C.Imp THEN RETURN FALSE
  ELSIF E.env.nhych[0] = 0 THEN
    RETURN (E.env.hyext = 0) & ((k = ORD("-")) OR (k = FT.cEmdash))
  END;
  RETURN InClass(E.env.nhych, k)
END Nhychar;

(* ishyp: the word may be hyphenated before word[wp], hyptr[hyp] says;
   then hyp is moved past it *)
PROCEDURE Ishyp*(wp: INTEGER): BOOLEAN;
VAR yes: BOOLEAN; h, ws, wd: INTEGER;
BEGIN
  yes := FALSE;
  IF hyp < E.NHYP THEN h := E.env.hyptr[hyp] ELSE h := 0 END;
  IF (E.env.hyoff # 1) & (h # 0) & (h DIV 4 = wp)
      & ~C.IsZbit(WordAt(wp)) THEN
    ws := E.env.wdstart; wd := E.env.wdend; h := E.env.wdhyf;
    IF (ws = E.Nil)
        OR (wp > ws + 1) & (wp < wd)
          & (~ODD(h DIV 4) OR (wp < wd - 1))  (* 04: not the last 2 *)
          & (~ODD(h DIV 8) OR (wp > ws + 2))  (* 010: nor the first 2 *)
        OR ODD(h DIV 16) & (wp = wd)  (* 020: the last allowed *)
        OR ODD(h DIV 32) & (wp = ws + 1)  (* 040: the first allowed *)
    THEN
      yes := TRUE
    END;
    INC(hyp)
  END;
  RETURN yes
END Ishyp;

(* storeword: c, w wide (w -1: its width), put in the word. The C's
   "Word overflow." is its message when realloc fails, which here
   would halt; it is left out. A penalty (\j, PENALTY) or the default
   penalty (\J, DPENAL) is kept in wdpenal for the character stored
   last, a \j's marked by PenalSet (the C's 0x80000000), so that a
   default given after it in the word does not replace it *)
PROCEDURE Storeword(c: Tchar; w: INTEGER);
VAR k: Tchars; p: E.Ints; j, q: INTEGER;
BEGIN
  IF (E.env.wordp = E.Nil) OR (E.env.wordp >= E.env.wdsize - 3) THEN
    IF E.env.wdsize # 0 THEN INC(E.env.wdsize, 100)
    ELSE E.env.wdsize := WdSize
    END;
    NEW(k, E.env.wdsize);
    IF E.env.word # NIL THEN
      FOR j := 0 TO SHORT(LEN(E.env.word^)) - 1 DO k[j] := E.env.word[j] END
    END;
    IF E.env.wordp = E.Nil THEN E.env.wordp := 0 END;
    E.env.word := k;
    NEW(p, E.env.wdsize);
    FOR j := 0 TO E.env.wdsize - 1 DO p[j] := 0 END;
    IF E.env.wdpenal # NIL THEN
      FOR j := 0 TO SHORT(LEN(E.env.wdpenal^)) - 1 DO
        p[j] := E.env.wdpenal[j]
      END
    END;
    E.env.wdpenal := p
  END;
  q := E.env.wordp - 1;
  IF q < 0 THEN q := 0 END;
  (* the entries written below are q and wordp - 1 after the INC: q + 1
     at most *)
  IF q + 2 > E.env.wdpenalHi THEN E.env.wdpenalHi := q + 2 END;
  IF C.IsXFunc(c, C.Penalty) THEN
    E.env.wdpenal[q] := C.Sbits(c) + PenalSet;
    RETURN
  ELSIF C.IsXFunc(c, C.DPenal) THEN
    IF E.env.wdpenal[q] < PenalSet THEN E.env.wdpenal[q] := C.Sbits(c) END;
    RETURN
  END;
  IF w = -1 THEN w := Dev.dev.Width(c) END;
  FT.widthp := w;
  Sethtdp;
  INC(E.env.wne, w);
  E.env.word[E.env.wordp] := c; INC(E.env.wordp);
  INC(E.env.wch);
  IF E.env.dpenal # 0 THEN E.env.wdpenal[E.env.wordp - 1] := E.env.dpenal END
END Storeword;

(* sentence ends: the default, when sentch is empty *)
PROCEDURE IsSentEnd(k: INTEGER): BOOLEAN;
BEGIN
  IF E.env.sentch[0] = 0 THEN
    RETURN (k = ORD(".")) OR (k = ORD("?")) OR (k = ORD("!"))
      OR (k = ORD(":"))
  END;
  RETURN InClass(E.env.sentch, k)
END IsSentEnd;

(* the characters a sentence's end is seen through *)
PROCEDURE IsTransChar(k: INTEGER): BOOLEAN;
BEGIN
  IF E.env.transch[0] = C.Imp THEN RETURN FALSE
  ELSIF E.env.transch[0] = 0 THEN
    RETURN (k = ORD('"')) OR (k = ORD("'")) OR (k = ORD(")"))
      OR (k = ORD("]")) OR (k = ORD("*")) OR (k = FT.cDagger)
  END;
  RETURN InClass(E.env.transch, k)
END IsTransChar;

(* getword: the next word read into word, with the spaces before it;
   TRUE if there was none, the line ending first. If x, a word waiting
   (pendw, after \c) is taken as it is. With \c, the word waits and
   getword returns TRUE.

   Under .padj, a \~ (STRETCH) is a space between words, as groff's
   is. The EUC and nroff code is not ported *)
PROCEDURE Getword(x: BOOLEAN): BOOLEAN;
CONST G0 = 0; G1 = 1; Rtn = 2;
VAR j, k, w, n, wp, oev, lastsp, st: INTEGER;
  i, nexti, gotspc, t: Tchar;
  noword, inword, dv, skip: BOOLEAN;
BEGIN
  dv := FALSE; noword := FALSE; inword := FALSE;
  i := 0; k := 0; gotspc := 0; n := 0; j := 0; lastsp := ORD(" ");
  IF x & (E.env.pendw # E.Nil) THEN
    PutWord(E.env.pendw, 0);
    st := Rtn
  ELSIF E.env.pendw # E.Nil THEN
    E.env.wordp := E.env.pendw;
    st := G1
  ELSE
    hyp := 0;
    E.env.wordp := 0;
    over := FALSE; E.env.wne := 0; E.env.wch := 0;
    E.env.hyoff := 0;
    E.env.wdhyf := -1;
    IF E.env.wdpenal # NIL THEN
      IF E.env.wdpenalHi > LEN(E.env.wdpenal^) THEN
        E.env.wdpenalHi := SHORT(LEN(E.env.wdpenal^))
      END;
      FOR j := 0 TO E.env.wdpenalHi - 1 DO E.env.wdpenal[j] := 0 END;
      E.env.wdpenalHi := 0
    END;
    st := G0;
    LOOP  (* the word's first character *)
      i := getText();
      IF I.abandoned THEN RETURN FALSE END;
      j := C.Cbits(i);
      IF j = Nl THEN
        E.env.wne := 0; E.env.wch := 0;
        noword := TRUE;
        (* the word ends here, so that rtn's look at it reads no
           earlier word's (decision 11) *)
        PutWord(E.env.wordp, 0);
        st := Rtn;
        EXIT
      ELSIF j = E.env.ohc THEN
        E.env.hyoff := 1  (* not hyphenated *)
      ELSIF ((j = ORD(" ")) OR (padj # 0) & (j = C.Stretch))
          & ~C.IsZbit(i) THEN
        lastsp := j;
        INC(n);
        IF C.IsAdjSpc(i) THEN w := 0
        ELSIF (I.xflag # 0) & (E.env.seflg # 0) & (E.env.sesspsz = 0) THEN
          i := C.With(i, C.ZBit);
          w := 0
        ELSIF (I.xflag # 0) & (E.env.seflg # 0) & (E.env.sesspsz # 0)
            & (n = 1) THEN
          IF E.env.spbits # 0 THEN
            i := C.With(Or(lastsp, E.env.spbits), C.SentSp);
            w := Dev.dev.Width(i)
          ELSE w := E.env.ses
          END
        ELSIF (E.env.spbits # 0) & (I.xflag # 0) THEN
          i := Or(lastsp, E.env.spbits);
          w := Dev.dev.Width(i)
        ELSE w := E.env.sps
        END;
        E.env.cht := 0; E.env.cdp := 0;
        Storeword(i, w);
        AddHP(w);
        (* the C asks !isadjspc of the code alone, which is always so *)
        FT.widthp := w;
        gotspc := i;
        E.env.spbits := Sfmask(i)
      ELSE
        IF gotspc # 0 THEN
          k := Dev.dev.KernAdjust(gotspc, i);
          AddHP(k);
          INC(E.env.wne, k);
          INC(FT.widthp, k)
        END;
        EXIT
      END
    END;
    IF st = G0 THEN
      E.env.seflg := 0;
      IF (E.env.spbits # 0) & (I.xflag # 0) THEN
        t := Or(lastsp, E.env.spbits);
        w := Dev.dev.Width(t)
      ELSE
        t := Or(lastsp, E.env.chbits);
        w := E.env.sps
      END;
      E.env.cdp := 0; E.env.cht := 0;
      IF chompend THEN chompend := FALSE ELSE Storeword(t, w + k) END;
      IF E.env.spflg # 0 THEN
        IF (I.xflag = 0) OR (E.env.ses # 0) THEN
          Storeword(C.With(t, C.SentSp), E.env.ses)
        END;
        E.env.spflg := 0
      END;
      IF E.env.nwd = 0 THEN E.env.wsp := E.env.wne END
    END
  END;
  WHILE st # Rtn DO
    skip := st = G1;
    IF st = G0 THEN  (* g0: i, j its code, is the word's next *)
      IF E.env.ninlev # 0 THEN E.env.wdhyf := E.env.hyf END;
      IF j = C.Cont THEN
        E.env.pendw := E.env.wordp;
        I.nflush := FALSE;
        I.Flushi;
        RETURN TRUE
      END;
      IF E.env.hyoff # 1 THEN
        IF j = E.env.ohc THEN
          skip := TRUE;
          IF ~inword & (I.xflag # 0) THEN E.env.hyoff := 1
          ELSE
            E.env.hyoff := 2;
            E.env.hyptr[hyp] := E.env.wordp * 4;
            INC(hyp);
            IF hyp > E.NHYP - 1 THEN hyp := E.NHYP - 1 END;
            IF C.IsBlbit(i) & (E.env.wordp > 0) THEN
              PutWord(E.env.wordp - 1,
                C.With(WordAt(E.env.wordp - 1), C.BlBit))
            END
          END
        ELSE
          IF Maybreak(j, dv) THEN
            IF E.env.wordp > 1 THEN
              IF I.xflag = 0 THEN E.env.hyoff := 2 END;
              IF N.gemu & (hyp > 0) & (E.env.hyptr[hyp - 1] = E.env.wordp * 4)
                  & ((C.Cbits(WordAt(E.env.wordp - 1)) = ORD("-"))
                    OR (C.Cbits(WordAt(E.env.wordp - 1)) = FT.cEmdash)) THEN
                DEC(hyp)
              END;
              E.env.hyptr[hyp] := (E.env.wordp + 1) * 4;
              INC(hyp);
              IF hyp > E.NHYP - 1 THEN hyp := E.NHYP - 1 END
            END
          ELSE
            dv := Hy.Alph(j) OR (j >= ORD("0")) & (j <= ORD("9"))
          END;
          IF (I.xflag # 0) & Nhychar(j) THEN E.env.hyoff := 2 END
        END
      END
    END;
    IF ~skip THEN
      j := Dev.dev.Width(i);
      AddHP(j);
      Storeword(i, j);
      oev := E.ev;
      nexti := getText();
      IF I.abandoned THEN RETURN FALSE END;
      IF E.ev = oev THEN
        IF C.Cbits(nexti) = Nl THEN t := Or(ORD(" "), E.env.chbits)
        ELSE t := nexti
        END;
        k := Dev.dev.KernAdjust(i, t);
        INC(E.env.wne, k);
        INC(FT.widthp, k);
        AddHP(k)
      END
    ELSE  (* g1 *)
      nexti := getText();
      IF I.abandoned THEN RETURN FALSE END
    END;
    i := nexti; j := C.Cbits(i);
    IF N.gemu & ((j = C.Filler) OR (j = C.Unpad)) THEN inword := FALSE
    ELSIF ~C.IsMot(i) & (j # E.env.ohc) THEN inword := TRUE
    END;
    IF (j # Nl) & (j # ORD(" ")) & ((padj = 0) OR (j # C.Stretch))
        OR C.IsMot(i) OR C.IsZbit(i) OR C.IsAdjSpc(i) THEN
      st := G0
    ELSE
      (* under .padj, \~ (STRETCH) ends the word too, and keeps it on
         the line with the next: an infinite penalty, which sbits (23
         bits) keeps only the low bits of, as the C does *)
      IF (j = C.Stretch) & (padj # 0) THEN
        Storeword(Es.MkXFunc(C.Penalty, InfPenalty), 0)
      END;
      (* a sentence's end: an extra space after the word *)
      wp := E.env.wordp - 1;
      IF E.env.sentch[0] # C.Imp THEN
        LOOP
          IF wp < 0 THEN EXIT END;
          j := C.Cbits(WordAt(wp)); DEC(wp);
          (* nroff -Tansi's CuOff, ending a .cu line, is passed over
             as a transparent character is *)
          IF ~C.IsTrans(WordAt(wp + 1)) & ~IsTransChar(j)
              & ~C.IsXFunc(WordAt(wp + 1), C.CuOff) THEN
            IF IsSentEnd(j) THEN
              IF I.nlflg THEN INC(E.env.spflg) ELSE INC(E.env.seflg) END
            END;
            EXIT
          END
        END
      END;
      PutWord(E.env.wordp, 0);
      IF I.xflag # 0 THEN AddHP(Dev.dev.Width(i)) ELSE AddHP(E.env.sps) END;
      st := Rtn
    END
  END;
  (* rtn *)
  IF C.Sfbits(i) # 0 THEN E.env.spbits := Sfmask(i)
  ELSIF i = Nl THEN E.env.spbits := E.env.chbits
  END;
  (* a word all of digits is not hyphenated. The C asks iszbit and
     isadjspc of a space's code alone, which never are *)
  wp := 0;
  LOOP
    t := WordAt(wp);
    IF t = 0 THEN EXIT END;
    j := C.Cbits(t);
    IF (j # ORD(" ")) & (j # C.Stretch)
        & ((j > 255) OR ((j < ORD("0")) OR (j > ORD("9"))) & (j # ORD("-")))
    THEN
      EXIT
    END;
    INC(wp)
  END;
  IF t = 0 THEN E.env.hyoff := 1 END;
  E.env.wdstart := E.Nil;
  E.env.wordp := 0;
  E.env.pendw := E.Nil;
  IF hyp < E.NHYP THEN E.env.hyptr[hyp] := 0 END;
  INC(hyp);
  E.SetNel;
  RETURN noword
END Getword;

(* movword: the word moved to the line, as much of it as fits; TRUE if
   the line is full. Where a word is broken, at a hyphen point or
   after a breaking character, the best break with .minss (optlinep's)
   is kept.

   Under .ad p or .padj, the word goes to the paragraph instead
   (parword) *)
PROCEDURE Movword(): BOOLEAN;
CONST M1 = 0; M1a = 1; M2 = 2; M3 = 3; M4 = 4; M5 = 5;
VAR w, wp, lastlp, lp, savwch, hys, stretches, mnel, st, x: INTEGER;
  i, lasti, hc, e, lgs, lge, optlgs, optlge: Tchar;
  wholewd, hyphenated, opt, optwholewd: BOOLEAN;
  optlinep, optwp, optnc, optnel, optne, optadspc, optwne, optwch,
  optlsplow, optlsphigh, optlspnc, optfldcnt, optlshwid, optlshlow,
  optlshhigh, lgw, lgr, optlgw, optlgr, s, n: INTEGER;
  ip: Ma.Codes;
BEGIN
  IF ((E.env.pa # 0) OR (padj # 0)) & (parword # NIL) THEN
    parword; RETURN FALSE
  END;
  lasti := 0; stretches := 0; wholewd := FALSE; hyphenated := FALSE;
  opt := FALSE; optwholewd := FALSE;
  lgs := 0; lge := 0; lgw := 0; lgr := 0;
  optlgs := 0; optlge := 0; optlgw := 0; optlgr := 0;
  optlinep := 0; optwp := 0; optnc := 0; optnel := 0; optne := 0;
  optadspc := 0; optwne := 0; optwch := 0; optlsplow := 0;
  optlsphigh := 0; optlspnc := 0; optfldcnt := 0; optlshwid := 0;
  optlshlow := 0; optlshhigh := 0;
  over := FALSE;
  wp := E.env.wordp;
  IF E.env.nwd = 0 THEN  (* the spaces before a line's first word *)
    LOOP
      i := WordAt(wp); INC(wp);
      IF (C.Cbits(i) # ORD(" ")) OR C.IsZbit(i) THEN EXIT END;
      DEC(E.env.wch);
      IF I.xflag # 0 THEN DEC(E.env.wne, Dev.dev.Width(i))
      ELSE DEC(E.env.wne, E.env.sps)
      END;
      IF (I.xflag # 0) & (E.env.linep > 0) THEN Storeline(AdjBit(i), 0) END
    END;
    DEC(wp);
    IF wp > E.env.wordp THEN
      DEC(E.env.wne, Dev.dev.KernAdjust(WordAt(wp - 1), WordAt(wp)))
    END;
    Leftend(WordAt(wp), (E.env.admod # 1) & (E.env.admod # 2), TRUE)
  END;
  IF E.env.wdhyf = -1 THEN E.env.wdhyf := E.env.hyf END;
  E.env.wsp := 0;
  (* the word's hyphen points, if it won't fit and may be hyphenated *)
  IF (E.env.minsps # 0) & (E.env.ad # 0) & (E.env.admod = 0) THEN
    x := E.env.minsps
  ELSE x := E.env.sps
  END;
  IF (E.env.wne > E.env.nel - E.env.adspc) & (E.env.hyoff = 0)
      & (E.env.wdhyf # 0)
      & ((E.env.hlm < 0) OR (E.env.hlc < E.env.hlm))
      & ((E.env.nwd = 0)
        OR (E.env.nel + E.env.lsplow + E.env.lshlow - E.env.adspc > 3 * x))
      & (~ODD(E.env.wdhyf DIV 2) OR (Findt1() > E.env.lss)) THEN
    Hy.Hyphen(wp)
  END;
  savwch := E.env.wch;
  hyp := 0;
  nhyp := 0;
  WHILE (hyp < E.NHYP) & (E.env.hyptr[hyp] # 0)
      & (E.env.hyptr[hyp] <= wp * 4) DO
    INC(hyp)
  END;
  WHILE E.env.wch # 0 DO
    IF Ishyp(wp) THEN
      Storeline(C.SetSbits(C.Imp, E.env.hyptr[hyp - 1] MOD 4), 0);
      INC(nhyp)
    END;
    i := WordAt(wp); INC(wp);
    W.minflg := (E.env.minspsz # 0) & (E.env.ad # 0) & (E.env.admod = 0);
    w := Dev.dev.Width(i);
    Storelsh(i, W.rawwidth);
    INC(E.env.adspc, W.minspc);
    INC(w, Dev.dev.KernAdjust(i, WordAt(wp)));
    DEC(E.env.wne, w);
    DEC(E.env.wch);
    IF (C.Cbits(i) = C.Stretch) & (C.Cbits(lasti) # C.Stretch) THEN
      INC(stretches)
    END;
    lasti := i;
    Storeline(i, w);
    IF E.env.letsps # 0 THEN Storelsp(i, FALSE) END
  END;
  PutLine(E.env.linep, WordAt(wp));
  lastlp := E.env.linep;
  IF (E.env.ad # 0) & (E.env.admod = 0) THEN
    mnel := (E.env.sps - E.env.minsps) * E.env.nwd
  ELSE mnel := 0
  END;
  IF E.env.nwd # 0 THEN x := E.env.nwd ELSE x := 1 END;
  IF (E.env.nel >= 0)
      OR (E.env.nel + E.env.lsplow + E.env.lshlow >= 0)
        & (E.env.lspnc - x > 0) THEN
    IF (E.env.nel >= 0) & (E.env.nwd # 0) & (E.env.nel - E.env.adspc < 0)
          & (CDiv(E.env.nel, E.env.nwd) < E.env.sps)
        OR (E.env.nel < 0)
          & (E.env.nel + E.env.lsplow + E.env.lshlow >= 0) THEN
      wholewd := TRUE  (* to m0 *)
    ELSE
      INC(E.env.nwd, stretches + 1);
      IF (E.env.nel - E.env.adspc < 0) & (E.env.nwd > 1) THEN
        SetAdflg({0, 2})
      END;
      IF E.env.spbits # 0 THEN e := E.env.spbits ELSE e := Sfmask(lasti) END;
      w := Dev.dev.KernAdjust(lasti, Or(ORD(" "), e));
      INC(E.env.ne, w);
      DEC(E.env.nel, w);
      RETURN FALSE  (* the line isn't full *)
    END
  END;
  (* m0 *)
  IF E.env.shc # 0 THEN hc := E.env.shc ELSE hc := FT.cHyphen END;
  IF ~Dev.dev.terminal THEN W.Xbits(hc, 1) END;  (* not under NROFF *)
  hys := Dev.dev.Width(hc);
  IF wholewd THEN st := M1a ELSE st := M1 END;
  LOOP
    CASE st OF
    | M1:
      st := -1;
      IF nhyp = 0 THEN
        IF E.env.nwd = 0 THEN st := M3
        ELSIF E.env.wch = savwch THEN
          IF opt THEN st := M2 ELSE st := M4 END
        END
      END;
      IF st = -1 THEN
        DEC(E.env.linep);
        IF C.SetSbits(LineAt(E.env.linep), 0) # C.Imp THEN st := M5
        ELSE
          (* a hyphen point s letters into a ligature, the character
             after the IMP: the ligature is split there, its first
             letters (lgs) ending this line before the hyphen, the rest
             (lge) left to begin the word again. The C takes the
             letters from lgrevtab[f] even when the font has none, and
             crashes (decision 11). *)
          i := LineAt(E.env.linep + 1);
          s := C.Sbits(LineAt(E.env.linep)); ip := NIL;
          IF (s # 0) & ~Dev.dev.terminal THEN ip := Lg.Rev(C.Fbits(i), C.Cbits(i)) END;
          IF ip # NIL THEN
            lgs := C.With(Or(Lg.Strlg(C.Fbits(i), ip^, 0, s), Sfmask(i)),
              C.AutoLig);
            n := 0;
            WHILE (s + n < LEN(ip^)) & (ip[s + n] # 0) DO INC(n) END;
            lge := C.With(Or(Lg.Strlg(C.Fbits(i), ip^, s, n), Sfmask(i)),
              C.AutoLig);
            lgw := Dev.dev.Width(lgs);
            lgr := W.rawwidth;
            IF E.env.linep - 1 >= E.env.wordp THEN
              (* as the C has it: the kerning of i, and of the
                 character after the IMP, with the one before it *)
              INC(lgw, Dev.dev.KernAdjust(i, LineAt(E.env.linep - 1)));
              DEC(lgw, Dev.dev.KernAdjust(LineAt(E.env.linep + 1),
                LineAt(E.env.linep - 1)))
            END
          ELSE
            lgs := 0; lge := 0; lgw := 0
          END;
          DEC(nhyp);
          IF (nhyp = 0) & (E.env.nwd = 0) THEN st := M2
          ELSIF E.env.nel + E.env.lsplow + E.env.lshlow < hys + lgw THEN
            DEC(E.env.nc);
            st := M1
          ELSIF E.env.nel >= mnel + hys + lgw THEN st := M2
          ELSE
            wholewd := FALSE;
            st := M1a
          END
        END
      END
    | M1a:
      IF wholewd THEN x := 0 ELSE x := hys + lgw END;
      IF Dev.dev.terminal THEN st := M2  (* m1a's tests: not under NROFF *)
      ELSIF (E.env.minspsz # 0) & (E.env.ad # 0) & (E.env.admod = 0)
            & (E.env.wch < savwch) & (E.env.nwd # 0)
            & (CDiv(E.env.nel, E.env.nwd) > 0) & (E.env.nel < mnel)
          OR (E.env.nel + E.env.lsplow + E.env.lshlow >= x)
            & (E.env.nel < x) THEN
        opt := TRUE;
        optlgs := lgs; optlge := lge; optlgw := lgw; optlgr := lgr;
        optlinep := E.env.linep; optwp := wp; optnc := E.env.nc;
        optnel := E.env.nel; optne := E.env.ne; optadspc := E.env.adspc;
        optwne := E.env.wne; optwch := E.env.wch;
        optlsplow := E.env.lsplow; optlsphigh := E.env.lsphigh;
        optlspnc := E.env.lspnc; optfldcnt := E.env.fldcnt;
        optlshwid := E.env.lshwid; optlshlow := E.env.lshlow;
        optlshhigh := E.env.lshhigh;
        optwholewd := wholewd;
        IF ~wholewd THEN DEC(E.env.nc) END;
        st := M1
      ELSIF wholewd THEN
        wholewd := FALSE;
        st := M1
      ELSE st := M2
      END
    | M2:
      IF opt & (3 * ABS(optnel - mnel) < 5 * ABS(E.env.nel - mnel)) THEN
        lgs := optlgs; lge := optlge; lgw := optlgw; lgr := optlgr;
        E.env.linep := optlinep; wp := optwp; E.env.nc := optnc;
        E.env.nel := optnel; E.env.ne := optne; E.env.adspc := optadspc;
        E.env.wne := optwne; E.env.wch := optwch;
        E.env.lsplow := optlsplow; E.env.lsphigh := optlsphigh;
        E.env.lspnc := optlspnc; E.env.fldcnt := optfldcnt;
        E.env.lshwid := optlshwid; E.env.lshlow := optlshlow;
        E.env.lshhigh := optlshhigh;
        wholewd := optwholewd;
        IF wholewd THEN st := M3 END
      ELSIF opt & (E.env.wch = savwch) & (nhyp = 0) THEN st := M4
      END;
      IF st = M2 THEN
        IF lgs # 0 THEN
          PutWord(wp, lge);
          Storeline(lgs, lgw);
          Storelsh(lgs, lgr)
        END;
        IF ~Maybreak(LineAt(E.env.linep - 1), TRUE) THEN  (* the hyphen *)
          i := Or(Sfmask(LineAt(E.env.linep - 1)), hc);
          PutLine(E.env.linep, i);
          w := -Dev.dev.KernAdjust(LineAt(E.env.linep - 1), LineAt(E.env.linep + 1));
          INC(w, Dev.dev.KernAdjust(LineAt(E.env.linep - 1), i));
          INC(w, Dev.dev.Width(i));
          Storelsh(i, W.rawwidth);
          INC(w, Dev.dev.KernAdjust(i, Or(ORD(" "), Sfmask(i))));
          DEC(E.env.nel, w);
          INC(E.env.ne, w);
          IF E.env.letsps # 0 THEN Storelsp(i, FALSE) END;
          INC(E.env.linep);
          hyphenated := TRUE
        END;
        st := M3
      END
    | M3:
      INC(E.env.nwd);
      st := M4
    | M4:
      IF (E.env.letsps # 0) & (E.env.linep > 0) THEN
        Storelsp(LineAt(E.env.linep - 1), TRUE)
      END;
      ClearAdflg({0});
      SetAdflg({2});
      E.env.wordp := wp;
      IF hyphenated THEN INC(E.env.hlc) ELSE E.env.hlc := 0 END;
      RETURN TRUE  (* the line is full *)
    | M5:  (* the line's last character back to the word *)
      DEC(E.env.nc);
      i := LineAt(E.env.linep);
      W.minflg := (E.env.minspsz # 0) & (E.env.ad # 0) & (E.env.admod = 0);
      w := Dev.dev.Width(i);
      Storelsh(i, -W.rawwidth);
      DEC(E.env.adspc, W.minspc);
      lp := E.env.linep + 1;
      WHILE (lp < lastlp) & (C.Cbits(LineAt(lp)) = C.Imp) DO INC(lp) END;
      IF LineAt(lp) # 0 THEN e := LineAt(lp) ELSE e := Or(ORD(" "), Sfmask(i)) END;
      INC(w, Dev.dev.KernAdjust(i, e));
      DEC(E.env.ne, w);
      INC(E.env.nel, w);
      INC(E.env.wne, w);
      INC(E.env.wch);
      DEC(wp);
      IF E.env.letsps # 0 THEN Storelsp(i, TRUE) END;
      st := M1
    END
  END
END Movword;

(* Breaks *)

(* fnumb's writer: pchar, which counts no width *)
PROCEDURE PcharW(c: Tchar): INTEGER;
BEGIN
  O.Pchar(c); RETURN 0
END PcharW;

(* donum: .nm's number of the line, right-aligned in three digits'
   width with ni digits' before it and nms after, or as much space
   when .nn skips it or the line isn't a multiple of ndf *)
PROCEDURE Donum;
VAR i, nw: INTEGER; ln: R.Reg;
BEGIN
  ln := R.Get(R.LN);
  nw := Dev.dev.Width(Or(ORD("1"), E.env.nmbits));
  IF E.env.nn # 0 THEN
    DEC(E.env.nn);
    INC(E.env.un, nw * (3 + E.env.nms + E.env.ni));
    RETURN
  END;
  i := E.env.ndf; IF i < 1 THEN i := 1 END;
  IF ln.val MOD i # 0 THEN  (* nonzero as C's % is, if ln < 0 too *)
    INC(ln.val);
    INC(E.env.un, nw * (3 + E.env.nms + E.env.ni));
    RETURN
  END;
  i := 0;
  IF ln.val < 100 THEN INC(i) END;
  IF ln.val < 10 THEN INC(i) END;
  Horiz(nw * (E.env.ni + i));
  i := R.Format(ln.val, 0, E.env.nmbits, PcharW);
  INC(E.env.un, nw * E.env.nms);
  INC(ln.val)
END Donum;

PROCEDURE ^ Text*;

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
  LOOP  (* restart, after a paragraph is output *)
    trap := FALSE;
    IF E.env.nb # 0 THEN RETURN END;
    IF (O.dip = O.d) & (NL() = -1) THEN Newline(TRUE); RETURN END;
    IF (E.env.nc = 0) & (E.env.pgchars = 0) THEN
      E.SetNel;
      IF E.env.wch = 0 THEN RETURN END;
      IF E.env.pendw # E.Nil THEN
        IF Getword(TRUE) THEN END
      END;
      IF Movword() THEN END
    ELSIF (E.env.pendw # E.Nil) & (brflg = 0) THEN
      IF Getword(TRUE) THEN END;
      IF Movword() THEN END
    ELSIF (brflg = 0) & ODD(E.env.adflg) THEN
      IF ~ODD(E.env.adflg DIV 2) THEN INC(E.env.adflg, 2) END;
      Text;
      RETURN
    END;
    IF I.abandoned THEN RETURN END;
    IF ((E.env.pa = 0) & (padj = 0)) OR (E.env.pglines # 0)
        OR (E.env.pgchars = 0) OR (parfmt = NIL) THEN
      EXIT
    END;
    parfmt;
    IF I.abandoned THEN RETURN END
  END;
  IF (E.env.minspsz # 0) & (brflg = 0) & (E.env.ad # 0)
      & (E.env.admod = 0) THEN
    INC(E.env.ne, E.env.adspc)
  END;
  IF (E.env.line # NIL) & (E.env.linep >= 0)
      & (E.env.linep < LEN(E.env.line^)) THEN
    E.env.line[E.env.linep] := 0
  END;
  O.dip.nls := 0;
  (* a terminal has no page offset in its output: each line moves to
     it *)
  IF Dev.dev.terminal & (O.dip = O.d) THEN Horiz(O.po) END;
  IF E.env.lnmod # 0 THEN Donum END;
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
  IF ~Dev.dev.terminal THEN resol := N.hor
  ELSIF Rem(E.env.adrem, Dev.dev.adj) # 0 THEN resol := Dev.dev.hor
  ELSE resol := Dev.dev.adj
  END;
  E.env.adrem := CDiv(E.env.adrem, resol) * resol;
  p := 0;
  WHILE E.env.nc > 0 DO
    j := At(p); INC(p);
    cb := C.Cbits(j);
    IF ((cb = ORD(" ")) OR (cb = C.Stretch))
        & ~C.IsZbit(j) & ~C.IsAdjSpc(j)
        & ~((I.xflag # 0) & (E.env.fi = 0) & (Cp.dilev # 0)) THEN
      (* under -x, a space of no-fill text being diverted goes out as
         the space it is, not as the motion that pads it *)
      pad := 0;
      IF p > 1 THEN INC(pad, Dev.dev.KernAdjust(At(p - 2), At(p - 1))) END;
      REPEAT
        IF I.xflag # 0 THEN O.Pchar(AdjBit(j)) END;
        W.minflg := minflg;
        INC(pad, Dev.dev.Width(j));
        DEC(E.env.nc);
        j := At(p); INC(p);
        cb := C.Cbits(j)
      UNTIL (cb # ORD(" ")) & (cb # C.Stretch);
      INC(pad, Dev.dev.KernAdjust(At(p - 2), At(p - 1)));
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
        IF (E.env.lspcur # 0) & ((cb > ORD(" ")) OR C.IsXFunc(j, C.Char))
        THEN
          k := CDiv(C.Sbits(CT.Ch(j)) DIV 2 * E.env.lspcur, LaFact);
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
  c := E.env.ic;
  IF wsbin # 0 THEN c := wsbin; wsbin := 0 END;
  IF c # 0 THEN
    k := E.env.ll - E.env.un - E.env.lastl + E.env.ics;
    IF k > 0 THEN Horiz(k) END;
    O.Pchar(c)
  END;
  IF E.env.icf # 0 THEN INC(E.env.icf) ELSE E.env.ic := 0 END;
  E.env.ne := 0; E.env.nwd := 0;
  E.env.un := E.env.in;
  E.SetNel;
  Newline(FALSE);
  IF I.abandoned THEN RETURN END;
  IF Place() > O.dip.hnl THEN O.dip.hnl := Place() END;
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
  i := Place();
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
  (* in no-fill text read back from a diversion, an empty line is
     space, not .blm's *)
  IF (blmac # 0) & ((E.env.fi # 0) OR ~(I.FlagDiversion IN I.frame.flags))
  THEN
    IF I.Control(blmac, FALSE) THEN END
  ELSE CaseSp(i)
  END
END Callsp;

(* caseblm: .blm [name], the macro for an empty line, or none *)
PROCEDURE CaseBlm;
BEGIN
  IF ~I.Skip(FALSE) THEN blmac := I.Getrq({0}) ELSE blmac := 0 END
END CaseBlm;

(* caselsm: .lsm [name], the macro for a line begun with spaces, in
   place of a break and an indent, or none. Read as .char's characters
   are not (lgf), as the C does *)
PROCEDURE CaseLsm;
BEGIN
  INC(I.lgf);
  IF ~I.Skip(FALSE) THEN lsmac := I.Getrq({0}) ELSE lsmac := 0 END;
  DEC(I.lgf)
END CaseLsm;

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
  nexti := getText();
  IF I.abandoned THEN RETURN END;
  Leftend(nexti, (E.env.ce = 0) & (E.env.rj = 0) & (E.env.pendnf = 0),
    ~C.IsDi(nexti));
  LOOP
    i := nexti; j := C.Cbits(i);
    IF j = Nl THEN EXIT END;
    IF (E.env.stopch # 0) & Es.IsSame(i, E.env.stopch) THEN EXIT END;
    IF j = E.env.ohc THEN
      nexti := getText()
    ELSIF j = C.Cont THEN
      INC(E.env.pendnf);
      I.nflush := FALSE;
      I.Flushi;
      Ckul;
      RETURN
    ELSE
      j := Dev.dev.Width(i);
      FT.widthp := j;
      Sethtdp;
      AddHP(j);
      Storeline(i, j);
      oev := E.ev;
      nexti := getText();
      IF E.ev = oev THEN
        k := Dev.dev.KernAdjust(i, nexti);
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

(* The letter spacing's and shapes' adjusting (n7.c: letshrink_gr,
   letgrow_gr, let_spclen, letshrink_rf, letgrow_rf, letshrink,
   letgrow, lspcomp). A line filled and adjusted (.ad b) whose word
   spaces would shrink or grow too far takes some of the difference
   in its letters instead: each letter spaced by up to .letadj's (or
   .letspc's) share of its size (lspcur, in 1/LAFACT), and its shape
   scaled by up to .letshp's (lshcur). .letcalc 0 takes it the old
   way, half and half (the _gr procedures); 1 to 4, from the word
   spaces' room (.wrdspc, .letthresh) and .letstren (the _rf ones). *)

(* (int) x, toward 0: a NaN 0, and a value out of range the nearest
   int, where the C's is undefined (x86's gives MIN(INTEGER), arm64's
   0 for a NaN) *)
PROCEDURE Trunc(x: LONGREAL): INTEGER;
BEGIN
  IF x # x THEN RETURN 0
  ELSIF x >= MAX(INTEGER) THEN RETURN MAX(INTEGER)
  ELSIF x <= MIN(INTEGER) THEN RETURN MIN(INTEGER)
  ELSIF x >= 0 THEN RETURN SHORT(ENTIER(x))
  ELSE RETURN -SHORT(ENTIER(-x))
  END
END Trunc;

(* x rounded to a double, between the steps of a result the C
   truncates, so that i386's x87 truncates what the C's doubles do
   (RoffReals.Double) *)
PROCEDURE Dbl(x: LONGREAL): LONGREAL;
BEGIN RETURN RoffReals.Double(x)
END Dbl;

(* i as a double *)
PROCEDURE D(i: INTEGER): LONGREAL;
VAR x: LONGREAL;
BEGIN
  x := i; RETURN x
END D;

(* a * b DIV c toward 0, its product in 64 bits, where the C's int
   may overflow *)
PROCEDURE MulDiv(a, b, c: INTEGER): INTEGER;
VAR p, q: LONGINT;
BEGIN
  p := LONG(a) * b;
  IF (p >= 0) = (c > 0) THEN q := ABS(p) DIV ABS(c) ELSE q := -(ABS(p) DIV ABS(c)) END;
  IF q > MAX(INTEGER) THEN RETURN MAX(INTEGER)
  ELSIF q < MIN(INTEGER) THEN RETURN MIN(INTEGER)
  END;
  RETURN SHORT(q)
END MulDiv;

(* the word spaces between the line's words: nsp *)
PROCEDURE Nsp(): INTEGER;
BEGIN
  IF E.env.nwd = 1 THEN RETURN 1 END;
  RETURN E.env.nwd - 1
END Nsp;

(* lspcomp: the letter spacing lspcur gives the line, past its last
   letter (lsplast) and since its last field mark, taken from nel; the
   width it adds, with idiff, the shapes', given back. A .char's
   character counts as the character it stands for. *)
PROCEDURE Lspcomp(idiff: INTEGER): INTEGER;
VAR diff, i: INTEGER; c: Tchar;
BEGIN
  IF Dev.dev.terminal THEN RETURN 0 END;  (* nroff's: none *)
  diff := 0;
  FOR i := 0 TO E.env.nc - 1 DO
    c := E.env.line[i];
    IF ~C.IsMot(c) THEN
      IF C.IsXFunc(c, C.FldMark) THEN diff := 0; E.env.lsplast := 0
      ELSIF (C.Cbits(c) > ORD(" ")) OR C.IsXFunc(c, C.Char) THEN
        E.env.lsplast := MulDiv(C.Sbits(CT.Ch(c)) DIV 2, E.env.lspcur, LaFact);
        INC(diff, E.env.lsplast)
      END
    END
  END;
  DEC(diff, E.env.lsplast);
  DEC(E.env.nel, diff);
  INC(E.env.ne, E.env.lsplast);
  RETURN idiff + diff
END Lspcomp;

(* let_spclen: the width of the line's word spaces, sentence spaces
   left out *)
PROCEDURE LetSpclen(): INTEGER;
VAR i, s, cb: INTEGER; c: Tchar;
BEGIN
  s := 0;
  FOR i := 0 TO E.env.nc - 1 DO
    c := E.env.line[i];
    IF ~C.IsMot(c) & ~C.IsXFunc(c, C.FldMark) THEN
      cb := C.Cbits(c);
      IF ((cb = ORD(" ")) OR (cb = C.Stretch)) & ~C.IsSentSp(c) THEN
        INC(s, Dev.dev.Width(c))
      END
    END
  END;
  RETURN s
END LetSpclen;

(* the shapes' scale lshcur gives letters lshwid wide: lshdiff *)
PROCEDURE Lshdiff(): INTEGER;
BEGIN
  RETURN Trunc(D(E.env.lshcur) / LaFact * E.env.lshwid)
END Lshdiff;

(* letshrink_gr: half the shrinking in the shapes, half in the
   spacing, each as far as it goes *)
PROCEDURE LetshrinkGr;
VAR diff, nsp, lshdiff: INTEGER;
BEGIN
  nsp := Nsp();
  diff := E.env.nel;
  IF (E.env.lspnc # 0) & (E.env.lsplow # 0) THEN
    INC(diff, MulDiv(E.env.nel, nsp, E.env.lspnc))
  END;
  IF E.env.lshwid # 0 THEN
    IF E.env.lshlow < CDiv(-diff, 2) THEN E.env.lshcur := -E.env.lshmin
    ELSIF E.env.lsplow < CDiv(-diff, 2) THEN
      E.env.lshcur :=
        Trunc(Dbl(Dbl(D(diff - E.env.lsplow) / E.env.lshwid) * LaFact))
    ELSE E.env.lshcur := Trunc(Dbl(Dbl(D(diff) / 2 / E.env.lshwid) * LaFact))
    END;
    lshdiff := Lshdiff();
    DEC(E.env.nel, lshdiff);
    INC(E.env.ne, lshdiff)
  ELSE lshdiff := 0
  END;
  DEC(diff, lshdiff);
  IF E.env.lsplow # 0 THEN
    E.env.lspcur := MulDiv(E.env.lspmin, diff, E.env.lsplow)
  ELSE E.env.lspcur := 0
  END;
  INC(E.env.ne, Lspcomp(lshdiff))
END LetshrinkGr;

(* letgrow_gr: as letshrink_gr, growing, by what the letter space
   (.letadj's) leaves beyond the word space *)
PROCEDURE LetgrowGr(): INTEGER;
VAR diff, n, nsp, lshdiff, s: INTEGER;
BEGIN
  nsp := Nsp();
  IF ((E.env.lspnc - nsp <= 0) OR (E.env.lsphigh <= 0))
      & (E.env.lshhigh <= 0) THEN
    RETURN 0
  END;
  IF (E.env.minsps # 0) & (E.env.ad # 0) & (E.env.admod = 0) THEN
    s := E.env.minsps
  ELSE s := E.env.sps
  END;
  n := (E.env.letsps - s) * nsp;
  diff := E.env.nel;
  IF (E.env.lspnc # 0) & (E.env.lsphigh # 0) THEN
    INC(diff, MulDiv(E.env.nel, nsp, E.env.lspnc) - n)
  END;
  IF E.env.lshwid # 0 THEN
    IF E.env.lshhigh < CDiv(diff, 2) THEN E.env.lshcur := E.env.lshmax
    ELSIF E.env.lsphigh < CDiv(diff, 2) THEN
      E.env.lshcur :=
        Trunc(Dbl(Dbl(D(diff - E.env.lsphigh) / E.env.lshwid) * LaFact))
    ELSE E.env.lshcur := Trunc(Dbl(Dbl(D(diff) / 2 / E.env.lshwid) * LaFact))
    END;
    lshdiff := Lshdiff();
    DEC(E.env.nel, lshdiff);
    INC(E.env.ne, lshdiff)
  ELSE lshdiff := 0
  END;
  DEC(diff, lshdiff);
  IF diff > E.env.lsphigh THEN diff := E.env.lsphigh END;
  IF E.env.lsphigh # 0 THEN
    E.env.lspcur := MulDiv(E.env.lspmax, diff, E.env.lsphigh)
  ELSE E.env.lspcur := 0
  END;
  RETURN Lspcomp(lshdiff)
END LetgrowGr;

(* The share of the difference .letcalc 1 to 4 put in the letters:
   letshrink_rf's and letgrow_rf's common part, with diff made
   positive, u the room in both ways, lsp the spacing's (lsplow or
   lsphigh), lshlim the shapes' limit (lshmin or lshmax), thresh and
   ws .letthresh's and .wrdspc's limit less 1 (1 less them,
   shrinking), ws1 .letcalc 1's, a hundredth inside ws, s the word
   spaces' width. The C divides by
   lspnc under .letcalc 4 with no letter spaced (when only the shapes
   may grow), and crashes; that term is 0 here *)
PROCEDURE Ladunits(diff: INTEGER; s, u, thresh, ws, ws1: LONGREAL;
  lsp, lshlim, nsp: INTEGER): LONGREAL;
VAR xz, ladunits, maxspcunits, charlen, t: LONGREAL;
BEGIN
  CASE E.env.letcalc OF
  | 2, 4:
    xz := thresh * s;
    IF diff > xz THEN ladunits := diff - xz ELSE ladunits := 0 END;
    IF E.env.letcalc = 4 THEN
      IF E.env.lspnc # 0 THEN t := D(MulDiv(nsp, lsp, E.env.lspnc))
      ELSE t := 0
      END;
      ladunits := ladunits * (u / (u + t + s * D(lshlim) / LaFact))
    END
  | 1:
    xz := ws1 * s;
    IF diff > xz THEN ladunits := diff - xz ELSE ladunits := 0 END
  | 3:
    xz := thresh * s;
    maxspcunits := ws * s;
    IF (xz < diff) & (diff < maxspcunits) THEN
      ladunits := (diff - xz) / (maxspcunits - xz) * u
    ELSIF diff <= xz THEN ladunits := 0
    ELSE ladunits := u
    END
  ELSE ladunits := 0
  END;
  IF E.env.letstren > 0.0 THEN ladunits := ladunits * E.env.letstren
  ELSE
    charlen := D(E.env.ll - E.env.un + E.env.rhang) - s - diff;
    ladunits := ladunits * (charlen / (charlen + s))
  END;
  IF ladunits > u THEN ladunits := u END;
  IF ladunits > diff THEN ladunits := diff END;
  IF ladunits < 0 THEN ladunits := 0 END;
  RETURN ladunits
END Ladunits;

(* the share in each of the two ways, lspunits and lshunits, within
   their room low (lsplow, lsphigh) and lhigh (lshlow, lshhigh) *)
PROCEDURE Shares(ladunits: LONGREAL; lsp, lsh: INTEGER;
  VAR lspunits, lshunits: INTEGER);
VAR u, lspprop, lshprop: LONGREAL;
BEGIN
  u := D(lsp) + D(lsh);
  lspprop := 0.0; lshprop := 0.0;
  IF u >= 1.0 THEN
    IF lsp # 0 THEN lspprop := Dbl(D(lsp) / u) END;
    IF lsh # 0 THEN lshprop := Dbl(D(lsh) / u) END
  END;
  lspunits := Trunc(Dbl(ladunits * lspprop));
  lshunits := Trunc(Dbl(ladunits * lshprop));
  IF lspunits > lsp THEN lspunits := lsp
  ELSIF lspunits < 0 THEN lspunits := 0
  END;
  IF lshunits > lsh THEN lshunits := lsh
  ELSIF lshunits < 0 THEN lshunits := 0
  END
END Shares;

(* the word spaces' width for letshrink_rf and letgrow_rf, and the
   difference, less what .minss lets the spaces shrink *)
PROCEDURE RfDiff(VAR s: LONGREAL): INTEGER;
VAR diff: INTEGER;
BEGIN
  IF E.env.nwd > 1 THEN s := D(LetSpclen()) ELSE s := D(E.env.sps) END;
  diff := E.env.nel;
  IF (E.env.minsps # 0) & (E.env.ad # 0) & (E.env.admod = 0) THEN
    DEC(diff, Trunc(s - s * D(E.env.minsps) / E.env.sps))
  END;
  RETURN diff
END RfDiff;

(* letshrink_rf *)
PROCEDURE LetshrinkRf;
VAR diff, nsp, lshdiff, lspunits, lshunits: INTEGER; s: LONGREAL;
BEGIN
  nsp := Nsp();
  diff := RfDiff(s);
  IF diff >= 0 THEN RETURN END;
  diff := -diff;
  Shares(Ladunits(diff, s, D(E.env.lsplow) + D(E.env.lshlow),
      1.0 - E.env.letthreshlwr, 1.0 - E.env.wslwr,
      1.0 - E.env.wslwr + 0.01D0, E.env.lsplow, E.env.lshmin, nsp),
    E.env.lsplow, E.env.lshlow, lspunits, lshunits);
  lshunits := -lshunits; lspunits := -lspunits;
  IF E.env.lshwid # 0 THEN
    E.env.lshcur := Trunc(Dbl(Dbl(D(lshunits) / E.env.lshwid) * LaFact));
    lshdiff := Lshdiff();
    DEC(E.env.nel, lshdiff);
    INC(E.env.ne, lshdiff)
  ELSE lshdiff := 0
  END;
  IF E.env.lsplow # 0 THEN
    E.env.lspcur := Trunc(Dbl(D(lspunits) * E.env.lspmin / E.env.lsplow))
  ELSE E.env.lspcur := 0
  END;
  INC(E.env.ne, Lspcomp(lshdiff))
END LetshrinkRf;

(* letgrow_rf *)
PROCEDURE LetgrowRf(): INTEGER;
VAR diff, nsp, lshdiff, lspunits, lshunits: INTEGER; s: LONGREAL;
BEGIN
  nsp := Nsp();
  IF ((E.env.lspnc <= nsp) OR (E.env.lsphigh <= 0))
      & (E.env.lshhigh <= 0) THEN
    RETURN 0
  END;
  diff := RfDiff(s);
  Shares(Ladunits(diff, s, D(E.env.lsphigh) + D(E.env.lshhigh),
      E.env.letthreshupr - 1.0, E.env.wsupr - 1.0,
      E.env.wsupr - 1.0 - 0.01D0, E.env.lsphigh, E.env.lshmax, nsp),
    E.env.lsphigh, E.env.lshhigh, lspunits, lshunits);
  IF E.env.lshwid # 0 THEN
    E.env.lshcur := Trunc(Dbl(Dbl(D(lshunits) / E.env.lshwid) * LaFact));
    lshdiff := Lshdiff();
    DEC(E.env.nel, lshdiff);
    (* the C subtracts it, where letshrink_rf and letgrow_gr add it,
       against nel: an upstream bug, fixed *)
    INC(E.env.ne, lshdiff)
  ELSE E.env.lshcur := 0; lshdiff := 0
  END;
  IF E.env.lsphigh # 0 THEN
    E.env.lspcur := Trunc(Dbl(D(lspunits) * E.env.lspmax / E.env.lsphigh))
  ELSE E.env.lspcur := 0
  END;
  RETURN Lspcomp(lshdiff)
END LetgrowRf;

(* letshrink: .letcalc's way. caseletcalc takes 0 to 4 only, so the
   C's default branch can't be reached; it is kept *)
PROCEDURE Letshrink;
BEGIN
  IF Dev.dev.terminal THEN RETURN END;  (* nroff's: none *)
  CASE E.env.letcalc OF
  | 0: LetshrinkGr
  | 1 .. 4: LetshrinkRf
  ELSE
    IF (E.env.nel < 0) & (E.env.lspnc # 0) THEN LetshrinkGr END
  END
END Letshrink;

PROCEDURE Letgrow(): INTEGER;
VAR x: INTEGER;
BEGIN
  IF Dev.dev.terminal THEN RETURN 0 END;  (* nroff's: none *)
  x := 0;
  CASE E.env.letcalc OF
  | 0: x := LetgrowGr()
  | 1 .. 4: x := LetgrowRf()
  ELSE
    IF E.env.adsp > E.env.letsps - E.env.sps THEN x := LetgrowGr() END
  END;
  RETURN x
END Letgrow;

(* the bin of .wsmark's and .wswarn's ratio, as the C's text gives it *)
PROCEDURE Bin(r: LONGREAL): CHAR;
VAR ch: CHAR;
BEGIN
  IF r > 2.0D0 THEN ch := "X"
  ELSIF r > 1.875D0 THEN ch := "C"
  ELSIF r > 1.75D0 THEN ch := "B"
  ELSIF r > 1.625D0 THEN ch := "A"
  ELSIF r > 1.5D0 THEN ch := "9"
  ELSIF r > 1.375D0 THEN ch := "8"
  ELSIF r > 1.25D0 THEN ch := "7"
  ELSIF r > 1.125D0 THEN ch := "6"
  ELSIF r >= 0.9167D0 THEN ch := "5"
  ELSIF r >= 0.8333D0 THEN ch := "4"
  ELSIF r >= 0.75D0 THEN ch := "3"
  ELSIF r >= 0.6667D0 THEN ch := "2"
  ELSIF r >= 0.5833D0 THEN ch := "1"
  ELSIF r >= 0.5D0 THEN ch := "0"
  ELSIF r >= 0.4167D0 THEN ch := "b"
  ELSIF r >= 0.3333D0 THEN ch := "c"
  ELSIF r >= 0.25D0 THEN ch := "d"
  ELSIF r >= 0.1667D0 THEN ch := "e"
  ELSE ch := "f"  (* a NaN too, as in the C *)
  END;
  RETURN ch
END Bin;

(* .wsmark and .wswarn, for a line adjusted: the ratio of its word
   spaces, adjusted, to their width unadjusted, put in the margin as
   a bin's character for this line only (wsbin) (.wsmark), or of a
   ratio out of .wswarn's limits, warned of (.wswarn 2) and put there. The C's,
   in text; a line of one word gives 0 / 0, a NaN, bin "f", never
   warned of *)
PROCEDURE WordSpaces;
VAR r: LONGREAL; warn: BOOLEAN; ch: CHAR;
  b: ARRAY 400 OF CHAR;  (* %f of up to 1.8e308 *)
BEGIN
  IF ((E.env.wsmark # 0) OR (E.env.wswarn # 0)) & (E.env.admod = 0) THEN
    IF E.env.minsps > 0 THEN r := D(E.env.adsp + E.env.minsps)
    ELSE r := D(E.env.adsp + E.env.sps)
    END;
    r := r * (E.env.nwd - 1) / D(LetSpclen());
    warn := (E.env.wswarn # 0)
      & ((r <= E.env.wswarnlwr) OR (r >= E.env.wswarnupr));
    IF warn OR (E.env.wsmark # 0) THEN
      ch := Bin(r);
      wsbin := ORD(ch);
      IF (E.env.wswarn = 2) & warn THEN
        RoffDiag.Start;
        RoffDiag.String("wswarn: wordspace bin ");
        RoffDiag.Char(ch);
        RoffDiag.String(" ratio ");
        RoffReals.F(r, b);
        RoffDiag.String(b);
        RoffDiag.String(" on page ");
        IF I.realpage # NIL THEN RoffDiag.Int(I.realpage())
        ELSE RoffDiag.Int(0)
        END;
        RoffDiag.Ln;
        RoffDiag.End
      END
    END
  END
END WordSpaces;

(* text: a text line, which begins at TroffInput.ch; filled, or
   no-fill's. Called by tbreak, with adflg's 2, to adjust the line
   again (recadj) *)
PROCEDURE Text*;
CONST T1 = 0; T2 = 1; T3 = 2; T4 = 3; Mv = 4; T5 = 5; Adj = 6; Tb = 7;
  T6 = 8; Rtn = 9; Rr = 10;
VAR i, lasti: Tchar; c, k, st, lim: INTEGER; recadj: BOOLEAN; hp: R.Reg;
  b: ARRAY 32 OF CHAR; x: LONGREAL;
BEGIN
  lasti := 0; k := 0; recadj := FALSE;
  IF ODD(E.env.adflg DIV 2) THEN
    ClearAdflg({0, 1});
    recadj := TRUE;
    st := Adj
  ELSE
    E.env.adflg := 0;
    I.nflush := TRUE;
    hp := R.Get(R.HP); hp.val := 0;
    IF (O.dip = O.d) & (NL() = -1) THEN
      Newline(TRUE);
      st := Rr
    ELSE
      E.SetNel;
      IF (E.env.ce # 0) OR (E.env.rj # 0) OR (E.env.fi = 0) THEN
        Nofill;
        st := Rr
      ELSIF E.env.pendw # E.Nil THEN st := T4
      ELSIF E.env.pendt # 0 THEN
        IF spcnt # 0 THEN st := T2 ELSE st := T3 END
      ELSE
        INC(E.env.pendt);
        IF spcnt # 0 THEN st := T2
        ELSE  (* the spaces that begin the line *)
          LOOP
            i := getText();
            IF I.abandoned THEN RETURN END;
            c := C.Cbits(i);
            IF (c # ORD(" ")) & (c # C.Stretch) OR C.IsZbit(i) THEN EXIT END;
            IF ~C.IsAdjSpc(i) THEN
              INC(spcnt);
              IF I.xflag # 0 THEN FT.widthp := Dev.dev.Width(i)
              ELSE FT.widthp := E.env.sps
              END;
              Sethtdp;
              AddHP(FT.widthp);
              lasti := i
            END
          END;
          IF lasti # 0 THEN
            k := Dev.dev.KernAdjust(lasti, i);
            AddHP(k);
            INC(FT.widthp, k)
          END;
          IF I.nlflg THEN st := T1
          ELSE
            I.ch := i;
            IF spcnt # 0 THEN st := T2 ELSE st := T3 END
          END
        END
      END
    END
  END;
  LOOP
    IF I.abandoned THEN RETURN END;
    CASE st OF
    | T1:  (* an empty line *)
      I.nflush := FALSE; E.env.pendt := 0; I.ch := 0; spcnt := 0;
      Callsp;
      st := Rr
    | T2:  (* a line begun with spaces: a break, and an indent *)
      lsn := spcnt;
      glss := spcnt * E.env.sps + k;
      IF lsmac # 0 THEN
        (* .lsm's macro, which finds the spaces in lss and lsn, and the
           line's first character read again, plain *)
        spcnt := 0;
        I.ch := C.Cbits(I.ch);
        IF I.Control(lsmac, FALSE) THEN END;
        st := Rtn
      ELSE
        Tbreak;
        IF I.abandoned THEN RETURN END;
        IF (E.env.nc # 0) OR (E.env.wch # 0) THEN st := Rtn
        ELSE
          INC(E.env.un, glss);
          spcnt := 0;
          E.SetNel;
          IF trap THEN st := Rtn
          ELSIF I.nlflg THEN st := T1
          ELSE st := T3
          END
        END
      END
    | T3:
      IF (E.env.spread # 0) & (E.env.brpnl = 0) THEN st := T5
      ELSIF (E.env.pendw # E.Nil) OR (E.env.wch = 0) THEN st := T4
      ELSE st := Mv
      END
    | T4:
      IF Getword(FALSE) THEN
        IF I.abandoned THEN RETURN END;
        IF E.env.pendw = E.Nil THEN
          IF (E.env.brnl # 0) OR (E.env.brpnl # 0) & (E.env.spread # 0) THEN
            st := Tb
          ELSIF E.env.brpnl # 0 THEN st := T5
          ELSE st := T6
          END
        ELSE st := T6
        END
      ELSIF I.abandoned THEN RETURN
      ELSE st := Mv
      END
    | Mv:
      IF Movword() THEN st := T5 ELSE st := T3 END
    | T5:
      IF I.nlflg THEN E.env.pendt := 0 END;
      st := Adj
    | Adj:  (* the line full: its spaces adjusted *)
      E.env.adsp := 0; E.env.adrem := 0;
      IF E.env.ad # 0 THEN
        Setrhang;
        IF (E.env.admod = 0) & (E.env.lspcur = 0) & (E.env.lshcur = 0)
            & ((E.env.letcalc # 0) OR (E.env.nel < 0))
            & (E.env.lspnc # 0) THEN
          Letshrink
        END;
        (* the C's jst: the spaces' share again while letgrow takes
           some in the letters *)
        LOOP
          IF E.env.nwd = 1 THEN E.env.adsp := E.env.nel
          ELSE E.env.adsp := CDiv(E.env.nel, E.env.nwd - 1)
          END;
          E.env.adsp := CDiv(E.env.adsp, N.hor) * N.hor;
          IF (E.env.admod = 0) & (E.env.lspcur = 0) & (E.env.lshcur = 0) THEN
            IF E.env.letcalc = 0 THEN lim := E.env.letsps - E.env.sps
            ELSE lim := 0
            END;
            IF (E.env.adsp <= lim) OR (Letgrow() = 0) THEN EXIT END
          ELSE EXIT
          END
        END;
        E.env.adrem := E.env.nel - E.env.adsp * (E.env.nwd - 1);
        IF (E.env.admod = 0) & (E.env.nwd = 1) & Msg.Warns(Msg.WarnBreak) THEN
          Msg.Error("can't break line")
        ELSIF (E.env.admod = 0) & spreadwarn
            & (E.env.adsp >= spreadlimit) THEN
          Msg.Begin;
          RoffDiag.String("spreadlimit exceeded, ");
          (* the C's EM: troff's a double here, not made an int;
             nroff's the terminal's t.Em *)
          x := E.env.adsp;
          IF Dev.dev.terminal THEN RoffReals.G(x / N.em(), b)
          ELSE RoffReals.G(x / W.EmPts(E.env.pts), b)
          END;
          RoffDiag.String(b);
          RoffDiag.String("m");
          Msg.End;
          WordSpaces
        ELSE WordSpaces
        END
      END;
      brflg := 1;
      st := Tb
    | Tb:
      Tbreak;
      IF I.abandoned THEN RETURN END;
      E.env.spread := 0;
      IF ~trap & ~recadj & (E.env.brnl = 0) & (E.env.brpnl = 0) THEN st := T3
      ELSE
        IF (E.env.brnl > 0) & (E.env.brnl < MAX(INTEGER)) THEN
          DEC(E.env.brnl)
        END;
        IF (E.env.brpnl > 0) & (E.env.brpnl < MAX(INTEGER)) THEN
          DEC(E.env.brpnl)
        END;
        IF ~I.nlflg THEN st := Rtn ELSE st := T6 END
      END
    | T6:
      E.env.pendt := 0;
      Ckul;
      st := Rtn
    | Rtn:
      I.nflush := FALSE;
      st := Rr
    | Rr:
      IF Cond.chomp THEN
        Cond.chomp := FALSE;
        chompend := TRUE
      END;
      EXIT
    END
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
  (* The C's "if (woff) wbt(0)" ends the open block of a diversion
     still being made with a 0. Here nothing is left to end: a
     diversion's text is always followed by zeros (its new space is
     zeroed, and a nested one's start writes a 0 and steps back). *)
  IF E.env.pendw # E.Nil THEN
    IF Getword(TRUE) THEN END
  END;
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
    Dev.dev.Ptlead; O.Flusho;
    RETURN FALSE
  END;
  Dev.dev.Pttrailer;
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
PROCEDURE RegD(VAR v: R.Value); BEGIN v.i := Place() END RegD;
PROCEDURE RegU(VAR v: R.Value); BEGIN v.i := E.env.fi END RegU;
PROCEDURE RegLs(VAR v: R.Value); BEGIN v.i := E.env.ls END RegLs;
PROCEDURE RegVpt(VAR v: R.Value); BEGIN v.i := vpt END RegVpt;
PROCEDURE RegNs(VAR v: R.Value); BEGIN v.i := O.dip.nls END RegNs;
PROCEDURE RegLss(VAR v: R.Value); BEGIN v.i := glss END RegLss;
PROCEDURE RegLsn(VAR v: R.Value); BEGIN v.i := lsn END RegLsn;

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
  N.vpos := Place;
  spreadlimit := 3 * N.em();  (* init2's *)
  SetNL(-1);  (* init0, init2: no page begun *)
  T.Set("blm", CaseBlm); T.Set("lsm", CaseLsm); T.Set("br", CaseBr);
  T.Set("sp", CaseSp0); T.Set("fi", CaseFi);
  T.Set("nf", CaseNf); T.Set("ls", CaseLs); T.Set("fl", CaseFl);
  R.Enter(".v", RegV); R.Enter(".p", RegP); R.Enter(".t", RegT);
  R.Enter(".o", RegO); R.Enter(".l", RegL); R.Enter(".i", RegI);
  R.Enter(".n", RegN); R.Enter(".a", RegA); R.Enter(".h", RegH);
  R.Enter(".d", RegD); R.Enter(".u", RegU); R.Enter(".L", RegLs);
  R.Enter(".P", RegPrint); R.Enter(".vpt", RegVpt);
  R.Enter(".pn", RegPn); R.Enter(".int", RegInt); R.Enter(".ns", RegNs);
  R.Enter("lss", RegLss); R.Enter("lsn", RegLsn);
  T.text := Text; T.ejectDue := EjectDue; T.eject := MainEject;
  T.noEject := NoEject;
  I.doneWords := DoneWords; I.doneBreak := DoneBreak;
  I.eject := DoneEject; I.nextPage := NextPage; I.trailer := Trailer;
  I.ejectWait := EjectWait
END Init;

BEGIN
  getText := I.Getch; lvmot := 0;
  wsbin := 0; padj := 0; parword := NIL; parfmt := NIL;
  pl := 0; defaultpl := 0; vpt := 1; ejf := 0; ejl := 0; trap := FALSE; brflg := 0;
  totout := 1; pfrom := 1; pto := 10000;
  pnlist[0] := -1;
  FOR pnp := 1 TO NPN - 1 DO pnlist[pnp] := 0 END;
  pnp := 0; npn := 1; npnflg := TRUE; nofeed := FALSE; stop := 0; dpn := -1;
  blmac := 0; chompend := FALSE; over := FALSE; sfont := 0; spreadwarn := FALSE;
  spreadlimit := 0; spcnt := 0; glss := 0; lsn := 0; hyp := 0; nhyp := 0
END TroffLine.

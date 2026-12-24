MODULE TroffEnv;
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
 *)
(*
 * Changes Copyright (c) 2014, 2015 Carsten Kunze <carsten.kunze at arcor.de>
 *)
(*
 * Portions Copyright (c) 2017 Roy Fisher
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
 *)
(*
 * Portions Copyright (c) 2014, 2015 Carsten Kunze
 *)
(*
 * Portions Copyright (c) 2017 Roy Fisher
 *)
(*
 * Copyright 2002 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "ni.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)ni.c	1.47 (gritter) 12/17/06
 *)
(*
 * Copyright 2003 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "tdef.h	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)tdef.h	1.165 (gritter) 10/23/09
 *)
(*
 * Portions Copyright (c) 2014 Carsten Kunze <carsten.kunze@arcor.de>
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
(* troff's environments: tdef.h's struct env and struct inlev as
   records, with ni.c's first values of env; n1.c's start of them
   (init, after "initenv = env"); and n5.c's findev, caseev, caseevc
   (once getev has read their argument), evc and relsev, and n7.c's
   setnel, which evc calls. n4.c's \n[.ev] is Name. CDDL, as they
   are. Reading the argument (getev) is the input's (Phase 7.3); the
   fields are set and read by the phases that port what uses them.

   n5.c's evcline is declared in ext.h but called nowhere (2e9b0c6),
   so it isn't ported.

   The C's line, word and paragraph arrays are arrays here, and its
   pointers into them (linep, wordp, wdend, wdstart, pendw) are
   indexes; an index of Nil is the C's NULL. hyptr's pointers carry a
   kind of hyphen in their two low bits, so an entry is 4 * the index
   + the kind, and 0 is the C's NULL (no hyphen is ever at word[0]). A record assignment
   copies the arrays' pointers, as the C's struct copy does.

   Environments 0, 1 and 2 are numbered, as the C keeps them in
   corebuf; heirloom's others (a name, or with xflag a number from 3)
   are entries added as they are first used, each with the number
   -1-i, i its place, which ev holds while it is current, or, for a
   number from 3, the number. *)

IMPORT RoffDiag, RoffStrings, TroffChars, TroffMsg;

CONST
  NEV* = 3;  (* the numbered environments *)
  EVLSZ* = 10;  (* the push-down list's limit, without xflag *)
  NHYP* = 40;  (* hyphens in a word *)
  NTAB* = 40;  (* tab stops *)
  NSENT* = 40;  (* sentence-end characters, and the like *)
  Nil* = -1;  (* an index that points nowhere: NULL *)
  PgNewIn* = 1;  PgNewLl* = 2;  (* pgflags: a word after .in, .ll *)

  PS = 10;  FT = 1;  (* the first point size and font *)
  OHC = 20;  IMP = 4;  (* \% and the impossible character, tdef.h's 024 and 04 *)

  (* what Ev did *)
  Done* = 0;
  Cannot* = 1;  (* "cannot do ev.": troff stops, with 040 *)
  CannotFlushed* = 2;  (* as Cannot, after a flusho *)

TYPE
  Tchar = TroffChars.Tchar;
  String = RoffStrings.String;
  Tchars* = POINTER TO ARRAY OF Tchar;
  Ints* = POINTER TO ARRAY OF INTEGER;
  Reals* = POINTER TO ARRAY OF REAL;

  (* a level of \@{, which \@} goes back to: struct inlev *)
  InLev* = RECORD
    apts*, apts1*, pts*, pts1*, font*, font1*, cc*, c2*, ohc*, hyf*,
    tabc*, dotc*, dpenal*: INTEGER
  END;
  InLevs* = POINTER TO ARRAY OF InLev;

  (* a hyphenation dictionary (dicthnj), which hyphenation's module
     extends *)
  Dict* = POINTER TO DictDesc;
  DictDesc* = RECORD END;

  (* an environment: struct env, its fields in its order, without the
     C's underscores. The fields troff alone has (not nroff) are from
     minsps to wswarnupr. *)
  Env* = RECORD
    ics*, sps*, ses*, spacesz*, sesspsz*: INTEGER;
    minsps*, minspsz*, letspsz*, letsps*, lspmin*, lspmax*, lspnc*,
    lsplow*, lsphigh*, lspcur*, lsplast*, lshmin*, lshmax*, lshwid*,
    lshlow*, lshhigh*, lshcur*: INTEGER;
    adjlapenalty*, adjlathreshold*, adjpenalty*, adjthreshold*,
    adjthreshupr*, elppen*, exhyp*: LONGREAL;
    lastlinestretch*, letcalc*: INTEGER;
    letlimlwr*, letlimupr*: LONGREAL;
    letpen*: INTEGER;
    letpenlwr*, letpenupr*, letstren*, letthreshlwr*, letthreshupr*,
    linepenalty*: LONGREAL;
    looseness*, overrunmin*: INTEGER;
    overrunpenalty*, overrunthreshold*: LONGREAL;
    rhanglevel*, wscalc*: INTEGER;
    wslwr*: LONGREAL;
    wsmark*: INTEGER;
    wsmin*, wsupr*: LONGREAL;
    wswarn*: INTEGER;
    wswarnlwr*, wswarnupr*: LONGREAL;
    fldcnt*, lss*, lss1*, ll*, ll1*, lt*, lt1*: INTEGER;
    ic*: Tchar;
    icf*: INTEGER;
    chbits*, spbits*, nmbits*: Tchar;
    apts*, apts1*, pts*, pts1*, font*, font1*, ls*, ls1*, ad*, nms*,
    ndf*, fi*, cc*, c2*, ohc*, tdelim*, hyf*, hyoff*, hlm*, hlc*,
    hylen*: INTEGER;
    hypp*, hypp2*, hypp3*, hypp4*: REAL;
    un1*, tabc*, dotc*, adsp*, adrem*, lastl*, nel*, admod*, adflg*,
    adspc*, pa*: INTEGER;
    wordp*: INTEGER;  (* in word *)
    spflg*, seflg*: INTEGER;
    linep*: INTEGER;  (* in line *)
    wdend*, wdstart*: INTEGER;  (* in word *)
    wne*, wsp*, ne*, nc*, nb*, lnmod*, nwd*, nn*, ni*, ul*, cu*, ce*,
    rj*, brnl*, brpnl*, in*, in1*, un*, wch*, rhang*, pendt*: INTEGER;
    pendw*: INTEGER;  (* in word *)
    pendnf*, spread*, dpenal*, it*, itc*, itmac*, lnsize*, wdsize*,
    pgsize*, pgcsize*, pgssize*, pgchars*, pgspacs*, pgwords*,
    pglines*, pglnout*, pshapes*, pgne*, pglastw*, linkin*, linkout*,
    linkhp*: INTEGER;
    hylang*: String;
    dicthnj*: Dict;
    hyext*: INTEGER;
    hcode*: Ints;
    nhcode*: INTEGER;
    lpfx*: Tchars;
    nlpfx*, shc*: INTEGER;
    stopch*: Tchar;
    cht*, cdp*, maxcht*, maxcdp*, wdhyf*: INTEGER;
    hyptr*: ARRAY NHYP OF INTEGER;  (* in word, 4 * index + kind *)
    tabtab*: ARRAY NTAB OF INTEGER;
    sentch*, transch*, breakch*, nhych*, connectch*,
    elpch*: ARRAY NSENT OF INTEGER;
    line*, word*: Tchars;
    wdpenal*: Ints;
    (* wdpenal's entries from wdpenalHi on are 0: getword clears it
       only that far, where the C clears it all with memset, a loop of
       540 for every word here, 22% of nroff's instructions (PLAN.md,
       Phase 14.2) *)
    wdpenalHi*: INTEGER;
    para*, parsp*: Tchars;
    pgwordp*, pgspacp*, pgwordw*, pghyphw*, pgadspc*, pglsphc*, pgopt*,
    pgspacw*: Ints;
    pglgsc*, pglgec*, pglgsw*, pglgew*, pglgsh*, pglgeh*: Tchars;
    pgin*, pgll*, pgwdin*, pgwdll*, pglno*, pgflags*: Ints;
    pgpenal*: Reals;
    ninlev*, ainlev*: INTEGER;
    inlevp*: InLevs;
    evname*: String  (* its name, as \n[.ev] gives it, once it has
      been switched to; NIL before *)
  END;

  (* one of heirloom's environments past the numbered ones: evp[i] and
     evnames[i] *)
  Extra = POINTER TO ExtraDesc;
  ExtraDesc = RECORD
    number: INTEGER;  (* -1-i if it has a name, else its number *)
    name: String;  (* or NIL *)
    e: Env
  END;
  Extras = POINTER TO ARRAY OF Extra;

VAR
  env*: Env;  (* the current environment *)
  initenv-: Env;  (* env as troff began, for the environments added *)
  ev-: INTEGER;  (* the current environment's number *)
  numbered: ARRAY NEV OF Env;  (* corebuf's, saved while not current *)
  evp: Extras;
  nextra: INTEGER;  (* the entries of evp in use: Nev-NEV *)
  evlist: Ints;  (* the push-down list, evlist[0..evi-1] *)
  evi: INTEGER;

(* Sets env as ni.c's initializer does; the rest is 0, NIL, or (the
   indexes) Nil *)
PROCEDURE Initial(VAR e: Env);
VAR i: INTEGER;
BEGIN
  e.ics := 0; e.sps := 0; e.ses := 0; e.spacesz := 0; e.sesspsz := 0;
  e.minsps := 0; e.minspsz := 0; e.letspsz := 0; e.letsps := 0;
  e.lspmin := 0; e.lspmax := 0; e.lspnc := 0; e.lsplow := 0;
  e.lsphigh := 0; e.lspcur := 0; e.lsplast := 0; e.lshmin := 0;
  e.lshmax := 0; e.lshwid := 0; e.lshlow := 0; e.lshhigh := 0;
  e.lshcur := 0;
  e.adjlapenalty := 0.0; e.adjlathreshold := 1.0; e.adjpenalty := 0.0;
  e.adjthreshold := 0.5; e.adjthreshupr := 0.0; e.elppen := 0.0;
  e.exhyp := 0.0; e.lastlinestretch := 0; e.letcalc := 0;
  e.letlimlwr := 1.0; e.letlimupr := 1.0; e.letpen := 0;
  e.letpenlwr := 0.01D0; e.letpenupr := 0.01D0; e.letstren := 1.0;
  e.letthreshlwr := 1.0; e.letthreshupr := 1.0; e.linepenalty := 0.0;
  e.looseness := 0; e.overrunmin := 0; e.overrunpenalty := 0.0;
  e.overrunthreshold := 0.25; e.rhanglevel := 0; e.wscalc := 0;
  e.wslwr := 0.0; e.wsmark := 0; e.wsmin := 0.0; e.wsupr := 1.6D0;
  e.wswarn := 0; e.wswarnlwr := 0.667D0; e.wswarnupr := 1.50;
  e.fldcnt := 0; e.lss := 0; e.lss1 := 0; e.ll := 0; e.ll1 := 0;
  e.lt := 0; e.lt1 := 0; e.ic := 0; e.icf := 0;
  e.chbits := 0; e.spbits := 0; e.nmbits := 0;
  e.apts := PS; e.apts1 := PS; e.pts := PS; e.pts1 := PS;
  e.font := FT; e.font1 := FT; e.ls := 1; e.ls1 := 1; e.ad := 1;
  e.nms := 1; e.ndf := 1; e.fi := 1; e.cc := ORD(".");
  e.c2 := ORD("'"); e.ohc := OHC; e.tdelim := IMP; e.hyf := 1;
  e.hyoff := 0; e.hlm := -1; e.hlc := 0; e.hylen := 5;
  e.hypp := 0.0; e.hypp2 := 0.0; e.hypp3 := 0.0; e.hypp4 := 0.0;
  e.un1 := -1; e.tabc := 0; e.dotc := ORD("."); e.adsp := 0;
  e.adrem := 0; e.lastl := 0; e.nel := 0; e.admod := 0; e.adflg := 0;
  e.adspc := 0; e.pa := 0; e.wordp := Nil; e.spflg := 0; e.seflg := 0;
  e.linep := Nil; e.wdend := Nil; e.wdstart := Nil;
  e.wne := 0; e.wsp := 0; e.ne := 0; e.nc := 0; e.nb := 0;
  e.lnmod := 0; e.nwd := 0; e.nn := 0; e.ni := 0; e.ul := 0; e.cu := 0;
  e.ce := 0; e.rj := 0; e.brnl := 0; e.brpnl := 0; e.in := 0;
  e.in1 := 0; e.un := 0; e.wch := 0; e.rhang := 0; e.pendt := 0;
  e.pendw := Nil; e.pendnf := 0; e.spread := 0; e.dpenal := 0;
  e.it := 0; e.itc := 0; e.itmac := 0; e.lnsize := 0; e.wdsize := 0;
  e.pgsize := 0; e.pgcsize := 0; e.pgssize := 0; e.pgchars := 0;
  e.pgspacs := 0; e.pgwords := 0; e.pglines := 0; e.pglnout := 0;
  e.pshapes := 0; e.pgne := 0; e.pglastw := 0; e.linkin := 0;
  e.linkout := 0; e.linkhp := 0;
  e.hylang := NIL; e.dicthnj := NIL; e.hyext := 0;
  e.hcode := NIL; e.nhcode := 0; e.lpfx := NIL; e.nlpfx := 0;
  e.shc := 0; e.stopch := 0;
  e.cht := 0; e.cdp := 0; e.maxcht := 0; e.maxcdp := 0; e.wdhyf := 0;
  FOR i := 0 TO NHYP - 1 DO e.hyptr[i] := 0 END;
  FOR i := 0 TO NTAB - 1 DO e.tabtab[i] := 0 END;
  FOR i := 0 TO NSENT - 1 DO
    e.sentch[i] := 0; e.transch[i] := 0; e.breakch[i] := 0;
    e.nhych[i] := 0; e.connectch[i] := 0; e.elpch[i] := 0
  END;
  e.line := NIL; e.word := NIL; e.wdpenal := NIL; e.wdpenalHi := 0;
  e.para := NIL; e.parsp := NIL;
  e.pgwordp := NIL; e.pgspacp := NIL; e.pgwordw := NIL;
  e.pghyphw := NIL; e.pgadspc := NIL; e.pglsphc := NIL; e.pgopt := NIL;
  e.pgspacw := NIL; e.pglgsc := NIL; e.pglgec := NIL; e.pglgsw := NIL;
  e.pglgew := NIL; e.pglgsh := NIL; e.pglgeh := NIL; e.pgin := NIL;
  e.pgll := NIL; e.pgwdin := NIL; e.pgwdll := NIL; e.pglno := NIL;
  e.pgflags := NIL; e.pgpenal := NIL;
  e.ninlev := 0; e.ainlev := 0; e.inlevp := NIL; e.evname := NIL
END Initial;

(* nroff's environment: tdef.h makes its letter spacing and shrinking,
   its paragraph's penalties and its word-space settings the constant
   0 under NROFF, so their registers read 0 (or 100 - 0) and nothing
   changes them; set before Start copies env *)
PROCEDURE NoLetters*;
BEGIN
  env.adjlathreshold := 0.0; env.adjthreshold := 0.0;
  env.letlimlwr := 0.0; env.letlimupr := 0.0;
  env.letpenlwr := 0.0; env.letpenupr := 0.0; env.letstren := 0.0;
  env.letthreshlwr := 0.0; env.letthreshupr := 0.0;
  env.overrunthreshold := 0.0;
  env.wsupr := 0.0; env.wswarnlwr := 0.0; env.wswarnupr := 0.0
END NoLetters;

(* Starts the environments from env as troff's start has set it:
   n1.c's init, from "initenv = env" *)
PROCEDURE Start*;
VAR i: INTEGER;
BEGIN
  initenv := env;
  FOR i := 0 TO NEV - 1 DO numbered[i] := env END
END Start;

(* \n[.ev]: the current environment's name, "0" if it has none yet *)
PROCEDURE Name*(): String;
BEGIN
  IF env.evname # NIL THEN RETURN env.evname END;
  RETURN RoffStrings.New("0")
END Name;

(* findev: TRUE if the environment number names, or name if not NIL,
   is there. A name found, or not, makes number its entry's -1-i, or
   the next entry's; a number from NEV not found makes number the next
   entry's too. A negative number is an entry's, which the C takes on
   trust; here one past the entries isn't there (decision 11). *)
PROCEDURE Find(VAR number: INTEGER; name: String): BOOLEAN;
VAR i: INTEGER;
BEGIN
  IF number < 0 THEN
    RETURN -1 - number < nextra
  ELSIF name # NIL THEN
    i := 0;
    WHILE (i < nextra) &
        ((evp[i].name = NIL) OR ~RoffStrings.Equal(evp[i].name^, name^)) DO
      INC(i)
    END;
    number := -1 - i;
    RETURN i < nextra
  ELSIF number >= NEV THEN
    i := 0;
    WHILE (i < nextra) &
        ((evp[i].name # NIL) OR (evp[i].number # number)) DO
      INC(i)
    END;
    IF i = nextra THEN number := -1 - i END;
    RETURN i < nextra
  ELSE
    RETURN TRUE
  END
END Find;

(* The saved environment number, which Find has found, into e *)
PROCEDURE Load(number: INTEGER; VAR e: Env);
VAR i: INTEGER;
BEGIN
  IF number < 0 THEN e := evp[-1 - number].e
  ELSIF number < NEV THEN e := numbered[number]
  ELSE
    i := 0; WHILE evp[i].number # number DO INC(i) END;
    e := evp[i].e
  END
END Load;

(* e saved as the environment number, which Find has found *)
PROCEDURE Save(number: INTEGER; VAR e: Env);
VAR i: INTEGER;
BEGIN
  IF number < 0 THEN evp[-1 - number].e := e
  ELSIF number < NEV THEN numbered[number] := e
  ELSE
    i := 0; WHILE evp[i].number # number DO INC(i) END;
    evp[i].e := e
  END
END Save;

(* Adds an environment, as initenv, numbered number and named name *)
PROCEDURE Add(number: INTEGER; name: String);
VAR x: Extras; i: INTEGER;
BEGIN
  IF evp = NIL THEN NEW(evp, 4)
  ELSIF nextra = LEN(evp^) THEN
    NEW(x, 2 * nextra);
    FOR i := 0 TO nextra - 1 DO x[i] := evp[i] END;
    evp := x
  END;
  NEW(evp[nextra]);
  evp[nextra].number := number; evp[nextra].name := name;
  evp[nextra].e := initenv;
  INC(nextra)
END Add;

(* "%d" of i *)
PROCEDURE Itoa(i: INTEGER): String;
VAR buf: ARRAY 12 OF CHAR; j, k: INTEGER; s: String; n: LONGINT;
BEGIN
  j := 0; n := ABS(LONG(i));
  REPEAT
    buf[j] := CHR(ORD("0") + SHORT(n MOD 10)); n := n DIV 10;
    INC(j)
  UNTIL n = 0;
  IF i < 0 THEN buf[j] := "-"; INC(j) END;
  NEW(s, j + 1); k := 0;
  WHILE j > 0 DO DEC(j); s[k] := buf[j]; INC(k) END;
  s[k] := 0X;
  RETURN s
END Itoa;

(* .ev: caseev, once getev has read its argument: valid FALSE if there
   was none (or no number, or an empty name), else the number nxev or
   the name, name. ext is xflag # 0. On Cannot or CannotFlushed,
   "cannot do ev." has been given, and troff stops (done2 or edone,
   040), CannotFlushed after the output is flushed (flusho).

   With the list empty, it says "environment stack underflow", where
   the C says nothing, as groff does (PLAN.md, Phase 7.2, chunk 3,
   #3b). A number from NEV is looked up before it is added, where the
   C adds it only if it is past the entries made, and otherwise can't
   switch to one not yet made (#2a). *)
PROCEDURE Ev*(valid: BOOLEAN; nxev: INTEGER; name: String;
  ext: BOOLEAN): INTEGER;
VAR x: Ints; i, k: INTEGER;
BEGIN
  IF ~valid THEN
    IF evi = 0 THEN
      TroffMsg.Error("environment stack underflow"); RETURN Done
    END;
    DEC(evi); nxev := evlist[evi]; name := NIL
  ELSE
    IF ~ext & ((nxev >= NEV) OR (nxev < 0) OR (evi >= EVLSZ)) THEN
      TroffMsg.Error("cannot do ev."); RETURN Cannot
    END;
    IF (evlist = NIL) OR (evi >= LEN(evlist^)) THEN
      NEW(x, evi + 1);
      FOR i := 0 TO evi - 1 DO x[i] := evlist[i] END;
      evlist := x
    END;
    IF name # NIL THEN
      IF ~Find(nxev, name) THEN Add(nxev, name) END
    ELSIF nxev >= NEV THEN
      k := nxev;
      IF ~Find(k, NIL) THEN Add(nxev, NIL) END
    END;
    IF (name = NIL) & (nxev < 0) THEN
      TroffMsg.Error("cannot do ev."); RETURN CannotFlushed
    END;
    evlist[evi] := ev; INC(evi)
  END;
  IF ev = nxev THEN RETURN Done END;
  IF ~Find(nxev, name) THEN
    TroffMsg.Error("cannot do ev."); RETURN Cannot
  END;
  Save(ev, env);
  Load(nxev, env);
  ev := nxev;
  IF env.evname = NIL THEN
    IF name # NIL THEN env.evname := name ELSE env.evname := Itoa(ev) END
  END;
  RETURN Done
END Ev;

(* setnel: a line begun anew, if nothing is in it *)
PROCEDURE SetNel*;
BEGIN
  IF env.nc = 0 THEN
    env.linep := 0;
    IF (env.un1 >= 0) & ((env.pgwords = 0) OR (env.pglines # 0)) THEN
      env.un := env.un1; env.un1 := -1
    END;
    env.nel := env.ll - env.un;
    env.rhang := 0; env.ne := 0; env.adsp := 0; env.adrem := 0;
    env.adspc := 0;
    env.lsplow := 0; env.lsphigh := 0; env.lspcur := 0;
    env.lsplast := 0; env.lspnc := 0; env.fldcnt := 0;
    env.lshwid := 0; env.lshhigh := 0; env.lshlow := 0; env.lshcur := 0;
    env.cht := 0; env.cdp := 0
  END
END SetNel;

(* growpgsize: the paragraph's arrays of words, by 20 more, keeping
   what they hold. The C's realloc failing is "out of memory justifying
   paragraphs"; here NEW halts *)
PROCEDURE GrowPg*;
VAR n: INTEGER;

  PROCEDURE GrowInts(VAR a: Ints);
  VAR b: Ints; i: INTEGER;
  BEGIN
    NEW(b, n);
    IF a # NIL THEN FOR i := 0 TO SHORT(LEN(a^)) - 1 DO b[i] := a[i] END END;
    a := b
  END GrowInts;

  PROCEDURE GrowTchars(VAR a: Tchars);
  VAR b: Tchars; i: INTEGER;
  BEGIN
    NEW(b, n);
    IF a # NIL THEN FOR i := 0 TO SHORT(LEN(a^)) - 1 DO b[i] := a[i] END END;
    a := b
  END GrowTchars;

  PROCEDURE GrowReals(VAR a: Reals);
  VAR b: Reals; i: INTEGER;
  BEGIN
    NEW(b, n);
    IF a # NIL THEN FOR i := 0 TO SHORT(LEN(a^)) - 1 DO b[i] := a[i] END END;
    a := b
  END GrowReals;

BEGIN
  INC(env.pgsize, 20); n := env.pgsize;
  GrowInts(env.pgwordp); GrowInts(env.pgwordw); GrowInts(env.pghyphw);
  GrowInts(env.pgadspc); GrowInts(env.pglsphc); GrowInts(env.pgopt);
  GrowInts(env.pgspacp); GrowInts(env.pgspacw);
  GrowTchars(env.pglgsc); GrowTchars(env.pglgec); GrowTchars(env.pglgsw);
  GrowTchars(env.pglgew); GrowTchars(env.pglgsh); GrowTchars(env.pglgeh);
  GrowInts(env.pgin); GrowInts(env.pgll); GrowInts(env.pgwdin);
  GrowInts(env.pgwdll);
  GrowInts(env.pgflags); GrowInts(env.pglno); GrowReals(env.pgpenal)
END GrowPg;

(* relsev: lets go of e's line, word and paragraph, and its .hcode *)
PROCEDURE Release*(VAR e: Env);
BEGIN
  e.hcode := NIL; e.nhcode := 0;
  e.line := NIL; e.lnsize := 0;
  e.word := NIL; e.wdpenal := NIL; e.wdpenalHi := 0; e.wdsize := 0;
  e.para := NIL; e.pgcsize := 0;
  e.pgwordp := NIL; e.pgwordw := NIL; e.pghyphw := NIL;
  e.pgadspc := NIL; e.pglsphc := NIL; e.pgopt := NIL; e.pgspacw := NIL;
  e.pgspacp := NIL; e.pglgsc := NIL; e.pglgec := NIL; e.pglgsw := NIL;
  e.pglgew := NIL; e.pglgsh := NIL; e.pglgeh := NIL; e.pgin := NIL;
  e.pgll := NIL; e.pgwdin := NIL; e.pgwdll := NIL; e.pgflags := NIL;
  e.pglno := NIL; e.pgpenal := NIL; e.pgsize := 0;
  e.inlevp := NIL; e.ninlev := 0; e.ainlev := 0
END Release;

(* evc: env becomes a copy of sp's settings, keeping its name, with
   its own .hcode and .lpfx, and no line, word or paragraph begun.
   The C leaves ninlev and ainlev as sp's with inlevp NULL, which \@}
   then reads through; here they are 0, no \@{ open (decision 11). *)
PROCEDURE Copy*(VAR sp: Env);
VAR name: String; h: Ints; p: Tchars; i: INTEGER;
BEGIN
  name := env.evname;
  env := sp;
  env.evname := name;
  IF sp.hcode # NIL THEN
    NEW(h, env.nhcode);
    FOR i := 0 TO env.nhcode - 1 DO h[i] := sp.hcode[i] END;
    env.hcode := h
  END;
  IF sp.lpfx # NIL THEN
    NEW(p, env.nlpfx);
    FOR i := 0 TO env.nlpfx - 1 DO p[i] := sp.lpfx[i] END;
    env.lpfx := p
  END;
  env.pendnf := 0; env.pendw := Nil; env.pendt := 0; env.wch := 0;
  env.wne := 0; env.wsp := 0; env.wdstart := Nil; env.wdend := Nil;
  env.lnsize := 0; env.line := NIL; env.linep := Nil;
  env.wdsize := 0; env.word := NIL; env.wdpenal := NIL;
  env.wdpenalHi := 0;
  env.wordp := Nil; env.spflg := 0; env.seflg := 0; env.ce := 0;
  env.rj := 0; env.pgsize := 0; env.pgcsize := 0; env.pgssize := 0;
  env.pglines := 0; env.pgwords := 0; env.pgchars := 0;
  env.pgspacs := 0; env.para := NIL; env.parsp := NIL;
  env.pgwordp := NIL; env.pgspacp := NIL; env.pgwordw := NIL;
  env.pghyphw := NIL; env.pgadspc := NIL; env.pglsphc := NIL;
  env.pgopt := NIL; env.pgspacw := NIL; env.pglgsc := NIL;
  env.pglgec := NIL; env.pglgsw := NIL; env.pglgew := NIL;
  env.pglgsh := NIL; env.pglgeh := NIL; env.pgin := NIL;
  env.pgll := NIL; env.pgwdin := NIL; env.pgwdll := NIL;
  env.pgflags := NIL; env.pglno := NIL; env.pgpenal := NIL;
  env.inlevp := NIL; env.ninlev := 0; env.ainlev := 0;
  IF env.brnl < MAX(INTEGER) THEN env.brnl := 0 END;
  IF env.brpnl < MAX(INTEGER) THEN env.brpnl := 0 END;
  env.nn := 0; env.ndf := 1; env.nms := 1; env.ni := 0; env.ul := 0;
  env.cu := 0; env.it := 0; env.itc := 0; env.itmac := 0; env.nc := 0;
  env.un := 0; env.un1 := -1; env.nwd := 0; env.hyoff := 0;
  env.nb := 0; env.spread := 0; env.lnmod := 0; env.hlc := 0;
  env.cht := 0; env.cdp := 0; env.maxcht := 0; env.maxcdp := 0;
  SetNel
END Copy;

(* .evc: caseevc, once getev has read its argument, as for Ev.

   An environment that isn't there is "cannot copy from nonexistent
   environment 'x'", where the C says nothing, as groff does (PLAN.md,
   Phase 7.2, chunk 3, #3b). The current environment is left as it
   is, as groff leaves it, where the C copies its saved copy, as it was
   when last switched from (#1a). *)
PROCEDURE Evc*(valid: BOOLEAN; nxev: INTEGER; name: String);
VAR sp: Env; n: INTEGER;
BEGIN
  IF valid THEN
    n := nxev;
    IF ~Find(nxev, name) THEN
      IF name = NIL THEN name := Itoa(n) END;
      TroffMsg.Begin;
      RoffDiag.String("cannot copy from nonexistent environment '");
      RoffDiag.String(name^); RoffDiag.Char("'");
      TroffMsg.End
    ELSIF nxev # ev THEN
      Load(nxev, sp);
      Release(env);
      Copy(sp)
    END
  END
END Evc;

BEGIN
  Initial(env); initenv := env;
  ev := 0; evp := NIL; nextra := 0; evlist := NIL; evi := 0
END TroffEnv.

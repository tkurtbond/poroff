MODULE TroffMain;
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
 * Copyright 2004 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "n3.c	1.11	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)n3.c	1.181 (gritter) 10/23/09
 *)
(*
 * Changes Copyright (c) 2014 Steffen Nurpmeso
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
(* TroffMain: troff's requests, and its main loop. From ni.c:
   initcontab; n3.c: longrequests, and _growcontab's entering of them;
   n1.c: mainloop, casexflag, casecp; n5.c: casecc, casec2, caseem,
   casenop (through TroffCond's ReadRest), getev, and caseev's and caseevc's
   reading of their argument; n4.c: _setn's .x, .y and .ev. CDDL, as
   they are.

   Every request's name is entered when the module starts, in the C's
   order, so that names are numbered and placed as in the C: first
   initcontab's 90, then longrequests' 122 (nroff's .utf8conv left
   out). A request not yet ported does nothing (Unported) until the
   layer that ports it sets its action with Set (the user chose #1a,
   PLAN.md, Phase 7.4).

   Run is the main loop. Where the C's longjmp lands in it (setjmp),
   Run sees abandoned and calls TroffInput.Resume, and returns when
   troff is to exit, with TroffInput.error its status. What the main
   loop does with a text line, a transparent line, and a page whose
   end is due, are hooks of the layers above. *)

IMPORT C := TroffChars, I := TroffInput, Ma := TroffMacros,
  E := TroffEnv, Cp := TroffCopy, Es := TroffEscapes, N := TroffNum,
  R := TroffRegs, Msg := TroffMsg, Names := TroffNames,
  Cond := TroffCond, St := TroffStreams,
  Str := TroffStrings, RoffStrings;

CONST
  Nl = 10;
  Revision = "8.77";  (* version.c's revision, which .Y gives *)
  Looping = 20;  (* the pages a macro's end may end in a row before
    "job looping" *)

TYPE
  Tchar = C.Tchar;
  Hook* = PROCEDURE;

VAR
  picRequest*: PROCEDURE (j: INTEGER): BOOLEAN;  (* nroff's pictures
    (TroffPic): TRUE for .PS, which begins one (a .do in one ends it,
    and is -x's .do still); NIL on the typesetter *)
  picNextLine*: PROCEDURE;  (* nroff's: a picture ended by .do drawn
    at the main loop's next line *)
  xflag0: INTEGER;  (* the -x each pass of the main loop begins with,
    as .xflag and .cp set it: _xflag *)

  (* the layers above *)
  text*: Hook;  (* text(): the text line that begins at TroffInput.ch;
    if NIL, it is read and dropped *)
  transparent*: PROCEDURE (i: Tchar);  (* pchar with tflg set: a
    character of a line begun by \!, the newline that ends it the
    last *)
  ejectDue*: PROCEDURE (tailCnt: INTEGER): BOOLEAN;  (* mainloop's test
    of dip == d && ejf && tailCnt <= ejl, tailCnt the tail_cnt of
    the frame below the text at its end; NIL: never *)
  eject*: Hook;  (* trap 0, and eject(0): a page ended at a macro's
    end *)
  noEject*: Hook;  (* ejf 0, after "job looping" *)
  newCache*: Hook;  (* zapwcache(1): the widths, made anew when .xflag
    and .cp change gflag *)

(* The requests *)

(* What a request not yet ported does: nothing, the rest of its line
   left to the main loop's flushi *)
PROCEDURE Unported;
END Unported;

(* Sets the action of the request name, which troff's start entered *)
PROCEDURE Set*(name: ARRAY OF CHAR; f: Ma.Request);
VAR p: Ma.Macro;
BEGIN
  p := Ma.FindMx(Names.Make(name));
  ASSERT(p # NIL);
  Ma.SetRequest(p, f)
END Set;

(* .cc: casecc *)
PROCEDURE CaseCc;
BEGIN
  E.env.cc := Cp.Chget(ORD("."))
END CaseCc;

(* .c2: casec2 *)
PROCEDURE CaseC2;
BEGIN
  E.env.c2 := Cp.Chget(ORD("'"))
END CaseC2;

(* .em: caseem *)
PROCEDURE CaseEm;
BEGIN
  INC(I.lgf);
  IF I.Skip(TRUE) THEN END;
  I.em := I.Getrq({0})
END CaseEm;

(* .nop: casenop. With nothing after it, the C pushes its newline
   back, which the main loop reads as a blank text line; here, as in
   groff, the line just ends (the user's #1b, PLAN.md, Phase 7.4,
   chunk 1). *)
PROCEDURE CaseNop;
BEGIN
  Cond.ReadRest;
  IF C.Cbits(I.ch) = Nl THEN I.ch := 0 END
END CaseNop;

(* .xflag: casexflag *)
PROCEDURE CaseXflag;
VAR i: INTEGER;
BEGIN
  IF (I.gflag = 1) & (newCache # NIL) THEN newCache END;
  I.gflag := 0;
  R.SetNr(".g", I.gflag, 0);
  N.gemu := FALSE;
  IF I.Skip(TRUE) THEN END;
  INC(N.noscale); i := N.Hatoi(); DEC(N.noscale);
  IF ~N.nonumb THEN xflag0 := i MOD 4; I.xflag := xflag0 END
END CaseXflag;

(* .cp: casecp *)
PROCEDURE CaseCp;
BEGIN
  IF I.xflag # 0 THEN
    IF (I.gflag = 0) & (newCache # NIL) THEN newCache END;
    I.gflag := 1;
    INC(N.noscale);
    IF I.Skip(TRUE) OR (N.Hatoi() # 0) & ~N.nonumb THEN I.xflag := 1
    ELSE I.xflag := 3
    END;
    DEC(N.noscale);
    xflag0 := I.xflag;
    R.SetNr(".g", I.gflag, 0);
    IF I.xflag = 1 THEN R.SetNr(".C", 1, 0) ELSE R.SetNr(".C", 0, 0) END;
    R.SetNr(".x", 1, 0);
    R.SetNr(".y", 18, 0)
  END
END CaseCp;

(* The built-in registers of this layer, n4.c's _setn: .x and .y are
   the user's (s0) under groff's ways, gflag, so that .cp's 1 and 18 are
   what they give, and otherwise the line's room and its indent; .ev is
   the environment's name *)
PROCEDURE GetX(VAR v: R.Value);
BEGIN
  IF I.gflag # 0 THEN v.kind := R.None ELSE v.i := E.env.nel - E.env.adspc END
END GetX;

PROCEDURE GetY(VAR v: R.Value);
BEGIN
  IF I.gflag # 0 THEN v.kind := R.None ELSE v.i := E.env.un END
END GetY;

(* .X and .Y (n4.c): under an xflag, the xflag and the C's version
   (version.c's revision, which macros may test, kept); else the user's *)
PROCEDURE GetBigX(VAR v: R.Value);
BEGIN
  IF I.xflag # 0 THEN v.i := I.xflag ELSE v.kind := R.None END
END GetBigX;

PROCEDURE GetBigY(VAR v: R.Value);
BEGIN
  IF I.xflag # 0 THEN v.kind := R.Text; R.PutString(v.text, Revision)
  ELSE v.kind := R.None
  END
END GetBigY;

PROCEDURE GetEvName(VAR v: R.Value);
VAR s: RoffStrings.String;
BEGIN
  s := E.Name(); v.kind := R.Text; R.PutString(v.text, s^)
END GetEvName;

(* getev: .ev's and .evc's argument, a number, or under -x a name, in
   nxev or name; FALSE if there is none, or no number, or the name is
   empty *)
PROCEDURE GetEv(VAR nxev: INTEGER; VAR name: RoffStrings.String): BOOLEAN;
VAR c, n, k: INTEGER; s, t: RoffStrings.String; valid: BOOLEAN;
BEGIN
  name := NIL; nxev := 0;
  IF I.Skip(FALSE) THEN RETURN FALSE END;
  c := C.Cbits(I.ch); valid := TRUE;
  IF (I.xflag = 0) OR (c >= ORD("0")) & (c <= ORD("9")) OR (c = ORD("("))
  THEN
    INC(N.noscale); nxev := N.Hatoi(); N.noscale := 0;
    IF N.nonumb THEN I.Flushi; RETURN FALSE END
  ELSE
    NEW(s, 8); n := 0;
    REPEAT
      c := I.Rgetach();
      IF n = LEN(s^) THEN
        NEW(t, 2 * n); FOR k := 0 TO n - 1 DO t[k] := s[k] END; s := t
      END;
      s[n] := CHR(c MOD 100H); INC(n)
    UNTIL c = 0;
    IF n = 1 THEN valid := FALSE ELSE name := s END
  END;
  I.Flushi;
  RETURN valid
END GetEv;

(* .ev: caseev *)
PROCEDURE CaseEv;
VAR nxev: INTEGER; name: RoffStrings.String; valid: BOOLEAN;
BEGIN
  valid := GetEv(nxev, name);
  CASE E.Ev(valid, nxev, name, I.xflag # 0) OF
    E.Done:
  | E.Cannot, E.CannotFlushed:
    IF St.flusho # NIL THEN St.flusho END;
    IF I.error # 0 THEN I.EndOutput(20H) ELSE I.AbortInput(20H) END
  END
END CaseEv;

(* .evc: caseevc *)
PROCEDURE CaseEvc;
VAR nxev: INTEGER; name: RoffStrings.String; valid: BOOLEAN;
BEGIN
  valid := GetEv(nxev, name);
  E.Evc(valid, nxev, name)
END CaseEvc;

(* The main loop *)

(* text(): a text line, begun by i *)
PROCEDURE Text(i: Tchar);
VAR hp: R.Reg;
BEGIN
  I.ch := i;
  IF text # NIL THEN text ELSE I.Flushi END;
  IF I.nlflg THEN hp := R.Get(R.HP); hp.val := 0 END
END Text;

(* A line begun by \!: each character to transparent, in copy mode *)
PROCEDURE Transparent(i: Tchar);
BEGIN
  INC(I.copyf); Cp.transf := TRUE;
  WHILE C.Cbits(i) # Nl DO
    i := I.Getch();
    IF transparent # NIL THEN transparent(i) END
  END;
  Cp.transf := FALSE; DEC(I.copyf)
END Transparent;

(* A control line, j its control character: the request or macro it
   names, read past the spaces, after a .do under -x *)
PROCEDURE Control(j: INTEGER);
VAR i: Tchar;
BEGIN
  IF j = E.env.c2 THEN INC(E.env.nb) END;
  INC(I.copyf);
  REPEAT i := I.Getch(); j := C.Cbits(i)
  UNTIL (j # ORD(" ")) & (j # 9);
  I.ch := i;
  DEC(I.copyf);
  j := I.Getrq({2});
  IF (picRequest # NIL) & picRequest(j) THEN  (* nroff's .PS, .do *)
  ELSIF (I.xflag # 0) & (j = C.Pair(ORD("d"), ORD("o"))) THEN
    I.xflag := 3;
    IF I.Skip(TRUE) THEN END;
    j := I.Getrq({2})
  END;
  I.noschr := 1;
  IF I.Control(j, TRUE) THEN END;
  I.noschr := 0;
  I.Flushi
END Control;

(* mainloop: reads the input, line by line, until troff is to exit,
   or, if f is not NIL, until Popi comes down to f, a paragraph's frame
   (its longjmp to f's jmp). Abandoned for another's frame, it returns
   still abandoned, to the main loop below it. *)
PROCEDURE Loop(f: I.Frame);
VAR i: Tchar; j, tailCnt, ejects: INTEGER; esc: BOOLEAN;
BEGIN
  xflag0 := I.xflag;
  ejects := 0;  (* the pages ended in a row at a macro's end: the C's
    eileenct, for "Eileen's loop" *)
  LOOP
    IF I.abandoned THEN
      IF I.landing # NIL THEN
        IF I.landing = f THEN
          I.landing := NIL; I.abandoned := FALSE; EXIT
        ELSIF f # NIL THEN EXIT
        END;
        I.landing := NIL  (* not reached: no paragraph's frame below *)
      END;
      (* the C's setjmp *)
      IF ~I.Resume() THEN EXIT END;
      ejects := 0
    END;
    IF picNextLine # NIL THEN picNextLine END;
    I.xflag := xflag0;
    Cp.defcf := 0; I.charf := FALSE; Cp.clonef := 0; I.copyf := 0;
    I.lgf := 0; E.env.nb := 0; I.nflush := FALSE; I.nlflg := FALSE;
    IF I.AtTextEnd(tailCnt) & (ejectDue # NIL) & ejectDue(tailCnt) THEN
      I.nflush := TRUE;
      IF eject # NIL THEN eject END;
      IF ejects > Looping THEN
        Msg.Error("job looping; check abuse of macros");
        IF noEject # NIL THEN noEject END;  (* to break the loop *)
        ejects := 0
      ELSE INC(ejects)
      END
    ELSE
      ejects := 0;
      I.bol := TRUE; i := I.Getch(); I.bol := FALSE;
      j := C.Cbits(i);
      IF I.abandoned THEN I.escAtBol := FALSE
      ELSIF i = 0 THEN
        (* CK's fix for a .bp followed by .. : the text's end waits. An
           escape that gave nothing (\H, \S) leaves escAtBol for the
           rest of the line, read next time round *)
      ELSE
        (* Under groff's ways (-mg's .cp 0) a line that begins with an
           escape getch takes (\f, \s, \k, \z ...) is text, though a
           control character follows it, as groff has it; the C reads
           it as a request (Phase 15.3, #3b) *)
        esc := I.escAtBol & (I.gflag # 0); I.escAtBol := FALSE;
        IF E.env.pendt # 0 THEN Text(i)
        ELSIF j = C.XPar THEN Transparent(i)
        ELSIF ((j = E.env.cc) OR (j = E.env.c2) OR C.IsXFunc(i, C.CC))
            & ~((I.gflag # 0) & C.IsDi(i)) & ~esc THEN
          Control(j)
        ELSE Text(i)
        END
      END
    END
  END
END Loop;

PROCEDURE Run*;
BEGIN
  Loop(NIL)
END Run;

(* pbreak's mainloop, for the traps a paragraph's line sprang: until
   their macros are read, down to f, the paragraph's frame *)
PROCEDURE RunIn*(f: I.Frame);
BEGIN
  Loop(f)
END RunIn;

(* Entering the requests *)

PROCEDURE Rq(name: ARRAY OF CHAR; f: Ma.Request);
BEGIN
  IF f = NIL THEN f := Unported END;
  Ma.AddRequest(name, f)
END Rq;

(* a request only one device has, entered after the others: nroff's
   .utf8conv, which the C enters between .unwatchn and .vpt. The order
   of the table shows nowhere. *)
PROCEDURE Add*(name: ARRAY OF CHAR; f: Ma.Request);
BEGIN
  ASSERT(Ma.FindMx(Names.Make(name)) = NIL);
  Rq(name, f)
END Add;

(* initcontab, in its order. .ex is the C's done(0). The XFUNC entry,
   PAIR(XFUNC, 0), is what a .while's text calls to read its body
   (caseif(0)). *)
PROCEDURE InitContab;
VAR xfunc: ARRAY 2 OF CHAR;
BEGIN
  Rq("ds", Cp.CaseDs); Rq("as", Cp.CaseAs); Rq("sp", NIL); Rq("ft", NIL);
  Rq("ps", NIL); Rq("vs", NIL); Rq("nr", N.CaseNr);
  Rq("if", Cond.CaseIf); Rq("ie", Cond.CaseIe); Rq("el", Cond.CaseEl);
  Rq("po", NIL); Rq("tl", NIL);
  Rq("tm", St.CaseTm); Rq("bp", NIL); Rq("ch", NIL); Rq("pn", NIL);
  Rq("br", NIL); Rq("ti", NIL); Rq("ne", NIL); Rq("nf", NIL);
  Rq("ce", NIL); Rq("rj", NIL); Rq("fi", NIL); Rq("in", NIL);
  Rq("ll", NIL); Rq("ns", NIL); Rq("mk", NIL); Rq("rt", NIL);
  Rq("am", Cp.CaseAm); Rq("de", Cp.CaseDe); Rq("di", NIL); Rq("da", NIL);
  Rq("wh", NIL); Rq("dt", NIL); Rq("it", NIL); Rq("rm", Str.CaseRm);
  Rq("rr", N.CaseRr); Rq("rn", Str.CaseRn); Rq("ad", NIL); Rq("rs", NIL);
  Rq("na", NIL); Rq("pl", NIL); Rq("ta", NIL); Rq("tr", NIL);
  Rq("ul", NIL); Rq("cu", NIL); Rq("lt", NIL); Rq("nx", I.CaseNx);
  Rq("so", I.CaseSo); Rq("ig", Cp.CaseIg); Rq("tc", NIL); Rq("fc", NIL);
  Rq("ec", Cp.CaseEc); Rq("eo", Cp.CaseEo); Rq("lc", NIL);
  Rq("ev", CaseEv); Rq("rd", St.CaseRd); Rq("ab", St.CaseAb); Rq("fl", NIL);
  Rq("ex", I.CaseEx); Rq("ss", NIL); Rq("fp", NIL); Rq("cs", NIL);
  Rq("bd", NIL); Rq("lg", NIL); Rq("hc", NIL); Rq("hy", NIL);
  Rq("nh", NIL); Rq("nm", NIL); Rq("nn", NIL); Rq("sv", NIL);
  Rq("os", NIL); Rq("ls", NIL); Rq("cc", CaseCc); Rq("c2", CaseC2);
  Rq("em", CaseEm); Rq("af", N.CaseAf); Rq("hw", NIL); Rq("mc", NIL);
  Rq("pm", St.CasePm); Rq("pi", NIL); Rq("uf", NIL); Rq("pc", Str.CasePc);
  Rq("ht", NIL); Rq("cf", NIL); Rq("sy", St.CaseSy); Rq("lf", I.CaseLf);
  Rq("db", NIL);
  xfunc[0] := CHR(C.XFunc); xfunc[1] := 0X; Rq(xfunc, Cond.CaseIf);
  Rq("cp", CaseCp)
END InitContab;

(* longrequests, in its order, which is the alphabet's *)
PROCEDURE LongRequests;
BEGIN
  Rq("adjletpen", NIL); Rq("adjpenalty", NIL); Rq("aln", N.CaseAln);
  Rq("als", Str.CaseAls); Rq("asciify", NIL); Rq("bleedat", NIL); Rq("blm", NIL);
  Rq("brnl", NIL); Rq("brpnl", NIL); Rq("box", NIL); Rq("boxa", NIL);
  Rq("break", Cond.CaseBreak); Rq("breakchar", NIL); Rq("brp", NIL); Rq("char", NIL);
  Rq("chomp", Cond.CaseChomp); Rq("chop", Str.CaseChop); Rq("close", St.CaseClose);
  Rq("connectchar", NIL); Rq("continue", Cond.CaseContinue); Rq("cropat", NIL);
  Rq("dch", NIL); Rq("dwh", NIL); Rq("ecs", Cp.CaseEcs);
  Rq("ecr", Cp.CaseEcr); Rq("elppen", NIL); Rq("elpchar", NIL);
  Rq("errprint", St.CaseErrprint); Rq("escoff", Cp.CaseEscoff);
  Rq("escon", Cp.CaseEscon); Rq("evc", CaseEvc); Rq("exhyp", NIL);
  Rq("fallback", NIL); Rq("fchar", NIL); Rq("fdeferlig", NIL);
  Rq("feature", NIL); Rq("fkern", NIL); Rq("flig", NIL); Rq("fps", NIL);
  Rq("fspacewidth", NIL); Rq("ftr", NIL); Rq("fzoom", NIL);
  Rq("hcode", NIL); Rq("hidechar", NIL); Rq("hlm", NIL); Rq("hylang", NIL);
  Rq("hylen", NIL); Rq("hypp", NIL); Rq("index", Str.CaseIndex); Rq("itc", NIL);
  Rq("kern", NIL); Rq("kernafter", NIL); Rq("kernbefore", NIL);
  Rq("kernpair", NIL); Rq("lastlinestretch", NIL); Rq("lc_ctype", NIL);
  Rq("lds", Cp.CaseLds); Rq("length", Str.CaseLength); Rq("letadj", NIL);
  Rq("letcalc", NIL); Rq("letpen", NIL); Rq("letshp", NIL);
  Rq("letspc", NIL); Rq("letstren", NIL); Rq("letthresh", NIL);
  Rq("lhang", NIL); Rq("linepenalty", NIL); Rq("lnr", N.CaseLnr);
  Rq("lnrf", N.CaseLnrf); Rq("looseness", NIL); Rq("lpfx", NIL);
  Rq("lsm", NIL); Rq("mediasize", NIL); Rq("minss", NIL);
  Rq("nhychar", NIL); Rq("nop", CaseNop); Rq("nrf", N.CaseNrf);
  Rq("open", St.CaseOpen); Rq("opena", St.CaseOpena); Rq("output", NIL);
  Rq("overrunpenalty", NIL); Rq("padj", NIL); Rq("papersize", NIL);
  Rq("psbb", NIL); Rq("pshape", NIL); Rq("pso", I.CasePso);
  Rq("rchar", NIL); Rq("recursionlimit", N.CaseRecursionLimit);
  Rq("return", Cond.CaseReturn); Rq("rhang", NIL); Rq("rhanglevel", NIL);
  Rq("rnn", N.CaseRnn); Rq("sentchar", NIL); Rq("shc", NIL);
  Rq("shift", Cp.CaseShift); Rq("spacewidth", NIL); Rq("spreadwarn", NIL);
  Rq("substring", Str.CaseSubstring); Rq("tmc", St.CaseTmc); Rq("track", NIL);
  Rq("transchar", NIL); Rq("trimat", NIL); Rq("trin", NIL);
  Rq("trnt", NIL); Rq("unformat", NIL); Rq("unwatch", Str.CaseUnwatch);
  Rq("unwatchn", N.CaseUnwatchn); Rq("vpt", NIL); Rq("warn", N.CaseWarn);
  Rq("watch", Str.CaseWatch); Rq("watchlength", Str.CaseWatchlength); Rq("watchn", N.CaseWatchn);
  Rq("while", Cond.CaseWhile); Rq("wrdspc", NIL); Rq("write", St.CaseWrite);
  Rq("writec", St.CaseWritec); Rq("writem", St.CaseWritem); Rq("wscalc", NIL);
  Rq("wsmark", NIL); Rq("wsmin", NIL); Rq("wswarn", NIL);
  Rq("xflag", CaseXflag)
END LongRequests;

BEGIN
  xflag0 := I.xflag;
  text := NIL; transparent := NIL; ejectDue := NIL; eject := NIL;
  noEject := NIL; newCache := NIL; picRequest := NIL; picNextLine := NIL;
  InitContab; LongRequests;
  R.Enter(".x", GetX); R.Enter(".y", GetY); R.Enter(".ev", GetEvName);
  R.Enter(".X", GetBigX); R.Enter(".Y", GetBigY)
END TroffMain.

MODULE TroffCond;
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
(* TroffCond: the conditionals and the loops. From n5.c: caseif (.if;
   .ie and .el are caseie and caseel, caseif(1) and caseif(2);
   caseif(3), reading the rest of a line, is ReadRest), eatblk, cmpstr,
   casewhile, casebreak, casecontinue, casereturn and casechomp. CDDL,
   as it is.

   A condition true, the rest of the line is read as input (ReadRest);
   false, it is eaten in copy mode up to its newline, and so is every
   conditional block (\{ ... \}) begun in it (EatBlock), with falsef
   keeping \n+ and \n- from stepping their registers.

   .ie leaves the opposite of its condition for an .el. The C keeps
   one, which the next .ie replaces and .el clears; poroff keeps a stack
   of them, as the manual (doc/troff: "ie-el pairs may be nested"),
   heirloom before 2015 (upstream's 7987d6a) and groff do, each .ie
   pushing and each .el popping, so that an .ie and .el in a macro
   called between an .ie and its .el don't take the outer .el's
   (PLAN.md, Phase 7.4, chunk 2, #3b; Phase 7.8, #2). An .el with none
   left is false, and is warned of under the class el, as heirloom's
   caseel did before 7987d6a. The macro packages' .ie chains that had
   no last .el, which the single flag forgave, end in .if instead.

   The C compares strings of at most 1279 characters; poroff's have no
   bound (#2b).

   .while copies its line, and the lines its conditional blocks run
   on to, into a text of its own, after a control character and the
   name XFUNC, which is .if's (TroffMain), and reads it in a frame
   named Loop that starts as LoopEval. .if then finds the loop's
   condition true (LoopNext: the text is read again when it ends, by
   TroffInput.Popi) or false (LoopFree: the loop is done). .break,
   .continue and .return end the frames above a loop, or a macro.

   What the conditions c and F need of the characters and the fonts
   (Phase 7.7) comes through glyph's getch with tryglf, and the hook
   fontExists. *)

IMPORT SYSTEM, RoffDiag, RoffStrings, Names := TroffNames, C := TroffChars, I := TroffInput, E := TroffEnv,
  Cp := TroffCopy, Es := TroffEscapes, N := TroffNum, R := TroffRegs,
  Ma := TroffMacros, Msg := TroffMsg;

CONST
  Nl = 10;

TYPE
  Tchar = C.Tchar;

  String = POINTER TO ARRAY OF Tchar;

  (* what an .ie left for its .el *)
  Else = POINTER TO ElseDesc;
  ElseDesc = RECORD
    true: BOOLEAN;  (* the .el's branch is taken *)
    next: Else  (* what the .ie before it left *)
  END;

VAR
  fontExists*: PROCEDURE (name: INTEGER): BOOLEAN;  (* findft(name, 0)
    # -1: the font is mounted, or can be; NIL, none is *)
  chomp*: BOOLEAN;  (* .chomp: the next output line joins the one
    after it, for the line builder (Phase 7.5) to clear *)
  elses: Else;  (* the .ies' stack, the latest first: in place of
    caseif's static el *)

(* warn, with the classes c off *)
PROCEDURE WarnOff(c: INTEGER);
BEGIN
  Msg.warn := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, Msg.warn)
    - SYSTEM.VAL(SET, c))
END WarnOff;

(* caseif(3), from its label i2: the rest of the line read as input,
   past its spaces and conditional braces. nflush keeps the main loop
   from flushing it. *)
PROCEDURE ReadRest*;
VAR i: Tchar;
BEGIN
  REPEAT
    I.noschr := 0;
    I.bol := TRUE;
    REPEAT i := I.Getch() UNTIL C.Cbits(i) # ORD(" ");
    I.bol := FALSE
  UNTIL C.Cbits(i) # C.Left;
  I.ch := i;
  I.nflush := TRUE
END ReadRest;

(* eatblk: a false branch, read raw in copy mode up to its newline, or,
   inBlock, up to the \} that ends its block. A \{ in it begins a block
   eaten whole; an escaped newline joins the next line to it. *)
PROCEDURE EatBlock(inBlock: BOOLEAN);
VAR escapes, i: INTEGER; t: Tchar;
BEGIN
  escapes := 0;
  LOOP
    IF I.ch # 0 THEN t := I.ch; I.ch := 0 ELSE t := I.Getch0() END;
    i := C.Cbits(t);
    IF i = C.Esc THEN INC(escapes)
    ELSE
      IF escapes = 1 THEN
        IF i = ORD("{") THEN i := C.Left
        ELSIF i = ORD("}") THEN i := C.Right
        ELSIF i = Nl THEN i := ORD("x")  (* not the line's end *)
        END
      END;
      escapes := 0
    END;
    IF i = C.Left THEN EatBlock(TRUE) END;
    (* the input's end ends every block (the C's longjmp) *)
    IF I.abandoned OR ~inBlock & (i = Nl) OR inBlock & (i = C.Right) THEN
      EXIT
    END
  END;
  IF i = Nl THEN I.nlflg := TRUE; I.tailflg := C.IsTail(t) END
END EatBlock;

(* cmpstr: the condition 'a'b', two strings between the delimiter c,
   the same in their characters with their sizes and fonts. The first
   is read and the size and font set back as they were before it, so
   that the second is read as the first was. *)
PROCEDURE CmpStr(c: Tchar): BOOLEAN;
VAR j, delim, k, n: INTEGER; i: Tchar; val: BOOLEAN;
  apts, apts1, font, font1, pts, pts1: INTEGER;
  s, t: String;

  PROCEDURE Restore;
  BEGIN
    E.env.apts := apts; E.env.apts1 := apts1;
    E.env.font := font; E.env.font1 := font1;
    E.env.pts := pts; E.env.pts1 := pts1;
    IF Es.mchbits # NIL THEN Es.mchbits END
  END Restore;

BEGIN
  IF C.IsMot(c) THEN RETURN FALSE END;
  delim := C.Cbits(c); I.argdelim := delim;
  apts := E.env.apts; apts1 := E.env.apts1;
  font := E.env.font; font1 := E.env.font1;
  pts := E.env.pts; pts1 := E.env.pts1;
  n := 0; NEW(s, 64);
  LOOP
    i := I.Getch(); j := C.Cbits(i);
    IF (j = delim) OR (j = Nl) THEN EXIT END;
    IF n = LEN(s^) THEN
      NEW(t, 2 * n);
      FOR k := 0 TO n - 1 DO t[k] := s[k] END;
      s := t
    END;
    s[n] := i; INC(n)
  END;
  IF j # delim THEN I.NoDelim(delim) END;
  IF I.nlflg THEN val := n = 0
  ELSE
    Restore;
    val := TRUE; k := 0;
    LOOP
      i := I.Getch(); j := C.Cbits(i);
      IF (j = delim) OR (j = Nl) THEN EXIT END;
      IF (k = n) OR (s[k] # i) THEN  (* past the first, a mismatch *)
        IF Es.Eat(delim) = 0 THEN END;
        val := FALSE; EXIT
      END;
      INC(k)
    END;
    IF val THEN
      IF j # delim THEN I.NoDelim(delim) END;
      IF k # n THEN val := FALSE END
    END
  END;
  Restore;
  I.argdelim := 0;
  RETURN val
END CmpStr;

(* caseif: .if (x 0), .ie (1) and .el (2) *)
PROCEDURE If(x: INTEGER);
VAR not, flt, true: BOOLEAN; i, j: Tchar; w, rq: INTEGER; pn: R.Reg;
  e: Else;
BEGIN
  IF x = 2 THEN
    not := FALSE;
    IF elses = NIL THEN
      true := FALSE;
      IF Msg.Warns(Msg.WarnEl) THEN
        Msg.Begin; RoffDiag.String(".el without matching .ie"); Msg.End
      END
    ELSE true := elses.true; elses := elses.next
    END
  ELSE
    true := FALSE; flt := FALSE;
    IF I.Skip(TRUE) THEN END;
    i := I.Getch();
    IF C.Cbits(i) = ORD("!") THEN
      not := TRUE;
      IF I.xflag # 0 THEN
        i := I.Getch();
        IF C.Cbits(i) = ORD("f") THEN flt := TRUE ELSE I.ch := i END
      END
    ELSIF (I.xflag # 0) & (C.Cbits(i) = ORD("f")) THEN
      flt := TRUE; not := FALSE
    ELSE
      not := FALSE; I.ch := i
    END;
    IF flt THEN true := N.Atof0() > 0
    ELSE true := N.Int(N.Atoi0()) > 0
    END;
    IF I.abandoned THEN RETURN END;
    IF N.nonumb THEN
      true := FALSE;
      i := I.Getch();
      CASE C.Cbits(i) OF
      | ORD("e"): pn := R.Get(R.PN); true := ~ODD(pn.val)
      | ORD("o"): pn := R.Get(R.PN); true := ODD(pn.val)
      | ORD("t"): true := ~N.nroff
      | ORD("n"): true := N.nroff
      | ORD("v"), ORD(" "):
      | ORD("c"):
        IF I.xflag = 0 THEN true := CmpStr(i)
        ELSE
          w := Msg.warn; WarnOff(Msg.WarnChar);
          INC(Cp.tryglf);
          IF ~I.Skip(TRUE) THEN
            j := I.Getch();
            true := ~C.IsMot(j) & (C.Cbits(j) # 0) & (C.Cbits(j) # ORD(" "))
          END;
          DEC(Cp.tryglf);
          Msg.warn := w
        END
      | ORD("r"), ORD("d"):
        IF I.xflag = 0 THEN true := CmpStr(i)
        ELSE
          w := Msg.warn;
          WarnOff(Msg.WarnMac + Msg.WarnSpace + Msg.WarnReg);
          IF ~I.Skip(TRUE) THEN
            rq := I.Getrq({1});
            IF C.Cbits(i) = ORD("r") THEN true := R.UsedR(rq) # NIL
            ELSE true := Ma.FindMn(rq) # NIL
            END
          END;
          Msg.warn := w
        END
      | ORD("F"):
        IF I.xflag = 0 THEN true := CmpStr(i)
        ELSIF ~I.Skip(TRUE) THEN
          rq := I.Getrq({0, 1});
          true := (fontExists # NIL) & fontExists(rq)
        END
      ELSE true := CmpStr(i)
      END;
      IF I.abandoned THEN RETURN END
    END
  END;
  IF not THEN true := ~true END;
  IF x = 1 THEN NEW(e); e.true := ~true; e.next := elses; elses := e END;
  IF true & (I.LoopEval IN I.frame.loopf) THEN
    IF N.nonumb THEN true := FALSE  (* the C's goto i3 *)
    ELSE I.frame.loopf := I.frame.loopf - {I.LoopEval} + {I.LoopNext}
    END
  END;
  IF true THEN ReadRest
  ELSE
    IF I.LoopEval IN I.frame.loopf THEN I.frame.loopf := {I.LoopFree} END;
    INC(I.copyf); INC(Cp.falsef);
    EatBlock(FALSE);
    DEC(I.copyf); DEC(Cp.falsef)
  END
END If;

(* .if: caseif(0) *)
PROCEDURE CaseIf*;
BEGIN
  If(0)
END CaseIf;

(* .ie: caseie *)
PROCEDURE CaseIe*;
BEGIN
  If(1)
END CaseIe;

(* .el: caseel *)
PROCEDURE CaseEl*;
BEGIN
  If(2)
END CaseEl;

(* Loops *)

(* casewhile: .while c, its condition and the rest of its line, and
   the lines of the conditional blocks begun in it, copied (copy mode,
   and clonef for the escapes copy mode reads) into a text, read as a
   loop. The input's end ends the copying, with no loop.

   A bare .while is said to be missing its argument, under missing,
   and does nothing, as groff's (PLAN.md, Phase 7.4, chunk 3, #1b).
   The C copies its newline alone, so the caseif of its text names
   the request PAIR(XFUNC, 0), a control-K, reads past the text's end
   for a string comparison, and eats the next line. The spaces before
   the condition are skipped in copy mode, as the copying reads it. *)
PROCEDURE CaseWhile*;
VAR c: Tchar; k, level: INTEGER; d: Ma.Def; m: Ma.Macro;
BEGIN
  INC(I.copyf); INC(Cp.clonef);
  IF I.Skip(TRUE) OR I.abandoned THEN
    DEC(I.copyf); DEC(Cp.clonef); RETURN
  END;
  (* The C first writes out a diversion's buffer (dip != d), which it
     shares with the loop's text; here each text has its own Def, so
     there is nothing to write out *)
  m := Ma.NewText(d);
  Ma.Put(d, Es.MkXFunc(C.CC, 0)); Ma.Put(d, C.XFunc); Ma.Put(d, ORD(" "));
  level := 0;
  REPEAT
    I.nlflg := FALSE;
    c := I.Getch(); k := C.Cbits(c);
    IF k = C.Left THEN INC(level) ELSIF k = C.Right THEN DEC(level) END;
    Ma.Put(d, c)
  UNTIL I.nlflg & (level <= 0) OR I.abandoned;
  DEC(I.copyf); DEC(Cp.clonef);
  IF I.abandoned THEN RETURN END;
  IF (level < 0) & Msg.Warns(Msg.WarnDelim) THEN
    Msg.Begin; RoffDiag.Int(-level); RoffDiag.String(" excess delimiter(s)");
    Msg.End
  END;
  Ma.Put(d, 0);
  I.Pushi(m, I.Loop, {})
END CaseWhile;

PROCEDURE PutLastRq;
VAR n: RoffStrings.String;
BEGIN
  n := Names.Name(Names.lastrq); RoffDiag.String(n^)
END PutLastRq;

(* casecontinue: .continue n (break FALSE) and .break n (TRUE), the n
   loops (1 if not a number above 0) about the request: the frames
   above the nth are ended, the n-1 loops among them not to be read
   again, and the nth is read again from its start, or, breaking, not.
   With fewer loops than n, those there are are broken. *)
PROCEDURE Continue(break: BOOLEAN);
VAR i, j: INTEGER; s: I.Frame; c: Tchar;
BEGIN
  INC(N.noscale);
  IF I.Skip(FALSE) THEN i := 1
  ELSE
    i := N.Hatoi();
    IF (i <= 0) OR N.nonumb THEN i := 1 END
  END;
  DEC(N.noscale);
  IF I.abandoned THEN RETURN END;
  j := 0; s := I.frame;
  LOOP
    IF s = I.stk THEN EXIT END;
    IF s.loopf # {} THEN
      INC(j);
      IF j >= i THEN EXIT END
    END;
    s := s.pframe
  END;
  IF j # i THEN
    IF i = 1 THEN
      IF Msg.Warns(Msg.WarnRange) THEN
        Msg.Begin; PutLastRq; RoffDiag.String(" outside loop"); Msg.End
      END;
      RETURN
    END;
    IF Msg.Warns(Msg.WarnRange) THEN
      Msg.Begin; PutLastRq; RoffDiag.String(": breaking out of ");
      RoffDiag.Int(j); RoffDiag.String(" current loop levels but ");
      RoffDiag.Int(i); RoffDiag.String(" requested"); Msg.End
    END;
    break := TRUE; i := j
  END;
  I.Flushi; I.nflush := TRUE;
  (* as in the C, the ch each frame saved is let go *)
  (* a paragraph's frame reached abandons (TroffInput.Popi) *)
  WHILE ((i > 1) OR break & (i > 0)) & ~I.abandoned DO
    IF I.frame.loopf # {} THEN I.frame.loopf := {I.LoopFree}; DEC(i) END;
    c := I.Popi()
  END;
  IF i = 1 THEN
    WHILE (I.frame.loopf = {}) & ~I.abandoned DO c := I.Popi() END;
    c := I.Popi()
  END
END Continue;

(* .break: casebreak *)
PROCEDURE CaseBreak*;
BEGIN
  Continue(TRUE)
END CaseBreak;

(* .continue: casecontinue(0) *)
PROCEDURE CaseContinue*;
BEGIN
  Continue(FALSE)
END CaseContinue;

(* casereturn: .return, the loops about it ended, and then the frame
   below them, the macro's: at the top, nothing *)
PROCEDURE CaseReturn*;
VAR c: Tchar;
BEGIN
  I.Flushi; I.nflush := TRUE;
  WHILE (I.frame.loopf # {}) & ~I.abandoned DO
    I.frame.loopf := {I.LoopFree}; c := I.Popi()
  END;
  c := I.Popi()
END CaseReturn;

(* casechomp: .chomp, and the rest of its line read as input *)
PROCEDURE CaseChomp*;
BEGIN
  chomp := TRUE;
  ReadRest
END CaseChomp;

BEGIN
  fontExists := NIL; elses := NIL; chomp := FALSE
END TroffCond.

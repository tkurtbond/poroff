MODULE GrapFor;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapFor: grap's for loops and if statements, pic's (PicFor) but
   for what is said below.

   Ported from heirloom-doctools' grap/for.c (forloop, nextfor, endfor,
   ifstat), at 2e9b0c6, under its licence, the Lucent Public License
   1.02 (LICENSE.d/LUCENT.LICENSE). Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)for.c	1.3 (gritter) 10/18/05

   What the C does, which this keeps:
   - A loop's body is pushed back with "\nEndfor\n" after it, and the
     lexer's Endfor (at a line's start) steps the variable and pushes
     the body again while the variable has not passed the limit.
   - The step is added for "+" (or no operator), and subtracted,
     multiplied or divided by for "-", "*" or "/".
   - An if's part is pushed back between newlines.
   - "# for var from F to T by OP B " is written into the graph's pic
     (the C's tfd) at each loop; the variable is set to its start as
     any variable is (so a loop on "pointsize" sets the text's size),
     and stepped without (so a step doesn't).

   What it changes (the user's #7b, 2026-12-14, made in pic too): the C goes round
   while the variable is at most 1.001 times the limit, whichever way
   the loop goes ("BUG: this should depend on op and direction", it
   says), so a loop counting down or dividing never ran, and one
   whose limit is negative lost its last pass (-5 to -1 stopped at
   -2, 1.001 times -1 being below -1). Here the loop's direction is
   the first step's (from the start to the start stepped once), and
   the loop goes round until the variable is past the limit that way
   by more than 0.001 of that first step, the slack being there, as
   the C's 1.001 is, so that rounding (0.1 to 0.3 by 0.1 reaching
   0.30000000000000004) doesn't lose the last pass. A loop whose
   first step goes nowhere (by 0, by *1) goes round while the
   variable is at most the limit, as the C's did for a limit of 0;
   a variable that is not a number ends the loop.

   What it fixes (decision 11): an Endfor with no loop running, which
   the input may hold, made the C look up a NULL name and crash; here
   it does nothing. *)

IMPORT RoffStrings, RoffReals, RoffOut, GrapSym, GrapInput, GrapOut;

CONST
  MaxFor = 10;
  Slack = 0.001D0;  (* of the first step: the C's SLOP, 1.001, less 1 *)

TYPE
  Str = RoffStrings.String;
  For = RECORD
    var: GrapSym.Obj;  (* the index variable *)
    to, by: LONGREAL;
    up: BOOLEAN;  (* the first step went up, or nowhere *)
    limit: LONGREAL;  (* to, and the slack the way the loop goes *)
    op: CHAR;
    str: Str  (* the body *)
  END;

VAR
  forstk: ARRAY MaxFor OF For;
  forp: INTEGER;  (* forstk[0] is never used, as in the C *)
  endforString: Str;

(* the loops running forgotten, the graph being given up after a
   syntax error (the user's #2b of 2026-12-14) *)
PROCEDURE Abandon*;
VAR i: INTEGER;
BEGIN
  FOR i := 0 TO MaxFor - 1 DO forstk[i].str := NIL; forstk[i].var := NIL END;
  forp := 0
END Abandon;

(* x stepped once, by op and by *)
PROCEDURE Step(x: LONGREAL; op: CHAR; by: LONGREAL): LONGREAL;
BEGIN
  CASE op OF
  | "+", " ": x := x + by
  | "-": x := x - by
  | "*": x := x * by
  | "/": x := x / by
  ELSE
  END;
  RETURN x
END Step;

(* the variable past the loop's limit, which ends the loop (written
   so that a variable that is not a number ends it too) *)
PROCEDURE Done(v: LONGREAL): BOOLEAN;
BEGIN
  IF forstk[forp].up THEN RETURN ~(v <= forstk[forp].limit)
  ELSE RETURN ~(v >= forstk[forp].limit)
  END
END Done;

(* nextfor: one more time round, or the loop done *)
PROCEDURE NextFor;
BEGIN
  IF Done(forstk[forp].var.fval) THEN
    forstk[forp].str := NIL; forstk[forp].var := NIL;
    DEC(forp)
  ELSE
    GrapInput.PbStr(endforString);
    GrapInput.PbStr(forstk[forp].str)
  END
END NextFor;

(* x as "%g", to standard output *)
PROCEDURE G(x: LONGREAL);
VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.G(x, s); RoffOut.String(s)
END G;

(* forloop *)
PROCEDURE ForLoop*(var: GrapSym.Obj; from, to: LONGREAL; op: CHAR;
    by: LONGREAL; str: Str);
VAR next, slack: LONGREAL;
BEGIN
  GrapOut.String("# for "); GrapOut.String(var.name^);
  GrapOut.String(" from "); GrapOut.G(from); GrapOut.String(" to ");
  GrapOut.G(to); GrapOut.String(" by "); GrapOut.Char(op);
  GrapOut.Char(" "); GrapOut.G(by); GrapOut.String(" "); GrapOut.Ln;
  IF forp + 1 >= MaxFor THEN GrapInput.Fatal("for loop nested too deep") END;
  INC(forp);
  forstk[forp].var := var; forstk[forp].to := to;
  forstk[forp].op := op; forstk[forp].by := by;
  forstk[forp].str := str;
  next := RoffReals.Double(Step(from, op, by));
  forstk[forp].up := ~(next < from);
  slack := RoffReals.Double(Slack * ABS(next - from));
  IF ~(slack <= MAX(LONGREAL)) THEN slack := 0 END;  (* inf or NaN *)
  IF forstk[forp].up THEN
    forstk[forp].limit := RoffReals.Double(to + slack)
  ELSE
    forstk[forp].limit := RoffReals.Double(to - slack)
  END;
  from := GrapSym.SetVar(var, from);
  NextFor;
  GrapInput.Unput(0AX)
END ForLoop;

(* endfor: the variable stepped, and the next time round *)
PROCEDURE EndFor*;
VAR p: GrapSym.Obj;
BEGIN
  IF forp > 0 THEN
    p := forstk[forp].var;
    p.fval := Step(p.fval, forstk[forp].op, forstk[forp].by);
    NextFor
  END
END EndFor;

(* ifstat: the part chosen pushed back between newlines *)
PROCEDURE IfStat*(expr: LONGREAL; thenpart, elsepart: Str);
BEGIN
  IF GrapSym.dbg THEN
    RoffOut.String("if "); G(expr); RoffOut.String(" then <");
    RoffOut.String(thenpart^); RoffOut.String("> else <");
    IF elsepart # NIL THEN RoffOut.String(elsepart^) END;
    RoffOut.String(">"); RoffOut.Ln
  END;
  IF expr # 0 THEN
    GrapInput.Unput(0AX);
    GrapInput.PushFree(thenpart);
    GrapInput.PbStr(thenpart);
    GrapInput.Unput(0AX)
  ELSIF elsepart # NIL THEN
    GrapInput.Unput(0AX);
    GrapInput.PushFree(elsepart);
    GrapInput.PbStr(elsepart);
    GrapInput.Unput(0AX)
  END
END IfStat;

BEGIN
  forp := 0;
  endforString := RoffStrings.Concat3(0AX, "Endfor", 0AX)
END GrapFor.

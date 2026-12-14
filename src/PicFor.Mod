MODULE PicFor;
(* PicFor: pic's for loops and if statements.

   Ported from heirloom-doctools' pic/for.c (forloop, nextfor, endfor,
   ifstat), at 2e9b0c6, under its licence, the Lucent Public License
   1.02 (LICENSE.d/LUCENT.LICENSE). Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)for.c	1.3 (gritter) 10/18/05

   What the C does, which this keeps:
   - A loop's body is pushed back with "\nEndfor\n" after it, and the
     lexer's Endfor (at a line's start) steps the variable and pushes
     the body again while the variable is at most 1.001 times the
     limit, whichever way the loop goes ("BUG: this should depend on
     op and direction", the C says).
   - The step is added for "+" (or no operator), and subtracted,
     multiplied or divided by for "-", "*" or "/".
   - An if's part is pushed back between newlines.

   What it fixes (decision 11): an Endfor with no loop running, which
   the input may hold, made the C look up a NULL name and crash; here
   it does nothing, and neither does one whose variable is gone. *)

IMPORT RoffStrings, RoffReals, RoffOut, PicInput, PicSym;

CONST
  MaxFor = 10;
  SLOP = 1.001D0;

TYPE
  Str = RoffStrings.String;
  For = RECORD
    var: Str;  (* the index variable *)
    to, by: LONGREAL;
    op: CHAR;
    str: Str  (* the body *)
  END;

VAR
  forstk: ARRAY MaxFor OF For;
  forp: INTEGER;  (* forstk[0] is never used, as in the C *)
  endforString: Str;

(* the loops running forgotten, the picture being given up after a
   syntax error (the user's #1b of 2026-12-13) *)
PROCEDURE Abandon*;
VAR i: INTEGER;
BEGIN
  FOR i := 0 TO MaxFor - 1 DO forstk[i].str := NIL; forstk[i].var := NIL END;
  forp := 0
END Abandon;

(* nextfor: one more time round, or the loop done *)
PROCEDURE NextFor;
BEGIN
  IF PicInput.GetFval(forstk[forp].var^) > SLOP * forstk[forp].to THEN
    forstk[forp].str := NIL;
    DEC(forp)
  ELSE
    PicInput.PushSrc(PicInput.String, endforString);
    PicInput.PushSrc(PicInput.String, forstk[forp].str)
  END
END NextFor;

(* x as "%g" *)
PROCEDURE G(x: LONGREAL);
VAR s: ARRAY 400 OF CHAR;
BEGIN
  RoffReals.G(x, s); RoffOut.String(s)
END G;

(* forloop *)
PROCEDURE ForLoop*(var: Str; from, to: LONGREAL; op: CHAR; by: LONGREAL;
    str: Str);
BEGIN
  IF PicInput.dbg # 0 THEN
    RoffOut.String("# for "); RoffOut.String(var^);
    RoffOut.String(" from "); G(from); RoffOut.String(" to "); G(to);
    RoffOut.String(" by "); RoffOut.Char(op); RoffOut.Char(" "); G(by);
    RoffOut.String(" "); RoffOut.Ln
  END;
  IF forp + 1 >= MaxFor THEN PicInput.Fatal("for loop nested too deep") END;
  INC(forp);
  forstk[forp].var := var; forstk[forp].to := to;
  forstk[forp].op := op; forstk[forp].by := by;
  forstk[forp].str := str;
  PicSym.SetFval(var^, from);
  NextFor;
  PicInput.Unput(0AX)
END ForLoop;

(* endfor: the variable stepped, and the next time round *)
PROCEDURE EndFor*;
VAR p: PicSym.Symbol;
BEGIN
  IF forp > 0 THEN
    p := PicSym.Lookup(forstk[forp].var^);
    IF p # NIL THEN
      CASE forstk[forp].op OF
      | "+", " ": p.val.f := p.val.f + forstk[forp].by
      | "-": p.val.f := p.val.f - forstk[forp].by
      | "*": p.val.f := p.val.f * forstk[forp].by
      | "/": p.val.f := p.val.f / forstk[forp].by
      ELSE
      END;
      NextFor
    END
  END
END EndFor;

(* ifstat: the part chosen pushed back between newlines *)
PROCEDURE IfStat*(expr: LONGREAL; thenpart, elsepart: Str);
BEGIN
  IF PicInput.dbg # 0 THEN
    RoffOut.String("if "); G(expr); RoffOut.String(" then <");
    RoffOut.String(thenpart^); RoffOut.String("> else <");
    IF elsepart # NIL THEN RoffOut.String(elsepart^) END;
    RoffOut.String(">"); RoffOut.Ln
  END;
  IF expr # 0 THEN
    PicInput.Unput(0AX);
    PicInput.PushSrc(PicInput.Free, thenpart);
    PicInput.PushSrc(PicInput.String, thenpart);
    PicInput.Unput(0AX)
  ELSIF elsepart # NIL THEN
    PicInput.Unput(0AX);
    PicInput.PushSrc(PicInput.Free, elsepart);
    PicInput.PushSrc(PicInput.String, elsepart);
    PicInput.Unput(0AX)
  END
END IfStat;

BEGIN
  forp := 0;
  endforString := RoffStrings.Concat3(0AX, "Endfor", 0AX)
END PicFor.

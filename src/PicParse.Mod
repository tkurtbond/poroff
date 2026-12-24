MODULE PicParse;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PicParse: pic's grammar actions, heirloom-doctools' pic/picy.y at
   2e9b0c6, run by RoffLalr over the tables in PicTables, under
   picy.y's licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)picy.y	1.4 (gritter) 11/28/05

   A value is yacc's YYSTYPE, PicSym.Value, whose fields are apart: each
   rule reads and sets the field its symbol's %type names, as the C's
   union is read. As in the C, a rule's result starts as its first
   value (or, for an empty rule, what the stack held in its place).
   The global y of picy.y is kept, as the value makevar is given.

   What it fixes (decision 11): a place that is no place (an undefined
   name, "last box" with no box) printed by "print" read through a
   null pointer; here it is the place 0,0, as PicObj.Safe makes it. *)

IMPORT RoffLalr, RoffOut, PicSym, PicInput, PicObj, PicGen, PicFor,
  PicMath, PicLex, PicMain, T := PicTables;

TYPE
  Parser = POINTER TO ParserDesc;
  ParserDesc = RECORD (RoffLalr.ParserDesc) END;
  Object = PicSym.Object;
  Str = PicObj.Str;

VAR
  values: ARRAY RoffLalr.MaxDepth OF PicSym.Value;
  tables: RoffLalr.Tables;
  parser: Parser;
  y: PicSym.Value;  (* picy.y's y *)

PROCEDURE (p: Parser) Lex*(): INTEGER;
BEGIN RETURN PicLex.Lex()
END Lex;

PROCEDURE (p: Parser) Shift*(sp: INTEGER);
BEGIN values[sp] := PicLex.lval
END Shift;

(* yyerror *)
PROCEDURE (p: Parser) Error*(msg: ARRAY OF CHAR);
BEGIN PicInput.Error(msg)
END Error;

(* "%g\n" *)
PROCEDURE PrintG(x: LONGREAL);
BEGIN PicObj.OutG(x); RoffOut.Ln
END PrintG;

(* the C's double as a truth value, 1 or 0 *)
PROCEDURE Truth(b: BOOLEAN): LONGREAL;
BEGIN
  IF b THEN RETURN 1 ELSE RETURN 0 END
END Truth;

PROCEDURE (p: Parser) Reduce*(rule, sp, len: INTEGER);
VAR v: PicSym.Value;  (* yyval *)
  sym: PicSym.Symbol; a, b: LONGREAL; q: Object; s, t: Str;

  (* $k, as each field *)
  PROCEDURE I(k: INTEGER): INTEGER;
  BEGIN RETURN values[sp + k - 1].i
  END I;

  PROCEDURE P(k: INTEGER): Str;
  BEGIN RETURN values[sp + k - 1].p
  END P;

  PROCEDURE O(k: INTEGER): Object;
  BEGIN RETURN values[sp + k - 1].o
  END O;

  PROCEDURE F(k: INTEGER): LONGREAL;
  BEGIN RETURN values[sp + k - 1].f
  END F;

  (* getvar(s).o, y set as the C sets it *)
  PROCEDURE Var(s: Str): Object;
  BEGIN PicInput.GetVar(s^, y); RETURN y.o
  END Var;

BEGIN
  v := values[sp];
  CASE rule OF
  | 1, 2, 4, 5:
  | 3: PicInput.Error("syntax error")
  | 6: PicMain.codegen := TRUE; PicObj.MakeIAttr(0, 0)
  | 7: PicGen.RightBrace; v.o := O(2)
  | 8: y.o := O(3); sym := PicSym.MakeVar(P(1), T.PLACENAME, y); v.o := O(3)
  | 9, 10:
    IF rule = 9 THEN q := O(4) ELSE q := O(3) END;
    y.o := q; sym := PicSym.MakeVar(P(1), T.PLACENAME, y); v.o := q
  | 11: y.f := F(1); v.o := PicObj.MakeNode(T.PLACE, 0)
  | 12: PicObj.SetDir(I(1)); v.o := PicObj.MakeNode(T.PLACE, 0)
  | 13: PrintG(F(2)); v.o := PicObj.MakeNode(T.PLACE, 0)
  | 14:
    q := PicObj.Safe(O(2));
    PicObj.OutG(q.x); RoffOut.String(", "); PrintG(q.y);
    v.o := PicObj.MakeNode(T.PLACE, 0)
  | 15:
    PicObj.OutS(P(2)); RoffOut.Ln; v.o := PicObj.MakeNode(T.PLACE, 0)
  | 16:
    PicObj.ResetVar; PicObj.MakeIAttr(0, 0);
    v.o := PicObj.MakeNode(T.PLACE, 0)
  | 17 .. 21:
  | 22: PicObj.MakeVAttr(P(1))
  | 23: PicObj.MakeVAttr(P(2))
  | 24: PicObj.MakeVAttr(P(3))
  | 25:
    y.f := F(3); v.f := y.f; sym := PicSym.MakeVar(P(1), T.VARNAME, y);
    PicObj.CheckScale(P(1))
  | 26: PicInput.Copy
  | 27, 28:
  | 29: PicInput.CopyFile(P(1))
  | 30: PicInput.CopyDef(values[sp + 1].st)
  | 31: PicInput.CopyUntil(P(2))
  | 32, 34: PicFor.ForLoop(P(2), F(4), F(6), CHR(I(8)), F(9), P(10))
  | 33, 35: PicFor.ForLoop(P(2), F(4), F(6), "+", 1.0D0, P(7))
  | 36: PicFor.IfStat(F(2), P(3), P(4))
  | 37: PicFor.IfStat(F(2), P(3), NIL)
  | 38:
  | 39: s := P(1); t := P(3); v.f := Truth(s^ = t^)
  | 40: s := P(1); t := P(3); v.f := Truth(s^ # t^)
  | 41: y.f := 0; sym := PicSym.MakeVar(P(1), T.VARNAME, y)
  | 42: v.i := ORD("+")
  | 43: v.i := ORD("-")
  | 44: v.i := ORD("*")
  | 45: v.i := ORD("/")
  | 46: v.i := ORD(" ")
  | 47: PicGen.LeftBrace; v.o := NIL  (* leftthing('{') returns 0 *)
  | 48: v.o := PicGen.Box()
  | 49, 50: v.o := PicGen.Circle(I(1))
  | 51: v.o := PicGen.Arc(I(1))
  | 52 .. 54: v.o := PicGen.Line(I(1))
  | 55: v.o := PicGen.Move()
  | 56: v.o := PicGen.Text()
  | 57: v.o := PicGen.Troff(P(1))
  | 58:  (* the mid-rule action: $1 is lbracket, three below *)
    v.o := PicGen.RightBracket(values[sp - 3].o)
  | 59: v.o := PicGen.Block(O(1), O(4))
  | 60: v.o := PicGen.LeftBracket()
  | 61, 62:
  | 63: PicObj.MakeFAttr(I(1), 1, F(2))
  | 64: PicObj.MakeFAttr(I(1), PicSym.Default, 0)
  | 65: PicObj.MakeFAttr(PicObj.CurDir(), 1, F(1))
  | 66: PicObj.MakeFAttr(I(1), 1, F(2))
  | 67: PicObj.MakeFAttr(I(1), PicSym.Default, 0)
  | 68 .. 71: PicObj.MakeOAttr(I(1), O(2))
  | 72: PicObj.MakeIAttr(T.WITHTOK, I(2))
  | 73:
    PicObj.MakeOAttr(T.PLACE,
      PicObj.GetBlock(PicObj.GetLast(1, T.BLOCK), P(3)))
  | 74:
    PicObj.MakeOAttr(T.PLACE, PicObj.GetPos(
      PicObj.GetBlock(PicObj.GetLast(1, T.BLOCK), P(3)), I(4)))
  | 75: PicObj.MakeOAttr(T.PLACE, O(2))
  | 76: PicObj.MakeIAttr(T.SAME, I(1))
  | 77: PicObj.MakeTAttr(I(1), NIL)
  | 78: PicObj.MakeIAttr(T.HEAD, I(1))
  | 79: PicObj.MakeFAttr(T.DOT, 1, F(2))
  | 80: PicObj.MakeFAttr(T.DOT, PicSym.Default, 0)
  | 81: PicObj.MakeFAttr(T.DASH, 1, F(2))
  | 82: PicObj.MakeFAttr(T.DASH, PicSym.Default, 0)
  | 83: PicObj.MakeFAttr(T.CHOP, 1, F(2))
  | 84: PicObj.MakeFAttr(T.CHOP, PicSym.Default, 0)
  | 85:
    s := P(2); PicInput.GetVar(s^, y);
    PicObj.MakeAttr(T.CHOP, T.PLACENAME, y, "o")
  | 86: PicObj.MakeFAttr(T.FILL, 1, F(2))
  | 87: PicObj.MakeFAttr(T.FILL, PicSym.Default, 0)
  | 88: PicObj.MakeIAttr(T.NOEDGE, 0)
  | 89 .. 91:
  | 92: PicObj.MakeTAttr(PicSym.Center, P(1))
  | 93: PicObj.MakeTAttr(I(2), P(1))
  | 94: PicObj.AddTAttr(I(2))
  | 95:
  | 96, 97: v.p := PicObj.SprintGen(P(3))
  | 98: PicObj.ExprSave(F(1)); v.i := 0
  | 99: PicObj.ExprSave(F(3))
  | 100:
  | 101: v.o := O(2)
  | 102: v.o := PicObj.MakePos(F(1), F(3))
  | 103: v.o := PicObj.FixPos(O(1), F(3), F(5))
  | 104: v.o := PicObj.FixPos(O(1), -F(3), -F(5))
  | 105: v.o := PicObj.FixPos(O(1), F(4), F(6))
  | 106: v.o := PicObj.FixPos(O(1), -F(4), -F(6))
  | 107: v.o := PicObj.AddPos(O(1), O(3))
  | 108: v.o := PicObj.SubPos(O(1), O(3))
  | 109:
    a := PicObj.GetComp(O(2), T.DOTX); b := PicObj.GetComp(O(4), T.DOTY);
    v.o := PicObj.MakePos(a, b)
  | 110, 111: v.o := PicObj.MakeBetween(F(1), O(3), O(5))
  | 112: v.o := Var(P(1))
  | 113: v.o := PicObj.GetPos(Var(P(1)), I(2))
  | 114: v.o := PicObj.GetPos(Var(P(2)), I(1))
  | 115: v.o := PicObj.GetHere()
  | 116: v.o := PicObj.GetLast(I(1), I(2))
  | 117: v.o := PicObj.GetPos(PicObj.GetLast(I(1), I(2)), I(3))
  | 118: v.o := PicObj.GetPos(PicObj.GetLast(I(2), I(3)), I(1))
  | 119: v.o := PicObj.GetFirst(I(1), I(2))
  | 120: v.o := PicObj.GetPos(PicObj.GetFirst(I(1), I(2)), I(3))
  | 121: v.o := PicObj.GetPos(PicObj.GetFirst(I(2), I(3)), I(1))
  | 122:
  | 123: v.o := PicObj.GetPos(O(1), I(2))
  | 124: v.o := PicObj.GetPos(O(2), I(1))
  | 125: v.o := PicObj.GetBlock(PicObj.GetLast(I(1), I(2)), P(4))
  | 126: v.o := PicObj.GetBlock(PicObj.GetFirst(I(1), I(2)), P(4))
  | 127: v.o := PicObj.GetBlock(Var(P(1)), P(3))
  | 128: v.i := I(1) + 1
  | 129:
  | 130: v.i := 1
  | 131 .. 139:
  | 140: s := P(1); v.f := PicInput.GetFval(s^)
  | 141:
  | 142: v.f := F(1) + F(3)
  | 143: v.f := F(1) - F(3)
  | 144: v.f := F(1) * F(3)
  | 145:
    b := F(3);
    IF b = 0 THEN PicInput.Warning("division by 0"); b := 1 END;
    v.f := F(1) / b
  | 146:
    b := F(3);
    IF PicMath.Long(b) = 0 THEN
      PicInput.Warning("mod division by 0"); b := 1
    END;
    v.f := PicMath.Rem(PicMath.Long(F(1)), PicMath.Long(b))
  | 147: v.f := -F(2)
  | 148, 149: v.f := F(2)
  | 150 .. 154: v.f := PicObj.GetComp(O(1), I(2))
  | 155: v.f := PicObj.GetBlkVar(Var(P(1)), P(3))
  | 156: v.f := PicObj.GetBlkVar(PicObj.GetLast(I(1), I(2)), P(4))
  | 157: v.f := PicObj.GetBlkVar(PicObj.GetFirst(I(1), I(2)), P(4))
  | 158: v.f := Truth(F(1) > F(3))
  | 159: v.f := Truth(F(1) < F(3))
  | 160: v.f := Truth(F(1) <= F(3))
  | 161: v.f := Truth(F(1) >= F(3))
  | 162: v.f := Truth(F(1) = F(3))
  | 163: v.f := Truth(F(1) # F(3))
  | 164: v.f := Truth((F(1) # 0) & (F(3) # 0))
  | 165: v.f := Truth((F(1) # 0) OR (F(3) # 0))
  | 166: v.f := Truth(F(2) = 0)
  | 167: v.f := PicMath.Log(F(3))
  | 168: v.f := PicMath.Exp(F(3))
  | 169: v.f := PicMath.Pow(F(1), F(3))
  | 170: v.f := PicMath.Sin(F(3))
  | 171: v.f := PicMath.Cos(F(3))
  | 172: v.f := PicMath.Atan2(F(3), F(5))
  | 173: v.f := PicMath.Sqrt(F(3))
  | 174: v.f := PicMath.Rand()
  | 175: IF F(3) >= F(5) THEN v.f := F(3) ELSE v.f := F(5) END
  | 176: IF F(3) <= F(5) THEN v.f := F(3) ELSE v.f := F(5) END
  | 177: v.f := PicMath.Long(F(3))
  END;
  values[sp] := v
END Reduce;

(* yyparse: one picture, from PicLex's tokens *)
PROCEDURE Parse;
VAR r: INTEGER;
BEGIN
  r := RoffLalr.Parse(parser, tables)
END Parse;

BEGIN
  tables := T.Get();
  NEW(parser);
  PicMain.parse := Parse
END PicParse.

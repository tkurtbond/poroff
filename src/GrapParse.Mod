MODULE GrapParse;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapParse: grap's grammar actions, heirloom-doctools' grap/grap.y
   at 2e9b0c6, run by RoffLalr over the tables in GrapTables, under
   grap.y's licence, the Lucent Public License 1.02
   (LICENSE.d/LUCENT.LICENSE). Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/grap/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)grap.y	1.3 (gritter) 10/18/05

   A value is yacc's YYSTYPE, GrapSym.Value, whose fields are apart:
   each rule reads and sets the field its symbol's %type names, as the
   C's union is read. As in the C, a rule's result starts as its first
   value (or, for an empty rule, what the stack held in its place). *)

IMPORT RoffLalr, RoffDiag, RoffReals, RoffStrings, GrapSym, GrapInput,
  GrapLex, GrapMain, GrapMath, GrapAttr, GrapPlot, GrapTicks, GrapPrint,
  GrapFor, T := GrapTables;

TYPE
  Parser = POINTER TO ParserDesc;
  ParserDesc = RECORD (RoffLalr.ParserDesc) END;
  Str = RoffStrings.String;
  Obj = GrapSym.Obj;
  Attr = GrapSym.Attr;

VAR
  values: ARRAY RoffLalr.MaxDepth OF GrapSym.Value;
  tables: RoffLalr.Tables;
  parser: Parser;

PROCEDURE (p: Parser) Lex*(): INTEGER;
BEGIN RETURN GrapLex.Lex()
END Lex;

PROCEDURE (p: Parser) Shift*(sp: INTEGER);
BEGIN values[sp] := GrapLex.lval
END Shift;

(* yyerror *)
PROCEDURE (p: Parser) Error*(msg: ARRAY OF CHAR);
BEGIN GrapInput.Error(msg)
END Error;

(* the C's double as a truth value, 1 or 0 *)
PROCEDURE Truth(b: BOOLEAN): LONGREAL;
BEGIN
  IF b THEN RETURN 1 ELSE RETURN 0 END
END Truth;

(* "print": fprintf(stderr, "\t%s\n", s) *)
PROCEDURE PrintErr(s-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.Char(09X); RoffDiag.String(s); RoffDiag.Ln;
  RoffDiag.End
END PrintErr;

(* the string of a string's attribute, or NIL *)
PROCEDURE SVal(a: Attr): Str;
BEGIN
  IF a = NIL THEN RETURN NIL END;
  RETURN a.sval
END SVal;

PROCEDURE (p: Parser) Reduce*(rule, sp, len: INTEGER);
VAR v: GrapSym.Value;  (* yyval *)
  a: LONGREAL; s: ARRAY 400 OF CHAR;

  PROCEDURE I(k: INTEGER): INTEGER;
  BEGIN RETURN values[sp + k - 1].i
  END I;

  PROCEDURE P(k: INTEGER): Str;
  BEGIN RETURN values[sp + k - 1].p
  END P;

  PROCEDURE F(k: INTEGER): LONGREAL;
  BEGIN RETURN values[sp + k - 1].f
  END F;

  PROCEDURE O(k: INTEGER): Obj;
  BEGIN RETURN values[sp + k - 1].op
  END O;

  PROCEDURE A(k: INTEGER): Attr;
  BEGIN RETURN values[sp + k - 1].ap
  END A;

  PROCEDURE Pt(k: INTEGER; VAR pt: GrapSym.Point);
  BEGIN pt := values[sp + k - 1].pt
  END Pt;

  PROCEDURE Eq(k, l: INTEGER): BOOLEAN;
  VAR x, y: Str;
  BEGIN x := P(k); y := P(l); RETURN x^ = y^
  END Eq;

BEGIN
  v := values[sp];
  CASE rule OF
  | 1: IF GrapMain.codegen & ~GrapInput.synerr THEN GrapPrint.Graph(NIL) END
  | 2: GrapMain.codegen := FALSE
  | 3: GrapMain.codegen := FALSE; GrapInput.Warning("syntax error")
  | 7: GrapPrint.Graph(P(1)); GrapPrint.EndStat
  | 9, 10: GrapPrint.EndStat
  | 11, 12, 13, 14, 16, 17, 18, 20: GrapMain.codegen := TRUE
  | 21: GrapMain.codegen := TRUE; GrapPlot.Pic(P(1))
  | 25: GrapMain.codegen := TRUE; GrapPlot.NumList
  | 27: RoffReals.G(F(2), s); PrintErr(s)
  | 28: IF values[sp + 1].ap.sval # NIL THEN PrintErr(values[sp + 1].ap.sval^)
    ELSE PrintErr("(null)")
    END
  | 30: GrapAttr.SaveNum(0, F(1)); v.i := 1
  | 31: GrapAttr.SaveNum(I(1), F(2)); v.i := I(1) + 1
  | 32: GrapAttr.SaveNum(I(1), F(3)); v.i := I(1) + 1
  | 34: v.f := -F(2)
  | 35: v.f := F(2)
  | 36: GrapAttr.Label(I(2), A(3))
  | 40, 41, 42: GrapAttr.LabelMove(I(1), F(2))
  | 43: GrapAttr.LabelWid(F(2))
  | 45: v.i := 0
  | 46: GrapTicks.FrameHt(F(2))
  | 47: GrapTicks.FrameWid(F(2))
  | 48: GrapTicks.FrameSide(I(1), A(2))
  | 49: GrapTicks.FrameSide(0, A(1))
  | 52: v.i := 0
  | 53: v.ap := GrapAttr.MakeAttr(I(1), F(2), NIL, 0, 0)
  | 59: v.ap := GrapAttr.MakeAttr(0, 0, NIL, 0, 0)
  | 60: GrapTicks.Ticks
  | 63: GrapTicks.TickSide(I(1))
  | 64: GrapTicks.TickDir(T.INTOK, F(2), TRUE)
  | 65: GrapTicks.TickDir(T.OUT, F(2), TRUE)
  | 66: GrapTicks.TickDir(T.INTOK, 0, FALSE)
  | 67: GrapTicks.TickDir(T.OUT, 0, FALSE)
  | 68, 69:
    (* ticks' list with no side named before it: a syntax error, as
       Ted Faber's grap's grammar makes it (the user's #2b of Phase
       12.1, chunk 2, 2026-12-14). The C wrote the list's header and
       nothing under it, and a side after the list turned that side's
       own ticks off. *)
    IF GrapTicks.tside = 0 THEN GrapInput.Error("syntax error")
    ELSE
      GrapTicks.SetList;
      IF rule = 68 THEN GrapTicks.TickList(O(2), TRUE)
      ELSE GrapTicks.TickList(O(1), TRUE)
      END
    END
  | 70: GrapTicks.TickOff(I(1))
  | 71: GrapTicks.TickOff(GrapSym.Left + GrapSym.Right + GrapSym.Top + GrapSym.Bot)
  | 75: GrapTicks.SaveTick(F(1), NIL)
  | 76: GrapTicks.SaveTick(F(1), SVal(A(2)))
  | 77: GrapTicks.Iterator(F(3), F(6), CHR(I(8)), F(9), P(10)); v.op := O(2)
  | 78: GrapTicks.Iterator(F(3), F(6), "+", 1, P(7)); v.op := O(2)
  | 79: v.i := ORD("+")
  | 80: v.i := ORD("-")
  | 81: v.i := ORD("*")
  | 82: v.i := ORD("/")
  | 83: v.i := ORD(" ")
  | 84: v.p := SVal(A(1))
  | 85: v.p := NIL
  | 86: GrapTicks.Ticks
  | 89: GrapTicks.TickSide(I(1))
  | 90: GrapTicks.TickSide(GrapSym.Bot)
  | 91: GrapTicks.TickSide(GrapSym.Left)
  | 92: GrapTicks.GridDesc(A(1))
  | 93, 94:
    (* grid's list with no side named before it: a syntax error, as
       ticks' (the user's #1b of Phase 12.1, chunk 2, 2026-12-14, after
       #2b); the C wrote an empty Grid_gg: header, and a side after
       the list turned that side's own ticks off. *)
    IF GrapTicks.tside = 0 THEN GrapInput.Error("syntax error")
    ELSE
      GrapTicks.SetList;
      IF rule = 93 THEN GrapTicks.GridList(O(2))
      ELSE GrapTicks.GridList(O(1))
      END
    END
  | 95, 96: GrapTicks.GridTickOff
  | 98: GrapPlot.Line(I(1), values[sp + 2].pt, values[sp + 4].pt, A(6))
  | 99: GrapPlot.Line(I(1), values[sp + 3].pt, values[sp + 5].pt, A(2))
  | 100: GrapPlot.Circle(F(3), values[sp + 4].pt)
  | 101: GrapPlot.Circle(F(5), values[sp + 2].pt)
  | 102: GrapPlot.Circle(0, values[sp + 2].pt)
  | 104: v.ap := GrapAttr.AddAttr(A(1), A(2))
  | 105: v.ap := GrapAttr.MakeSAttr(P(1))
  | 106: v.ap := GrapAttr.MakeSAttr(GrapAttr.Sprntf(P(3), NIL))
  | 107: v.ap := GrapAttr.MakeSAttr(GrapAttr.Sprntf(P(3), A(5)))
  | 108: v.ap := GrapAttr.MakeFAttr(T.NUMBER, F(1))
  | 109: v.ap := GrapAttr.AddAttr(A(1), GrapAttr.MakeFAttr(T.NUMBER, F(3)))
  | 112: v.ap := NIL
  | 113: GrapAttr.SetJust(I(1))
  | 114: GrapAttr.SetSize(I(2), F(3))
  | 115: GrapPlot.Coord(O(2))
  | 116: GrapPlot.ResetCoord(O(2))
  | 119: GrapPlot.CoordLog(I(1))
  | 120: GrapPlot.CoordX(values[sp + 1].pt)
  | 121: GrapPlot.CoordY(values[sp + 1].pt)
  | 122: GrapAttr.MakePoint(O(2), F(3), F(5), v.pt); GrapPlot.CoordX(v.pt)
  | 123: GrapAttr.MakePoint(O(2), F(3), F(5), v.pt); GrapPlot.CoordY(v.pt)
  | 124: GrapAttr.MakePoint(O(3), F(4), F(6), v.pt); GrapPlot.CoordX(v.pt)
  | 125: GrapAttr.MakePoint(O(3), F(4), F(6), v.pt); GrapPlot.CoordY(v.pt)
  | 126: v.i := GrapSym.XFlag
  | 127: v.i := GrapSym.YFlag
  | 128, 129, 130: v.i := GrapSym.XFlag + GrapSym.YFlag
  | 131: GrapPlot.Plot(A(1), values[sp + 2].pt)
  | 132: GrapPlot.Plot(A(2), values[sp + 3].pt)
  | 133: GrapPlot.PlotNum(F(2), P(3), values[sp + 4].pt)
  | 134: GrapPlot.DrawDesc(I(1), O(2), A(3), NIL)
  | 135: GrapPlot.DrawDesc(I(1), O(2), A(3), SVal(A(4)))
  | 136: GrapPlot.DrawDesc(I(1), O(2), A(4), SVal(A(3)))
  | 139: GrapPlot.Next(O(2), values[sp + 3].pt, A(5))
  | 140: GrapInput.Copy
  | 143: GrapInput.CopyFile(SVal(A(1)))
  | 144: GrapInput.CopyDef(O(2))
  | 145: GrapInput.CopyUntil(SVal(A(2)))
  | 146, 148: GrapFor.ForLoop(O(2), F(4), F(6), CHR(I(8)), F(9), P(10))
  | 147, 149: GrapFor.ForLoop(O(2), F(4), F(6), "+", 1, P(7))
  | 150: GrapFor.IfStat(F(2), P(3), P(4))
  | 151: GrapFor.IfStat(F(2), P(3), NIL)
  | 154: v.f := Truth((F(1) # 0) & (F(3) # 0))
  | 155: v.f := Truth((F(1) # 0) OR (F(3) # 0))
  | 156: v.f := Truth(Eq(1, 3))
  | 157: v.f := Truth(~Eq(1, 3))
  | 158: GrapAttr.MakePoint(O(1), F(2), F(4), v.pt)
  | 159: GrapAttr.MakePoint(O(1), F(3), F(5), v.pt)
  | 160: v.i := ORD(",")
  | 162: v.op := GrapSym.Lookup(GrapPlot.curr.s^, TRUE)
  | 165: v.f := F(2)
  | 166: v.f := GrapSym.GetVar(O(1))
  | 167: v.f := F(1) + F(3)
  | 168: v.f := F(1) - F(3)
  | 169: v.f := F(1) * F(3)
  | 170:
    a := F(3);
    IF a = 0 THEN GrapInput.Warning("division by 0"); a := 1 END;
    v.f := F(1) / a
  | 171:
    IF GrapMath.Long(F(3)) = 0 THEN
      GrapInput.Warning("mod division by 0");
      v.f := GrapMath.Rem(GrapMath.Long(F(1)), 1)
    ELSE v.f := GrapMath.Rem(GrapMath.Long(F(1)), GrapMath.Long(F(3)))
    END
  | 172: v.f := -F(2)
  | 173: v.f := F(2)
  | 174: v.f := F(2)
  | 175: v.f := GrapMath.Log(F(3))
  | 176: v.f := GrapMath.Exp(F(3))
  | 177: v.f := GrapMath.Pow(F(1), F(3))
  | 178: v.f := GrapMath.Sin(F(3))
  | 179: v.f := GrapMath.Cos(F(3))
  | 180: v.f := GrapMath.Atan2(F(3), F(5))
  | 181: v.f := GrapMath.Sqrt(F(3))
  | 182: v.f := GrapMath.Rand()
  | 183: IF F(3) >= F(5) THEN v.f := F(3) ELSE v.f := F(5) END
  | 184: IF F(3) <= F(5) THEN v.f := F(3) ELSE v.f := F(5) END
  | 185: v.f := GrapMath.Long(F(3))
  | 186: v.f := Truth(F(1) > F(3))
  | 187: v.f := Truth(F(1) < F(3))
  | 188: v.f := Truth(F(1) <= F(3))
  | 189: v.f := Truth(F(1) >= F(3))
  | 190: v.f := Truth(F(1) = F(3))
  | 191: v.f := Truth(F(1) # F(3))
  | 192: v.f := Truth((F(1) # 0) & (F(3) # 0))
  | 193: v.f := Truth((F(1) # 0) OR (F(3) # 0))
  | 194: v.f := Truth(F(2) = 0)
  | 195: v.f := GrapSym.SetVar(O(1), F(3))
  | 199: v.f := 0
  ELSE
  END;
  values[sp] := v
END Reduce;

(* yyparse: one graph, from GrapLex's tokens *)
PROCEDURE Parse;
VAR r: INTEGER;
BEGIN
  r := RoffLalr.Parse(parser, tables)
END Parse;

BEGIN
  tables := T.Get();
  NEW(parser);
  GrapMain.parse := Parse
END GrapParse.

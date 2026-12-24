MODULE EqnParse;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* EqnParse: eqn's grammar actions, heirloom-doctools' eqn/e.y at
   2e9b0c6, run by RoffLalr over the tables in EqnTables, under e.y's
   licence, the CDDL (LICENSE.d/OPENSOLARIS.LICENSE). Its headers:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	from "e.y	1.6	05/06/10 SMI"	"ucbeqn:e.y 1.1"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)e.y	1.7 (gritter) 10/2/07

	Changes Copyright (c) 2014 Carsten Kunze (carsten.kunze at arcor.de)

   A value is yacc's YYSTYPE, the union of an int and a string, here
   both, as EqnLex.Value: copying one copies the union. As in the C,
   a rule's result starts as its first value (or, for an empty rule,
   whatever the stack held in that place), and the C functions that set
   yyval.token return it here. *)

IMPORT EqnBox, EqnIo, EqnLayout, EqnLex, EqnTables, RoffLalr, RoffStrings;

TYPE
  Parser = POINTER TO ParserDesc;
  ParserDesc = RECORD (RoffLalr.ParserDesc) END;

VAR
  values: ARRAY RoffLalr.MaxDepth OF EqnLex.Value;
  tables: RoffLalr.Tables;
  parser: Parser;

PROCEDURE (p: Parser) Lex*(): INTEGER;
BEGIN RETURN EqnLex.Lex()
END Lex;

PROCEDURE (p: Parser) Shift*(sp: INTEGER);
BEGIN values[sp] := EqnLex.lval
END Shift;

(* yyerror: nothing; the rule stuff: error says "syntax error" *)
PROCEDURE (p: Parser) Error*(msg: ARRAY OF CHAR);
END Error;

(* ((char * ) s)[0], a signed char *)
PROCEDURE First(s: EqnIo.String): INTEGER;
BEGIN RETURN EqnIo.Signed(s[0])
END First;

PROCEDURE (p: Parser) Reduce*(rule, sp, len: INTEGER);
  VAR v: EqnLex.Value;  (* yyval *)
    t: INTEGER; str: EqnIo.String;

  (* $k, the int *)
  PROCEDURE D(k: INTEGER): INTEGER;
  BEGIN RETURN values[sp + k - 1].token
  END D;

  (* $k, the string *)
  PROCEDURE S(k: INTEGER): EqnIo.String;
  BEGIN RETURN values[sp + k - 1].str
  END S;

BEGIN
  v := values[sp];
  CASE rule OF
  | 1: EqnBox.Putout(D(1))
  | 2: EqnIo.Error(EqnIo.NotFatal, "syntax error", "", "")
  | 3: EqnIo.eqnreg := 0
  | 4:
  | 5: v.token := EqnBox.Eqnbox(D(1), D(2), FALSE)
  | 6: v.token := EqnBox.Eqnbox(D(1), D(2), TRUE)
  | 7: EqnBox.Lineup(0, v.token)
  | 8: v.token := D(2); EqnBox.Lineup(1, v.token)
  | 9: v.token := EqnIo.ct
  | 10, 11:
  | 12: EqnLayout.Column(ORD("L"), D(1))
  | 13: EqnLayout.Column(ORD("C"), D(1))
  | 14: EqnLayout.Column(ORD("R"), D(1))
  | 15: EqnLayout.Column(ORD("-"), D(1))
  | 16 .. 19: v.token := EqnIo.ct; EqnIo.PushLp(0)  (* column sets it *)
  | 20, 21: v.token := D(2)
  | 22: v.token := 0
  | 23: v.token := EqnLayout.Over(D(1), D(3))
  | 24: v.token := EqnBox.Mark(D(2))
  | 25: v.token := EqnBox.Size(D(1), D(2))
  | 26: v.token := EqnBox.Font(D(1), D(2))
  | 27: v.token := EqnBox.Fatbox(D(2))
  | 28: v.token := EqnLayout.Sqrt(D(2))
  | 29 .. 32:
    IF rule = 29 THEN t := ORD("L") ELSIF rule = 30 THEN t := ORD("C")
    ELSIF rule = 31 THEN t := ORD("R") ELSE t := ORD("-")
    END;
    v.token := EqnLayout.Pile(t, D(1), EqnIo.ct); EqnIo.ct := D(1)
  | 33: v.token := EqnLayout.Shift2(D(1), D(3), D(4))
  | 34, 35: v.token := EqnLayout.Bshiftb(D(1), D(2), D(3))
  | 36: v.token := EqnLayout.Integral(D(1), D(3), D(4))
  | 37: v.token := EqnLayout.Integral(D(1), D(3), 0)
  | 38: v.token := EqnLayout.Integral(D(1), 0, D(3))
  | 39: v.token := EqnLayout.Integral(D(1), 0, 0)
  | 40: v.token := EqnLayout.Paren(D(1), S(1), D(2), D(3), S(3))
  | 41:
  | 42: v.token := EqnLayout.FromTo(D(1), D(3), D(4)); EqnIo.fromflg := 0
  | 43: v.token := EqnLayout.FromTo(D(1), 0, D(3))
  | 44: v.token := EqnLayout.Diacrit(D(1), D(2))
  | 45: v.token := EqnLayout.Move(EqnTables.FWD, D(1), D(2))
  | 46: v.token := EqnLayout.Move(EqnTables.UP, D(1), D(2))
  | 47: v.token := EqnLayout.Move(EqnTables.BACK, D(1), D(2))
  | 48: v.token := EqnLayout.Move(EqnTables.DOWN, D(1), D(2))
  | 49: v.token := EqnLayout.Matrix(D(1))
  | 50: v.token := EqnLayout.SetIntegral()
  | 51 .. 54: str := S(2); v.token := RoffStrings.Atoi(str^, 0)
  | 55: v.token := EqnTables.HAT
  | 56: v.token := EqnTables.VEC
  | 57: v.token := EqnTables.DYAD
  | 58: v.token := EqnTables.BAR
  | 59: v.token := EqnTables.UNDER
  | 60: v.token := EqnTables.DOT
  | 61: v.token := EqnTables.TILDE
  | 62: v.token := EqnTables.DOTDOT
  | 63:
    v.token := EqnIo.Trunc(EqnIo.ps); EqnIo.ps := EqnIo.ps - 3;
    EqnIo.fromflg := 1;
    IF EqnIo.dbg THEN
      EqnIo.Str(".	from: old ps "); EqnIo.Int(v.token);
      EqnIo.Str(", new ps "); EqnIo.Real(EqnIo.ps); EqnIo.Str(", fflg ");
      EqnIo.Int(EqnIo.fromflg); EqnIo.Ln
    END
  | 64:
    v.token := EqnIo.Trunc(EqnIo.ps);
    IF EqnIo.fromflg = 0 THEN EqnIo.ps := EqnIo.ps - 3 END;
    IF EqnIo.dbg THEN
      EqnIo.Str(".	to: old ps "); EqnIo.Int(v.token);
      EqnIo.Str(", new ps "); EqnIo.Real(EqnIo.ps); EqnIo.Ln
    END
  | 65, 67:
    (* paren's whole delimiter (#1b, #2b): a copy, since the lexer's
       next token overwrites its buffer before paren reads it *)
    v.token := First(S(2)); str := S(2);
    IF str # NIL THEN v.str := RoffStrings.New(str^) ELSE v.str := NIL END
  | 66: v.token := ORD("{"); v.str := NIL
  | 68: v.token := ORD("}"); v.str := NIL
  | 69: v.token := 0; v.str := NIL
  | 70: EqnIo.PushLp(D(1))
  | 71: EqnIo.PushLp(D(3))
  | 72 .. 75: v.token := EqnIo.ct
  | 76: v.token := EqnIo.Trunc(EqnIo.ps); EqnBox.Setsize(S(2))
  | 77: v.token := EqnBox.Setfont(EqnIo.Rom)
  | 78: v.token := EqnBox.Setfont(EqnIo.ital)
  | 79: v.token := EqnBox.Setfont(EqnIo.bld)
  | 80: v.token := EqnBox.Setfont(First(S(2)))
  | 81: v.token := EqnLayout.Shift(EqnTables.SUB)
  | 82: v.token := EqnLayout.Shift(EqnTables.SUP)
  | 83: v.token := D(2)
  | 84, 85:
    IF rule = 84 THEN t := EqnTables.QTEXT ELSE t := EqnTables.CONTIG END;
    v.token := EqnBox.Text(t, S(1))
  | 86: v.token := EqnBox.Text(EqnTables.SPACE, NIL)
  | 87: v.token := EqnBox.Text(EqnTables.THIN, NIL)
  | 88: v.token := EqnBox.Text(EqnTables.TAB, NIL)
  | 89: v.token := EqnBox.Funny(EqnTables.SUM)
  | 90: v.token := EqnBox.Funny(EqnTables.PROD)
  | 91: v.token := EqnBox.Funny(EqnTables.UNION)
  | 92: v.token := EqnBox.Funny(EqnTables.INTER)
  | 93, 94:
  END;
  values[sp] := v
END Reduce;

(* yyparse: one equation, from EqnLex's tokens *)
PROCEDURE Parse*;
  VAR r: INTEGER;
BEGIN
  r := RoffLalr.Parse(parser, tables)
END Parse;

BEGIN
  tables := EqnTables.Get();
  NEW(parser)
END EqnParse.

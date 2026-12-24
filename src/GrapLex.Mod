MODULE GrapLex;
(*
 * Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.
 *
 * Derived from Plan 9 v4 /sys/src/cmd/grap/
 *
 * Copyright (C) 2003, Lucent Technologies Inc. and others.
 * All Rights Reserved.
 *
 * Distributed under the terms of the Lucent Public License Version 1.02.
 *)
(*	from Sccsid @(#)grapl.l	1.4 (gritter) 11/22/05	*)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* GrapLex: grap's lexer, the actions of heirloom-doctools'
   grap/grapl.l, run on flex's tables (GrapLexTables) by RoffFlex as
   flex's yylex runs them, reading grap's input (GrapInput.Input) a
   character at a time, as grapl.l's YY_INPUT does. Lucent Public
   License 1.02 (LICENSE.d/LUCENT.LICENSE), as grapl.l is.

   Lex is yylex, its token's value in lval. The rules are numbered as
   GrapLexTables' comment lists them. What the C does, and poroff
   keeps:

   - `input()` in the actions is flex's (it reads what flex has read
     ahead first), `xxunput` grap's: sh's delimiter is read with
     flex's, and a definition's look at the "(" after its name gives
     the character back to grap's input.
   - "do", "then" and "else" read their bodies from grap's input,
     after what flex has read ahead (the blank after the word).
   - A name is always entered in the table (lookup(..., 1)), and is a
     NAME, a VARNAME or a definition expanded.
   - ".G2" at the start of a line, wherever it comes from, ends the
     graph (EOF, the parser's end); any other line beginning with a
     "." and no digit is a PIC token, passed to pic.
   - A string's `\"` and `\\` are kept as two characters each and not
     counted against its length, which a warning stops at its 1499th
     other character, the rest of it then read as statements.

   As in pic (Phase 11's choices of 2026-12-13, made in grap as they
   were made there):

   - a byte above 127 outside a string is a token of its own (#2b), not
     the negative token, the parser's end, the C's signed char gave;
   - a character `define` or `thru` can't take is an error (#3b), where
     flex's ECHO copied it to the output;
   - a definition's body is read before what flex read ahead of its
     name (#4b).

   Decision 11: a string's escapes, which the C added to its 1500-byte
   buffer unchecked, go into one that grows. *)

IMPORT RoffFlex, RoffStrings, RoffReals, GrapLexTables, GrapTables,
  GrapSym, GrapInput, GrapFor;

CONST
  Tab = 9X;
  CBufLen = 1500;  (* CBUFLEN: a string's length, its escapes aside *)
  Eof* = -1;  (* the token ".G2" gives *)

TYPE
  Str = RoffStrings.String;

  Scanner = POINTER TO ScannerDesc;
  ScannerDesc = RECORD (RoffFlex.ScannerDesc) END;

VAR
  lval*: GrapSym.Value;  (* yylval *)
  s: Scanner;
  cbuf: Str;
  clen: INTEGER;
  delim: CHAR;  (* sh's closing delimiter *)
  shcnt: INTEGER;  (* sh's "{" not yet closed, when delim is "}" *)

(* YY_INPUT: a character of grap's input; a NUL ends it *)
PROCEDURE (sc: Scanner) Read*(VAR ch: CHAR): BOOLEAN;
BEGIN
  ch := GrapInput.Input();
  RETURN ch # 0X
END Read;

(* yytext, as a string of its own *)
PROCEDURE Text(): Str;
VAR t: Str;
BEGIN
  NEW(t, RoffFlex.Length(s) + 1);
  RoffFlex.Text(s, t^);
  RETURN t
END Text;

(* yytext from its i'th byte on *)
PROCEDURE TextFrom(i: INTEGER): Str;
VAR t: Str;
BEGIN
  t := Text();
  RETURN RoffStrings.Sub(t^, i, RoffStrings.Length(t^) - i)
END TextFrom;

(* a byte added to the string, its buffer grown if need be *)
PROCEDURE Put(c: CHAR);
VAR t: Str; i: INTEGER;
BEGIN
  IF clen + 1 >= LEN(cbuf^) THEN
    NEW(t, 2 * LEN(cbuf^));
    FOR i := 0 TO clen - 1 DO t[i] := cbuf[i] END;
    cbuf := t
  END;
  cbuf[clen] := c; INC(clen)
END Put;

(* CADD: c added to the string; at its 1499th byte a warning, and the
   string is done with *)
PROCEDURE Cadd(c: CHAR);
BEGIN
  Put(c);
  IF clen >= CBufLen - 1 THEN
    GrapInput.Warning("string too long");
    RoffFlex.Begin(s, GrapLexTables.A)
  END
END Cadd;

(* What flex read ahead of the last match given back to grap's input,
   so a definition expanded is read before it (pic's #4b). Given back
   in reverse, they come off the ring of messages' context, and go on
   it again when they are read. *)
PROCEDURE GiveBackReadAhead;
VAR ahead, t: Str; n, i: INTEGER;
BEGIN
  n := 0; NEW(ahead, 64);
  WHILE RoffFlex.Buffered(s) DO
    IF n = LEN(ahead^) THEN
      NEW(t, 2 * n);
      FOR i := 0 TO n - 1 DO t[i] := ahead[i] END;
      ahead := t
    END;
    ahead[n] := RoffFlex.Input(s); INC(n)
  END;
  WHILE n > 0 DO DEC(n); GrapInput.Unput(ahead[n]) END
END GiveBackReadAhead;

(* p, a definition, expanded: with its arguments if a "(" follows *)
PROCEDURE Expand(p: GrapSym.Obj);
VAR c: CHAR;
BEGIN
  GiveBackReadAhead;
  c := RoffFlex.Input(s);
  GrapInput.Unput(c);
  IF c = "(" THEN GrapInput.DoDef(p)  (* name(...) *)
  ELSE GrapInput.PbStr(p.val)  (* no argument list *)
  END
END Expand;

(* an integer token's value set, and the token *)
PROCEDURE Int(i, token: INTEGER): INTEGER;
BEGIN
  lval.i := i;
  RETURN token
END Int;

(* sh's command run, and the statements read again *)
PROCEDURE ShellEnd;
BEGIN
  GrapInput.ShellExec; RoffFlex.Begin(s, GrapLexTables.A)
END ShellEnd;

(* yylex: the next token, its value in lval *)
PROCEDURE Lex*(): INTEGER;
VAR rule, i: INTEGER; t: Str; c: CHAR; j: LONGINT; p: GrapSym.Obj;
BEGIN
  IF RoffFlex.Start(s) = GrapLexTables.Initial THEN
    RoffFlex.Begin(s, GrapLexTables.A)
  END;
  LOOP
    rule := RoffFlex.Next(s);
    CASE rule OF
    | 1, 2: (* blanks, an escaped newline *)
    | 3, 4: RETURN GrapTables.ST  (* newline, ";" *)
    | 5: RETURN Int(GrapTables.LINE, GrapTables.LINE)
    | 6: RETURN Int(GrapTables.ARROW, GrapTables.LINE)
    | 7: RETURN Int(GrapTables.CIRCLE, GrapTables.CIRCLE)
    | 8: RETURN GrapTables.FRAME
    | 9: RETURN GrapTables.TICKS
    | 10: RETURN GrapTables.GRID
    | 11: RETURN GrapTables.COORD
    (* functions *)
    | 12: RETURN GrapTables.LOG
    | 13: RETURN GrapTables.EXP
    | 14: RETURN GrapTables.SIN
    | 15: RETURN GrapTables.COS
    | 16: RETURN GrapTables.ATAN2
    | 17: RETURN GrapTables.SQRT
    | 18: RETURN GrapTables.RAND
    | 19: RETURN GrapTables.MAXTOK
    | 20: RETURN GrapTables.MINTOK
    | 21: RETURN GrapTables.INT
    | 22: RETURN GrapTables.PRINT
    | 23: RETURN GrapTables.SPRINTF
    | 24: lval.p := TextFrom(3); RETURN GrapTables.PIC  (* pic ... *)
    | 25: lval.p := TextFrom(5); RETURN GrapTables.GRAPH  (* graph ... *)
    | 26: RETURN GrapTables.FORTOK
    | 27: GrapFor.EndFor  (* "Endfor" and its newline *)
    | 28:
      lval.p := GrapInput.DelimStr("loop body");
      RoffFlex.Begin(s, GrapLexTables.A);
      RETURN GrapTables.DOSTR
    | 29: RETURN GrapTables.COPYTOK  (* copy, include *)
    | 30: RoffFlex.Begin(s, GrapLexTables.Thru); RETURN GrapTables.THRU
    | 31: (* blanks before thru's macro *)
    | 32: (* thru's macro, a name or a delimiter *)
      t := Text();
      lval.op := GrapInput.CopyThru(t^);
      RoffFlex.Begin(s, GrapLexTables.A);
      RETURN GrapTables.DEFNAME
    | 33: RETURN GrapTables.UNTILTOK
    | 34: RETURN GrapTables.IFTOK
    | 35:
      lval.p := GrapInput.DelimStr("then part");
      RoffFlex.Begin(s, GrapLexTables.A);
      RETURN GrapTables.THENTOK
    | 36:
      lval.p := GrapInput.DelimStr("else part");
      RoffFlex.Begin(s, GrapLexTables.A);
      RETURN GrapTables.ELSETOK
    | 37: RETURN GrapTables.NEXT
    | 38: RETURN Int(GrapTables.DRAW, GrapTables.DRAW)
    | 39: RETURN Int(GrapTables.NEWTOK, GrapTables.NEWTOK)
    | 40: RETURN Int(GrapTables.PLOT, GrapTables.PLOT)
    | 41: RETURN GrapTables.LABEL
    | 42: RETURN GrapTables.X
    | 43: RETURN GrapTables.Y
    (* sides *)
    | 44: RETURN Int(GrapSym.Top, GrapTables.SIDE)
    | 45: RETURN Int(GrapSym.Bot, GrapTables.SIDE)
    | 46: RETURN Int(GrapSym.Left, GrapTables.SIDE)
    | 47: RETURN Int(GrapSym.Right, GrapTables.SIDE)
    | 48: RETURN Int(GrapTables.UP, GrapTables.UP)
    | 49: RETURN Int(GrapTables.DOWN, GrapTables.DOWN)
    | 50: RETURN Int(GrapTables.ACROSS, GrapTables.ACROSS)
    | 51: RETURN Int(GrapTables.HEIGHT, GrapTables.HEIGHT)
    | 52: RETURN Int(GrapTables.WIDTH, GrapTables.WIDTH)
    | 53: RETURN Int(GrapTables.RADIUS, GrapTables.RADIUS)
    | 54: RETURN Int(GrapTables.INVIS, GrapTables.INVIS)
    | 55: RETURN Int(GrapTables.DOT, GrapTables.DOT)  (* dotted *)
    | 56: RETURN Int(GrapTables.DASH, GrapTables.DASH)  (* dashed *)
    | 57: RETURN Int(GrapTables.SOLID, GrapTables.SOLID)
    (* text's justification *)
    | 58: RETURN Int(GrapSym.LJust, GrapTables.JUST)
    | 59: RETURN Int(GrapSym.RJust, GrapTables.JUST)
    | 60: RETURN Int(GrapSym.Above, GrapTables.JUST)
    | 61: RETURN Int(GrapSym.Below, GrapTables.JUST)
    | 62: RETURN Int(GrapTables.SIZETOK, GrapTables.SIZETOK)
    | 63: RETURN Int(GrapTables.FROM, GrapTables.FROM)
    | 64: RETURN Int(GrapTables.TOTOK, GrapTables.TOTOK)
    | 65: RETURN Int(GrapTables.BYTOK, GrapTables.BYTOK)  (* by, step *)
    | 66: RETURN Int(GrapTables.AT, GrapTables.AT)
    | 67: RETURN Int(GrapTables.WITHTOK, GrapTables.WITHTOK)
    | 68: RETURN Int(GrapTables.INTOK, GrapTables.INTOK)
    | 69: RETURN Int(GrapTables.OUT, GrapTables.OUT)
    | 70: RETURN Int(GrapTables.OFF, GrapTables.OFF)
    | 71: (* sh and its delimiter, read with flex's input; "{" counted *)
      RoffFlex.Begin(s, GrapLexTables.Sh);
      delim := RoffFlex.Input(s);
      IF delim = "{" THEN shcnt := 1; delim := "}" END;
      GrapInput.ShellInit
    | 72: (* sh's name: a definition expanded *)
      t := Text();
      IF t[0] = delim THEN ShellEnd
      ELSE
        p := GrapSym.Lookup(t^, FALSE);
        IF (p # NIL) & (p.type = GrapTables.DEFNAME) THEN Expand(p)
        ELSE GrapInput.ShellText(t^)
        END
      END
    | 73: INC(shcnt); GrapInput.ShellText("{")
    | 74:
      IF delim # "}" THEN GrapInput.ShellText("}")
      ELSE
        DEC(shcnt);
        IF shcnt > 0 THEN GrapInput.ShellText("}") ELSE ShellEnd END
      END
    | 75: (* sh's other characters *)
      c := RoffFlex.Char(s, 0);
      IF c = delim THEN ShellEnd
      ELSE t := Text(); GrapInput.ShellText(t^)
      END
    | 76: RoffFlex.Begin(s, GrapLexTables.Def)  (* define *)
    | 77:
      t := Text(); GrapInput.Definition(t^);
      RoffFlex.Begin(s, GrapLexTables.A)
    | 78: (* a number, with an "i" after it, which atof stops at *)
      t := Text(); j := 0;
      lval.f := RoffReals.Strtod(t^, j);
      RETURN GrapTables.NUMBER
    | 79: (* a line beginning with "." *)
      IF (RoffFlex.Char(s, 1) = "G") & (RoffFlex.Char(s, 2) = "2") THEN
        lval.i := ORD("2");
        RETURN Eof
      END;
      lval.p := Text();
      RETURN GrapTables.PIC
    | 80: (* a name: a definition expanded, or a name or a variable *)
      t := Text();
      p := GrapSym.Lookup(t^, TRUE);
      IF p.type = GrapTables.DEFNAME THEN Expand(p)
      ELSE lval.op := p; RETURN p.type
      END
    (* operators *)
    | 81: RETURN GrapTables.EQ
    | 82: RETURN GrapTables.GE
    | 83: RETURN GrapTables.LE
    | 84: RETURN GrapTables.NE
    | 85: RETURN GrapTables.GT
    | 86: RETURN GrapTables.LT
    | 87: RETURN GrapTables.AND
    | 88: RETURN GrapTables.ORTOK
    | 89: RETURN GrapTables.NOT
    | 90: RoffFlex.Begin(s, GrapLexTables.Str); clen := 0  (* a string *)
    | 91: (* a comment *)
    | 92: (* any other character, a token of itself, a byte above 127
         too (pic's #2b) *)
      i := ORD(RoffFlex.Char(s, 0));
      RETURN Int(i, i)
    | 93: (* the string's closing quote *)
      RoffFlex.Begin(s, GrapLexTables.A);
      Put(0X); lval.p := RoffStrings.New(cbuf^);
      RETURN GrapTables.STRING
    | 94: (* a newline inside it *)
      GrapInput.Warning("newline in string");
      RoffFlex.Begin(s, GrapLexTables.A);
      RETURN GrapTables.ST
    | 95: Put("\"); Put('"')
    | 96: Put("\"); Put("\")
    | 97: Cadd(RoffFlex.Char(s, 0))
    | 98: (* what no rule takes, a newline in thru or anything but a
         name in def: an error (pic's #3b), where flex's ECHO copied it
         to the output *)
      IF RoffFlex.Start(s) = GrapLexTables.Def THEN
        GrapInput.Error("define needs a name")
      ELSE
        GrapInput.Error("thru needs a macro's name or a delimiter")
      END;
      RoffFlex.Begin(s, GrapLexTables.A)
    ELSE
      (* the end of the input, in any state: yyterminate *)
      RETURN 0
    END
  END
END Lex;

(* After a syntax error, what flex has read ahead forgotten, and the
   lexer's state made new, the graph being given up (#2b) *)
PROCEDURE Abandon*;
BEGIN
  RoffFlex.Restart(s); RoffFlex.Begin(s, GrapLexTables.Initial);
  clen := 0; delim := 0X; shcnt := 0
END Abandon;

(* the scanner, which lives as long as grap, as flex's does *)
PROCEDURE Init;
BEGIN
  NEW(s); RoffFlex.Init(s, GrapLexTables.Get());
  NEW(cbuf, CBufLen + 1); clen := 0; delim := 0X; shcnt := 0
END Init;

BEGIN
  Init
END GrapLex.

MODULE PicLex;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* PicLex: pic's lexer, picl.l's rules' actions over flex's tables for
   them (PicLexTables), driven by RoffFlex as flex's yylex drives them
   (PLAN.md, Phase 11: the user's #2b of 2026-12-13), reading pic's
   input (PicInput) a character at a time, as picl.l's YY_INPUT does.

   Ported from heirloom-doctools' pic/picl.l at 2e9b0c6, under its
   licence, the Lucent Public License 1.02 (LICENSE.d/LUCENT.LICENSE).
   Its header:

	Changes by Gunnar Ritter, Freiburg i. Br., Germany, October 2005.

	Derived from Plan 9 v4 /sys/src/cmd/pic/

	Copyright (C) 2003, Lucent Technologies Inc. and others.
	All Rights Reserved.

	Distributed under the terms of the Lucent Public License Version 1.02.

	Sccsid @(#)picl.l	1.9 (gritter) 8/6/06

   What the C does, which this keeps:
   - A NUL read ends the input, as its end does: flex then gives 0, the
     parser's end, at once and on every call after (the buffer's end
     is pending), and the pictures after it have no tokens.
   - A character no rule of A takes is its own token.
   - Characters flex read ahead of a match are kept in its buffer and
     scanned before anything pic pushes back after it (a character
     given back, a loop's body), and before the next picture's lines:
     the newline after ".PE" is the next picture's first token.
     delimstr reads pic's input itself, past what flex holds.
   - ".PE" ends the picture only in the input's own file: in a file
     copied it is dropped, as ".PS" is (with a warning in the input's
     own).
   - A string is kept to 499 bytes: at the 499th a warning, and the
     rest is read as pic, not as the string.

   What it fixes (decision 11): the C kept a string's \", \t and \\
   without counting them against its 500 bytes, and wrote past them;
   here they are counted as the string's other characters are.

   What it changes, by the user's choices of 2026-12-13 (PLAN.md,
   Phase 11.1, chunk 1):
   - #2b: a byte above 127 outside a string is a token of its own, as
     the others are, and the parser's syntax error, as in GNU pic; the
     C's signed char made it negative, the parser's end, and pic
     crashed on a line of one.
   - #3b: what no rule of thru or def takes (a newline after "thru", a
     define's name that isn't one) is an error, as in GNU pic; the C
     copied it to the output (flex's ECHO) and went on.
   - #4b: a definition is expanded before what flex read ahead of its
     name, as in GNU pic; the C read it after. *)

IMPORT RoffFlex, RoffReals, RoffStrings, RoffOut, PicLexTables, PicTables,
  PicSym, PicInput, PicFor;

CONST
  CBufLen = 500;  (* CBUFLEN: a string's bytes, its NUL included *)
  Nl = 0AX; Tab = 09X;
  Eof* = -1;  (* the token ".PE" gives *)

TYPE
  Str = RoffStrings.String;

  Scanner = POINTER TO ScannerDesc;
  ScannerDesc = RECORD (RoffFlex.ScannerDesc) END;

VAR
  lval*: PicSym.Value;  (* yylval *)
  peString*: Str;  (* PEstring: the ".PE" line that ended the picture *)
  s: Scanner;
  cbuf: ARRAY CBufLen OF CHAR;
  clen: INTEGER;
  delim: CHAR;  (* sh's closing delimiter *)
  ifsw: BOOLEAN;  (* an if read, its then not yet *)

(* YY_INPUT: a character of pic's input; a NUL ends it *)
PROCEDURE (sc: Scanner) Read*(VAR ch: CHAR): BOOLEAN;
BEGIN
  ch := PicInput.Input();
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

(* CADD: c added to the string; at its 499th byte a warning, and the
   string is done with *)
PROCEDURE Cadd(c: CHAR);
BEGIN
  cbuf[clen] := c; INC(clen);
  IF clen >= CBufLen - 1 THEN
    cbuf[clen] := 0X;
    PicInput.Warning("string too long");
    RoffFlex.Begin(s, PicLexTables.A)
  END
END Cadd;

(* What flex read ahead of the last match given back to pic's input,
   so a definition expanded is read before it: the C read the
   definition after it, so a name defined took its expansion from
   after the words read ahead with it ("upper" in "upper right", which
   flex reads on to see if "of" follows), the user's #4b of
   2026-12-13. Given back in reverse, they come off the ring of
   messages' context, and go on it again when they are read. *)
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
  WHILE n > 0 DO DEC(n); PicInput.Unput(ahead[n]) END
END GiveBackReadAhead;

(* a name that a definition may be: the definition expanded, with its
   arguments if a "(" follows; TRUE if it was; trace for -d's
   "pushing back" of a definition with no arguments *)
PROCEDURE Expand(name-: ARRAY OF CHAR; trace: BOOLEAN): BOOLEAN;
VAR p: PicSym.Symbol; c: CHAR;
BEGIN
  p := PicSym.Lookup(name);
  IF (p # NIL) & (p.type = PicTables.DEFNAME) THEN
    GiveBackReadAhead;
    c := RoffFlex.Input(s);
    PicInput.Unput(c);
    IF c = "(" THEN PicInput.DoDef(p)  (* name(...) *)
    ELSE
      PicInput.PbStr(p.val.p);
      IF trace & (PicInput.dbg > 0) THEN
        RoffOut.String("pushing back `"); RoffOut.String(p.val.p^);
        RoffOut.Char("'"); RoffOut.Ln
      END
    END;
    RETURN TRUE
  END;
  RETURN FALSE
END Expand;

(* an integer token's value set, and the token *)
PROCEDURE Int(i, token: INTEGER): INTEGER;
BEGIN
  lval.i := i;
  RETURN token
END Int;

(* yylex: the next token, its value in lval *)
PROCEDURE Lex*(): INTEGER;
VAR rule, i: INTEGER; t: Str; c: CHAR; j: LONGINT;
BEGIN
  (* the "witchcraft" at yylex's start: a "}" or "]" read is given as
     ST first, then as itself on the next call *)
  CASE RoffFlex.Start(s) OF
  | PicLexTables.Initial: RoffFlex.Begin(s, PicLexTables.A)
  | PicLexTables.Xsc: RoffFlex.Begin(s, PicLexTables.A); RETURN ORD("}")
  | PicLexTables.Br: RoffFlex.Begin(s, PicLexTables.A); RETURN ORD("]")
  ELSE
  END;
  LOOP
    rule := RoffFlex.Next(s);
    CASE rule OF
    | 1, 2: (* blanks, an escaped newline *)
    | 3, 4: RETURN PicTables.ST  (* newline, ";" *)
    | 5: RoffFlex.Begin(s, PicLexTables.Xsc); RETURN PicTables.ST
    | 6: RoffFlex.Begin(s, PicLexTables.Br); RETURN PicTables.ST
    | 7: RETURN Int(ORD("{"), ORD("{"))  (* "{", blanks, a comment, newlines *)
    | 8: (* .PS *)
      IF PicInput.cur = 0 THEN PicInput.Warning(".PS found inside .PS/.PE") END
    | 9: (* .PE *)
      IF PicInput.cur = 0 THEN
        peString := Text(); lval.p := peString;
        RETURN Eof
      END
    | 10: lval.p := Text(); RETURN PicTables.TROFF
    | 11: RETURN Int(PicTables.PRINT, PicTables.PRINT)
    | 12: RETURN Int(PicTables.BOX, PicTables.BOX)
    | 13: RETURN Int(PicTables.CIRCLE, PicTables.CIRCLE)
    | 14: RETURN Int(PicTables.ARC, PicTables.ARC)
    | 15: RETURN Int(PicTables.ELLIPSE, PicTables.ELLIPSE)
    | 16: RETURN Int(PicTables.ARROW, PicTables.ARROW)
    | 17: RETURN Int(PicTables.SPLINE, PicTables.SPLINE)
    | 18: RETURN Int(PicTables.LINE, PicTables.LINE)
    | 19: RETURN Int(PicTables.MOVE, PicTables.MOVE)
    | 20: RETURN Int(PicTables.BLOCK, PicTables.BLOCK)  (* "[]" *)
    | 21: RETURN PicTables.RESET
    | 22: RETURN PicTables.SPRINTF
    | 23: RETURN PicTables.SAME
    | 24: RETURN PicTables.BETWEEN
    | 25: RETURN PicTables.AND
    | 26 .. 28: (* of, the, way *)
    (* the corners, ".e" and so on *)
    | 29, 30: RETURN Int(PicTables.EAST, PicTables.CORNER)
    | 31, 32: RETURN Int(PicTables.WEST, PicTables.CORNER)
    | 33, 34: RETURN Int(PicTables.NORTH, PicTables.CORNER)
    | 35, 36: RETURN Int(PicTables.SOUTH, PicTables.CORNER)
    | 37: RETURN Int(PicSym.Center, PicTables.CORNER)
    | 38: RETURN Int(PicTables.START, PicTables.CORNER)
    | 39: RETURN Int(PicTables.ENDTOK, PicTables.CORNER)
    | 40: RETURN Int(PicTables.NE, PicTables.CORNER)
    | 41: RETURN Int(PicTables.SE, PicTables.CORNER)
    | 42: RETURN Int(PicTables.NW, PicTables.CORNER)
    | 43: RETURN Int(PicTables.SW, PicTables.CORNER)
    (* "top of" and so on *)
    | 44, 45: RETURN Int(PicTables.NORTH, PicTables.CORNER)
    | 46, 47: RETURN Int(PicTables.SOUTH, PicTables.CORNER)
    | 48, 49: RETURN Int(PicTables.WEST, PicTables.CORNER)
    | 50, 51: RETURN Int(PicTables.EAST, PicTables.CORNER)
    | 52: RETURN Int(PicSym.Center, PicTables.CORNER)
    | 53: RETURN Int(PicTables.START, PicTables.CORNER)
    | 54: RETURN Int(PicTables.ENDTOK, PicTables.CORNER)
    | 55: RETURN Int(PicTables.NE, PicTables.CORNER)
    | 56: RETURN Int(PicTables.SE, PicTables.CORNER)
    | 57: RETURN Int(PicTables.NW, PicTables.CORNER)
    | 58: RETURN Int(PicTables.SW, PicTables.CORNER)
    (* attributes and directions *)
    | 59: RETURN Int(PicTables.HEIGHT, PicTables.ATTR)
    | 60: RETURN Int(PicTables.WIDTH, PicTables.ATTR)
    | 61: RETURN Int(PicTables.RADIUS, PicTables.ATTR)
    | 62: RETURN Int(PicTables.DIAMETER, PicTables.ATTR)
    | 63: RETURN Int(PicTables.SIZE, PicTables.ATTR)
    | 64: RETURN Int(PicTables.LEFT, PicTables.DIR)
    | 65: RETURN Int(PicTables.RIGHT, PicTables.DIR)
    | 66: RETURN Int(PicTables.UP, PicTables.DIR)
    | 67: RETURN Int(PicTables.DOWN, PicTables.DIR)
    | 68, 69: RETURN Int(PicTables.CW, PicTables.ATTR)
    | 70: RETURN Int(PicTables.CCW, PicTables.ATTR)
    | 71, 72: RETURN Int(PicSym.Invis, PicTables.ATTR)  (* invis, noedge *)
    | 73: RETURN Int(PicTables.FILL, PicTables.FILL)
    | 74: (* solid *)
    | 75: RETURN Int(PicTables.DOT, PicTables.DOT)
    | 76: RETURN Int(PicTables.DASH, PicTables.DASH)
    | 77: RETURN Int(PicTables.CHOP, PicTables.CHOP)
    (* text attributes *)
    | 78: RETURN Int(PicSym.Spread, PicTables.TEXTATTR)
    | 79: RETURN Int(PicSym.LJust, PicTables.TEXTATTR)
    | 80: RETURN Int(PicSym.RJust, PicTables.TEXTATTR)
    | 81: RETURN Int(PicSym.Above, PicTables.TEXTATTR)
    | 82: RETURN Int(PicSym.Below, PicTables.TEXTATTR)
    | 83: RETURN Int(PicSym.Center, PicTables.TEXTATTR)
    (* arrowheads *)
    | 84: RETURN Int(PicSym.Head1, PicTables.HEAD)
    | 85: RETURN Int(PicSym.Head2, PicTables.HEAD)
    | 86: RETURN Int(PicSym.Head12, PicTables.HEAD)
    (* .x, .y, .ht, .wid, .rad *)
    | 87: RETURN Int(PicTables.DOTX, PicTables.DOTX)
    | 88: RETURN Int(PicTables.DOTY, PicTables.DOTY)
    | 89: RETURN Int(PicTables.DOTHT, PicTables.DOTHT)
    | 90: RETURN Int(PicTables.DOTWID, PicTables.DOTWID)
    | 91: RETURN Int(PicTables.DOTRAD, PicTables.DOTRAD)
    | 92: RETURN Int(PicTables.FROM, PicTables.FROM)
    | 93: RETURN Int(PicTables.TOTOK, PicTables.TOTOK)
    | 94: RETURN Int(PicTables.AT, PicTables.AT)
    | 95: RETURN Int(PicTables.BYTOK, PicTables.BYTOK)
    | 96: RETURN Int(PicTables.WITHTOK, PicTables.WITHTOK)
    | 97: RETURN Int(PicTables.LAST, PicTables.LAST)
    (* functions *)
    | 98: RETURN PicTables.LOG
    | 99: RETURN PicTables.EXP
    | 100: RETURN PicTables.SIN
    | 101: RETURN PicTables.COS
    | 102: RETURN PicTables.ATAN2
    | 103: RETURN PicTables.SQRT
    | 104: RETURN PicTables.RAND
    | 105: RETURN PicTables.MAX
    | 106: RETURN PicTables.MIN
    | 107: RETURN PicTables.INT
    (* operators *)
    | 108: RETURN PicTables.EQ
    | 109: RETURN PicTables.GE
    | 110: RETURN PicTables.LE
    | 111: RETURN PicTables.NEQ
    | 112: RETURN PicTables.GT
    | 113: RETURN PicTables.LT
    | 114: RETURN PicTables.ANDAND
    | 115: RETURN PicTables.OROR
    | 116: RETURN PicTables.NOT
    | 117: RETURN Int(PicTables.HERE, PicTables.HERE)
    | 118: RETURN PicTables.FORTOK
    | 119: PicFor.EndFor  (* "Endfor" and its newline *)
    | 120: lval.p := PicInput.DelimStr("loop body"); RETURN PicTables.DOSTR
    | 121: RETURN PicTables.COPY  (* copy, include *)
    | 122: RoffFlex.Begin(s, PicLexTables.Thru); RETURN PicTables.THRU
    | 123: (* thru's macro, a name or a delimiter *)
      t := Text();
      lval.st := PicInput.CopyThru(t^);
      RoffFlex.Begin(s, PicLexTables.A);
      RETURN PicTables.DEFNAME
    | 124: RETURN PicTables.UNTILTOK
    | 125: ifsw := TRUE; RETURN PicTables.IFTOK
    | 126: (* then: an attribute outside an if *)
      IF ~ifsw THEN RETURN Int(PicTables.THENTOK, PicTables.ATTR) END;
      lval.p := PicInput.DelimStr("then part"); ifsw := FALSE;
      RETURN PicTables.THENSTR
    | 127: lval.p := PicInput.DelimStr("else part"); RETURN PicTables.ELSESTR
    | 128: (* sh and its delimiter, read with flex's input; no nested {} *)
      RoffFlex.Begin(s, PicLexTables.Sh);
      delim := RoffFlex.Input(s);
      IF delim = "{" THEN delim := "}" END;
      PicInput.ShellInit
    | 129: (* sh's name: a definition expanded *)
      t := Text();
      IF t[0] = delim THEN
        PicInput.ShellExec; RoffFlex.Begin(s, PicLexTables.A)
      ELSIF ~Expand(t^, FALSE) THEN PicInput.ShellText(t^)
      END
    | 130: (* sh's other characters *)
      c := RoffFlex.Char(s, 0);
      IF c = delim THEN
        PicInput.ShellExec; RoffFlex.Begin(s, PicLexTables.A)
      ELSE
        t := Text(); PicInput.ShellText(t^)
      END
    | 131: RoffFlex.Begin(s, PicLexTables.Def)  (* define *)
    | 132: t := Text(); PicInput.Definition(t^); RoffFlex.Begin(s, PicLexTables.A)
    | 133: t := Text(); PicInput.Undefine(t^)
    | 134: RETURN Int(1, PicTables.NTH)  (* first *)
    | 135: t := Text(); RETURN Int(RoffStrings.Atoi(t^, 0), PicTables.NTH)
    | 136: (* a number, with an "i" after it, which atof stops at *)
      t := Text(); j := 0;
      lval.f := RoffReals.Strtod(t^, j);
      RETURN PicTables.NUMBER
    | 137: (* a name: a definition expanded, or a variable or a place *)
      t := Text();
      IF ~Expand(t^, TRUE) THEN
        lval.p := t;
        IF (t[0] >= "a") & (t[0] <= "z") THEN RETURN PicTables.VARNAME
        ELSE RETURN PicTables.PLACENAME
        END
      END
    | 138: RoffFlex.Begin(s, PicLexTables.Str); clen := 0  (* a string *)
    | 139: (* its closing quote *)
      cbuf[clen] := 0X; lval.p := RoffStrings.New(cbuf);
      RoffFlex.Begin(s, PicLexTables.A);
      RETURN PicTables.TEXT
    | 140: (* a newline inside it *)
      cbuf[clen] := 0X;
      t := RoffStrings.Concat3('missing quote in string "', cbuf, '"');
      PicInput.Warning(t^);
      RoffFlex.Begin(s, PicLexTables.A);
      RETURN PicTables.ST
    | 141: Cadd('"')
    | 142: Cadd(Tab)
    | 143: Cadd("\")
    | 144: Cadd(RoffFlex.Char(s, 0))
    | 145: (* a comment *)
    | 146: (* any other character, a token of itself, a byte above 127
         too (the user's #2b of 2026-12-13: the C's char was signed, and
         its negative token the parser's end) *)
      i := ORD(RoffFlex.Char(s, 0));
      RETURN Int(i, i)
    | 147: (* what no rule takes, a newline in thru or anything but a
         name in def: an error (the user's #3b of 2026-12-13), where
         flex's ECHO copied it to the output *)
      IF RoffFlex.Start(s) = PicLexTables.Def THEN
        PicInput.Error("define needs a name")
      ELSE
        PicInput.Error("thru needs a macro's name or a delimiter")
      END;
      RoffFlex.Begin(s, PicLexTables.A)
    ELSE
      (* the end of the input, in any state: yyterminate *)
      RETURN 0
    END
  END
END Lex;

(* After a syntax error, what flex has read ahead forgotten, and the
   lexer's state made new, the picture being given up (the user's #1b
   of 2026-12-13) *)
PROCEDURE Abandon*;
BEGIN
  RoffFlex.Restart(s); RoffFlex.Begin(s, PicLexTables.Initial);
  ifsw := FALSE; clen := 0; delim := 0X
END Abandon;

(* the scanner, which lives as long as pic, as flex's does *)
PROCEDURE Init;
BEGIN
  NEW(s); RoffFlex.Init(s, PicLexTables.Get());
  ifsw := FALSE; clen := 0; delim := 0X; peString := NIL
END Init;

BEGIN
  Init
END PicLex.

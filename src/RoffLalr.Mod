MODULE RoffLalr;
(* RoffLalr: a table-driven LALR(1) parser, the one bison writes as
   yyparse in its yacc.c skeleton (3.8.2), driving the tables bison makes
   of a grammar (PLAN.md, "Design": the user's #1b of 2026-12-13, for
   eqn). Its tables come from a module a tool generates from bison's
   output (EqnTables, by tools/mkeqntables), and it does what yyparse
   does in the same order, so a grammar's conflicts are settled as
   bison settled them, a state with one reduction reduces without
   reading a token (which decides when the lexer's side effects, and the
   output of the actions, happen), and errors are recovered from as
   bison recovers: pop states until one shifts `error`, shift it, and
   discard tokens until three are shifted. Bison's licence lets the
   parsers it writes, skeleton included, be used under any terms; this
   one is poroff's own. New code, with no C original: BSD 3-Clause
   (LICENSE).

   The semantic values are the client's: a Parser extends Parser and
   keeps an array of its values, MaxDepth long, indexed as the states
   are here. Shift(sp) asks it to put the value of the token Lex last
   returned at sp; Reduce(rule, sp, len) to run the rule's action over
   the values sp .. sp+len-1 and leave the result at sp, as yyparse
   sets yyval to $1 (if the rule has one), runs the action, and pushes
   yyval where $1 was.

   Halts (AGENTS.md, "Halt codes"): 107, a Parser method the client
   doesn't define. *)

CONST
  MaxDepth* = 10000;  (* yyparse's YYMAXDEPTH: states on the stack *)

  (* Parse's results, yyparse's *)
  Accepted* = 0;
  Aborted* = 1;  (* an error with no recovery *)
  Exhausted* = 2;  (* "memory exhausted": the stack is full *)

  (* token codes, bison's *)
  Empty = -2;  (* no token read *)
  Eof = 0;  (* a lexer's code at or below it ends the input *)
  ErrorCode = 256;  (* the lexer's own error (YYerror) *)
  UndefCode = 257;  (* YYUNDEF *)

  (* symbol numbers, bison's *)
  EofSym = 0;
  ErrorSym = 1;
  UndefSym = 2;

  Unbound = 107;

  (* the parts of yyparse, its labels *)
  SetState = 0; Backup = 1; Default = 2; Reduce = 3; ErrLab = 4;
  ErrLab1 = 5;

TYPE
  Table* = POINTER TO ARRAY OF INTEGER;

  (* bison's tables, named as in its output without the yy *)
  Tables* = POINTER TO TablesDesc;
  TablesDesc* = RECORD
    final*: INTEGER;  (* the accepting state *)
    last*: INTEGER;  (* the last index of table and check *)
    ntokens*: INTEGER;  (* symbols below it are tokens *)
    maxutok*: INTEGER;  (* the largest token code translate maps *)
    pactNinf*: INTEGER;  (* in pact, "reduce by default" *)
    tableNinf*: INTEGER;  (* in table, "error" *)
    translate*: Table;  (* token code to symbol *)
    pact*: Table;  (* state to its shifts' base in table *)
    defact*: Table;  (* state to its default rule, or 0 *)
    pgoto*: Table;  (* nonterminal to its gotos' base in table *)
    defgoto*: Table;  (* nonterminal to its default goto *)
    table*: Table;
    check*: Table;
    r1*: Table;  (* rule to its left side's symbol *)
    r2*: Table  (* rule to its right side's length *)
  END;

  Parser* = POINTER TO ParserDesc;
  ParserDesc* = RECORD END;

VAR
  stack: ARRAY MaxDepth OF INTEGER;  (* the states *)

(* Lex: the next token's code (yylex), its value kept for Shift *)
PROCEDURE (p: Parser) Lex*(): INTEGER;
BEGIN HALT(Unbound); RETURN Eof
END Lex;

(* Shift: put the last token's value at sp of the values *)
PROCEDURE (p: Parser) Shift*(sp: INTEGER);
BEGIN HALT(Unbound)
END Shift;

(* Reduce: run rule's action on the values sp .. sp+len-1, its result
   left at sp. The rule is numbered as in bison's report (EqnTables'
   comment), one less than in its tables. *)
PROCEDURE (p: Parser) Reduce*(rule, sp, len: INTEGER);
BEGIN HALT(Unbound)
END Reduce;

(* Error: yyerror, with bison's message *)
PROCEDURE (p: Parser) Error*(msg: ARRAY OF CHAR);
BEGIN HALT(Unbound)
END Error;

(* translate: YYTRANSLATE, the symbol of a token code *)
PROCEDURE translate(t: Tables; code: INTEGER): INTEGER;
BEGIN
  IF (code >= 0) & (code <= t.maxutok) THEN RETURN t.translate[code]
  ELSE RETURN UndefSym
  END
END translate;

(* Parse: parse with t as yyparse does, from state 0 until the input is
   accepted or the parse given up *)
PROCEDURE Parse*(p: Parser; t: Tables): INTEGER;
VAR
  sp: INTEGER;  (* the top of the stack *)
  state: INTEGER;
  part: INTEGER;  (* the part of yyparse to run next *)
  char: INTEGER;  (* the lookahead's code, or Empty *)
  token: INTEGER;  (* the lookahead's symbol *)
  n, rule, len, lhs, i: INTEGER;
  errstatus: INTEGER;  (* tokens yet to shift before errors are told *)
  result: INTEGER;  (* -1 while parsing *)
BEGIN
  sp := 0; state := 0; char := Empty; errstatus := 0; result := -1;
  part := SetState;
  WHILE result < 0 DO
    CASE part OF
    | SetState:
      stack[sp] := state;
      (* yyparse grows its stack when its top is the last place, and
         can't past MaxDepth *)
      IF sp >= MaxDepth - 1 THEN
        p.Error("memory exhausted"); result := Exhausted
      ELSIF state = t.final THEN result := Accepted
      ELSE part := Backup
      END
    | Backup:
      n := t.pact[state];
      IF n = t.pactNinf THEN part := Default
      ELSE
        IF char = Empty THEN char := p.Lex() END;
        IF char <= Eof THEN char := Eof; token := EofSym
        ELSIF char = ErrorCode THEN
          char := UndefCode; token := ErrorSym
        ELSE token := translate(t, char)
        END;
        IF token = ErrorSym THEN part := ErrLab1
        ELSE
          n := n + token;
          IF (n < 0) OR (n > t.last) OR (t.check[n] # token) THEN
            part := Default
          ELSE
            n := t.table[n];
            IF n <= 0 THEN
              IF n = t.tableNinf THEN part := ErrLab
              ELSE rule := -n; part := Reduce
              END
            ELSE
              IF errstatus > 0 THEN DEC(errstatus) END;
              INC(sp); p.Shift(sp);
              state := n; char := Empty; part := SetState
            END
          END
        END
      END
    | Default:
      rule := t.defact[state];
      IF rule = 0 THEN part := ErrLab ELSE part := Reduce END
    | Reduce:
      len := t.r2[rule];
      sp := sp - len + 1;
      p.Reduce(rule - 1, sp, len);
      lhs := t.r1[rule] - t.ntokens;
      i := t.pgoto[lhs] + stack[sp - 1];
      IF (i >= 0) & (i <= t.last) & (t.check[i] = stack[sp - 1]) THEN
        state := t.table[i]
      ELSE state := t.defgoto[lhs]
      END;
      part := SetState
    | ErrLab:
      IF errstatus = 0 THEN p.Error("syntax error") END;
      part := ErrLab1;
      (* a token that failed again just after an error is discarded;
         the end of the input ends the parse *)
      IF (errstatus = 3) & (char # Empty) THEN
        IF char = Eof THEN result := Aborted ELSE char := Empty END
      END
    | ErrLab1:
      errstatus := 3;
      LOOP
        n := t.pact[state];
        IF n # t.pactNinf THEN
          n := n + ErrorSym;
          IF (n >= 0) & (n <= t.last) & (t.check[n] = ErrorSym) &
             (t.table[n] > 0) THEN
            EXIT
          END
        END;
        IF sp = 0 THEN result := Aborted; EXIT END;
        DEC(sp); state := stack[sp]
      END;
      IF result < 0 THEN
        INC(sp); p.Shift(sp); state := t.table[n]; part := SetState
      END
    END
  END;
  RETURN result
END Parse;

END RoffLalr.

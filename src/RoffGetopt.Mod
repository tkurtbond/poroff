MODULE RoffGetopt;
(* RoffGetopt: the command line's options, as glibc's getopt gives them
   to the C tools that call it (dpost), on the reference's system.

   getopt permutes: options are taken wherever they are, and the other
   arguments, the operands, are kept in their order for after them.
   "-" alone is an operand; "--" ends the options, and every argument
   after it is an operand. An option letter followed by ":" in the
   option string takes an argument: the rest of its word if there is
   any, else the next word, whatever it is.

   A letter not in the option string, or one whose argument isn't
   there, is given as "?", after getopt's message, named by argv[0] as
   it was given: "dpost: invalid option -- 'z'" or "dpost: option
   requires an argument -- 'o'". POSIXLY_CORRECT, which makes glibc stop
   at the first operand, is not looked at.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffArgs, RoffDiag, S := RoffStrings;

TYPE
  Strings = POINTER TO ARRAY OF S.String;

  Parser* = POINTER TO ParserDesc;
  ParserDesc* = RECORD
    opts: S.String;
    i: INTEGER;  (* the argument being read *)
    j: LONGINT;  (* the next letter in it, or 0 between arguments *)
    word: S.String;  (* argument i *)
    operands: Strings;
    count-: INTEGER  (* the operands, operands[0 .. count-1] *)
  END;

(* A Parser of the command line's options, by the option string opts,
   getopt's optstring *)
PROCEDURE New*(opts-: ARRAY OF CHAR): Parser;
  VAR p: Parser;
BEGIN
  NEW(p); p.opts := S.New(opts); p.i := 1; p.j := 0; p.word := NIL;
  NEW(p.operands, 8); p.count := 0;
  RETURN p
END New;

PROCEDURE AddOperand(p: Parser; a: S.String);
  VAR b: Strings; k: INTEGER;
BEGIN
  IF p.count = LEN(p.operands^) THEN
    NEW(b, 2 * LEN(p.operands^));
    FOR k := 0 TO p.count - 1 DO b[k] := p.operands[k] END;
    p.operands := b
  END;
  p.operands[p.count] := a; INC(p.count)
END AddOperand;

(* getopt's message for letter ch *)
PROCEDURE Message(what-: ARRAY OF CHAR; ch: CHAR);
  VAR name: S.String;
BEGIN
  name := RoffDiag.name;
  IF name[0] = 0X THEN name := RoffArgs.Get(0) END;
  RoffDiag.Start; RoffDiag.String(name^); RoffDiag.String(": ");
  RoffDiag.String(what); RoffDiag.String(" -- '"); RoffDiag.Char(ch);
  RoffDiag.String("'"); RoffDiag.Ln; RoffDiag.End
END Message;

(* The next option in ch, its argument, if it takes one, in arg; "?"
   for a bad one. FALSE when there are no more, and then the operands
   are all there. *)
PROCEDURE Next*(p: Parser; VAR ch: CHAR; VAR arg: S.String): BOOLEAN;
  VAR k: LONGINT; a: S.String;
BEGIN
  arg := NIL;
  WHILE p.j = 0 DO
    IF p.i >= RoffArgs.count THEN RETURN FALSE END;
    a := RoffArgs.Get(p.i); INC(p.i);
    IF (a[0] = "-") & (a[1] = "-") & (a[2] = 0X) THEN
      WHILE p.i < RoffArgs.count DO
        AddOperand(p, RoffArgs.Get(p.i)); INC(p.i)
      END
    ELSIF (a[0] # "-") OR (a[1] = 0X) THEN
      AddOperand(p, a)
    ELSE
      p.word := a; p.j := 1
    END
  END;
  ch := p.word[p.j]; INC(p.j);
  k := 0;
  WHILE (p.opts[k] # 0X) & ((p.opts[k] # ch) OR (ch = ":")) DO INC(k) END;
  IF p.opts[k] = 0X THEN
    Message("invalid option", ch); ch := "?"
  ELSIF p.opts[k + 1] = ":" THEN
    IF p.word[p.j] # 0X THEN
      arg := S.Sub(p.word^, p.j, S.Length(p.word^) - p.j)
    ELSIF p.i < RoffArgs.count THEN
      arg := RoffArgs.Get(p.i); INC(p.i)
    ELSE
      Message("option requires an argument", ch); ch := "?"
    END;
    p.j := 0
  END;
  IF (p.j # 0) & (p.word[p.j] = 0X) THEN p.j := 0 END;
  RETURN TRUE
END Next;

(* Operand i, 0 the first *)
PROCEDURE Operand*(p: Parser; i: INTEGER): S.String;
BEGIN
  RETURN p.operands[i]
END Operand;

END RoffGetopt.

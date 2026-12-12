MODULE RoffDiag;
(* RoffDiag: the tools' messages on standard error, and their exits.

   Each tool writes its own formats (troff's "troff: <file>:<line>:
   ...", tbl's "tbl: ... (<file>:<line>)", dpost's "dpost:..."), so this
   gives only the pieces: a message is begun, built from strings and
   numbers, and ended, and the whole of it goes to file descriptor 2 in
   one write. The C often writes one message in several fprintfs to the
   unbuffered stderr (troff's errprint, n1.c, makes three or four); the
   bytes are the same, but one write keeps the messages of tools in one
   pipeline from interleaving inside a line. The C tools' exit statuses
   differ too, so status is the tool's to set.

   Halts (AGENTS.md, "Halt codes"): 100, a message begun inside
   another; 101, a message ended that was never begun, or an exit with
   one unfinished.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Platform, UnixFiles, UnixErrors, RoffOut, RoffStrings;

CONST
  StdErr = 2;
  NestedMessage = 100;
  NoMessage = 101;

TYPE
  Buffer = POINTER TO ARRAY OF CHAR;

VAR
  name-: RoffStrings.String;  (* the tool's name, for Begin *)
  status*: INTEGER;  (* what Exit is given by a tool that ends normally *)
  open: BOOLEAN;
  msg: Buffer;
  len: LONGINT;
  (* RoffInput's CloseAll, if a tool reads through it; a hook, as
     RoffInput sends its messages through this module *)
  closeInputs*: PROCEDURE;
  (* called once standard output is written out, before the tool
     exits: troff's .pi closes its pipe and waits for its program *)
  closeOutput*: PROCEDURE;

(* Sets the name messages begin with, such as the C's progname *)
PROCEDURE SetName*(s-: ARRAY OF CHAR);
BEGIN
  name := RoffStrings.New(s)
END SetName;

(* Begins a message with nothing before it *)
PROCEDURE Start*;
BEGIN
  ASSERT(~open, NestedMessage);
  open := TRUE; len := 0
END Start;

PROCEDURE Char*(ch: CHAR);
  VAR b: Buffer; i: LONGINT;
BEGIN
  ASSERT(open, NoMessage);
  IF len = LEN(msg^) THEN
    NEW(b, 2 * LEN(msg^));
    FOR i := 0 TO len - 1 DO b[i] := msg[i] END;
    msg := b
  END;
  msg[len] := ch; INC(len)
END Char;

(* s, up to its first 0X *)
PROCEDURE String*(s-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO Char(s[i]); INC(i) END
END String;

(* Begins a message with the tool's name and ": " *)
PROCEDURE Begin*;
BEGIN
  Start; String(name^); String(": ")
END Begin;

(* n in decimal, as %d *)
PROCEDURE Int*(n: HUGEINT);
  VAR d: ARRAY 24 OF CHAR; i: INTEGER; q, r: HUGEINT;
BEGIN
  (* as RoffOut.Int: the digits of -|n|, rounded toward 0 *)
  IF n < 0 THEN Char("-") ELSE n := -n END;
  i := 0;
  REPEAT
    q := n DIV 10; r := n - q * 10;
    IF r # 0 THEN INC(q); r := 10 - r END;
    d[i] := CHR(ORD("0") + SHORT(SHORT(r))); INC(i);
    n := q
  UNTIL n = 0;
  WHILE i > 0 DO DEC(i); Char(d[i]) END
END Int;

(* n as an unsigned number in base 8 or 16 (%o, %x), with at least
   width digits, 0s before *)
PROCEDURE Unsigned(n: HUGEINT; base, width: INTEGER);
  VAR d: ARRAY 24 OF INTEGER; i: INTEGER; top: BOOLEAN;
BEGIN
  (* A negative n is taken as unsigned 64 bits, as %lo and %lx take it:
     its top bit, 2^63, is cleared here and its digit put back below.
     2^63 is 1 and 21 0s in octal, 8 and 15 0s in hex. *)
  top := n < 0;
  IF top THEN n := n - MIN(HUGEINT) END;
  i := 0;
  REPEAT
    d[i] := SHORT(SHORT(n MOD base)); INC(i); n := n DIV base
  UNTIL n = 0;
  IF top THEN
    WHILE i < 22 DO d[i] := 0; INC(i) END;
    IF base = 8 THEN d[21] := 1; i := 22 ELSE INC(d[15], 8); i := 16 END
  END;
  WHILE width > i DO Char("0"); DEC(width) END;
  WHILE i > 0 DO
    DEC(i);
    IF d[i] < 10 THEN Char(CHR(ORD("0") + d[i]))
    ELSE Char(CHR(ORD("a") + d[i] - 10))
    END
  END
END Unsigned;

PROCEDURE Octal*(n: HUGEINT; width: INTEGER);
BEGIN
  Unsigned(n, 8, width)
END Octal;

PROCEDURE Hex*(n: HUGEINT; width: INTEGER);
BEGIN
  Unsigned(n, 16, width)
END Hex;

PROCEDURE Ln*;
BEGIN
  Char(0AX)
END Ln;

(* Writes the message out, in one write if the system takes it *)
PROCEDURE End*;
  VAR pos, n: LONGINT; err: UnixErrors.Error;
BEGIN
  ASSERT(open, NoMessage);
  pos := 0;
  WHILE (pos < len) & UnixFiles.Write(StdErr, msg^, pos, len - pos, n, err)
      & (n > 0) DO
    INC(pos, n)
  END;
  open := FALSE; len := 0
END End;

(* Writes out standard output, closes the inputs still open, and ends
   the tool with code *)
PROCEDURE Exit*(code: INTEGER);
BEGIN
  ASSERT(~open, NoMessage);
  RoffOut.Flush;
  IF closeOutput # NIL THEN closeOutput END;
  IF closeInputs # NIL THEN closeInputs END;
  Platform.Exit(code)
END Exit;

BEGIN
  closeInputs := NIL; closeOutput := NIL;
  name := RoffStrings.New("");
  status := 0; open := FALSE; len := 0;
  NEW(msg, 256)
END RoffDiag.

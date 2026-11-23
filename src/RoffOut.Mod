MODULE RoffOut;
(* RoffOut: the tools' standard output, buffered. The runtime's Out
   writes each call straight to the system, and troff writes its output
   a character at a time, so the tools write through this buffer
   instead, as the C's stdio does. Like stdio's, a failed write is not
   reported here: the C tools never check fwrite or putchar either.

   RoffDiag flushes it before a tool exits, as exit flushes stdio.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT UnixFiles, UnixErrors;

CONST
  BufSize = 8192;
  StdOut = 1;

VAR
  buf: ARRAY BufSize OF CHAR;
  len: LONGINT;

(* Writes out what is in the buffer *)
PROCEDURE Flush*;
  VAR pos, n: LONGINT; err: UnixErrors.Error;
BEGIN
  pos := 0;
  (* a write may take less than it was given (a pipe); one that fails
     loses the rest, as stdio's does *)
  WHILE (pos < len) & UnixFiles.Write(StdOut, buf, pos, len - pos, n, err)
      & (n > 0) DO
    INC(pos, n)
  END;
  len := 0
END Flush;

PROCEDURE Char*(ch: CHAR);
BEGIN
  IF len = BufSize THEN Flush END;
  buf[len] := ch; INC(len)
END Char;

(* s[0 .. n-1], 0Xs and all: a byte string, not a C string *)
PROCEDURE Bytes*(s-: ARRAY OF CHAR; n: LONGINT);
  VAR i: LONGINT;
BEGIN
  ASSERT((n >= 0) & (n <= LEN(s)));
  FOR i := 0 TO n - 1 DO
    IF len = BufSize THEN Flush END;
    buf[len] := s[i]; INC(len)
  END
END Bytes;

(* s, up to its first 0X *)
PROCEDURE String*(s-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    IF len = BufSize THEN Flush END;
    buf[len] := s[i]; INC(len); INC(i)
  END
END String;

(* n in decimal, as printf's %d and %ld write it *)
PROCEDURE Int*(n: HUGEINT);
  VAR d: ARRAY 24 OF CHAR; i: INTEGER; q, r: HUGEINT;
BEGIN
  (* the digits are taken from -|n|, which MIN(HUGEINT) has too *)
  IF n < 0 THEN Char("-") ELSE n := -n END;
  i := 0;
  REPEAT
    (* DIV rounds down; the digit wanted is that of rounding toward 0 *)
    q := n DIV 10; r := n - q * 10;
    IF r # 0 THEN INC(q); r := 10 - r END;
    d[i] := CHR(ORD("0") + SHORT(SHORT(r))); INC(i);
    n := q
  UNTIL n = 0;
  WHILE i > 0 DO DEC(i); Char(d[i]) END
END Int;

PROCEDURE Ln*;
BEGIN
  Char(0AX)
END Ln;

BEGIN
  len := 0
END RoffOut.

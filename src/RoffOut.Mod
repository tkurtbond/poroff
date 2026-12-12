MODULE RoffOut;
(* RoffOut: the tools' standard output, buffered. The runtime's Out
   writes each call straight to the system, and troff writes its output
   a character at a time, so the tools write through this buffer
   instead, as the C's stdio does. Like stdio's, a failed write is not
   reported here: the C tools never check fwrite or putchar either.

   RoffDiag flushes it before a tool exits, as exit flushes stdio.
   It goes to standard output unless SetOutput sends it elsewhere
   (troff's .pi).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT UnixFiles, UnixErrors;

CONST
  BufSize = 8192;
  StdOut = 1;

VAR
  buf: ARRAY BufSize OF CHAR;
  len: LONGINT;
  fd: LONGINT;  (* where it is written; -1 for nowhere *)

(* Writes out what is in the buffer *)
PROCEDURE Flush*;
  VAR pos, n: LONGINT; err: UnixErrors.Error;
BEGIN
  pos := 0;
  IF fd < 0 THEN len := 0; RETURN END;
  (* a write may take less than it was given (a pipe); one that fails
     loses the rest, as stdio's does *)
  WHILE (pos < len) & UnixFiles.Write(fd, buf, pos, len - pos, n, err)
      & (n > 0) DO
    INC(pos, n)
  END;
  len := 0
END Flush;

(* Writes what is in the buffer, then sends the output to the
   descriptor d from now on, or nowhere if d is -1; d is not closed
   here, nor is the one before it *)
PROCEDURE SetOutput*(d: LONGINT);
BEGIN
  Flush; fd := d
END SetOutput;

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
  len := 0; fd := StdOut
END RoffOut.

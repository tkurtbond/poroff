MODULE RoffScan;
(* RoffScan: reading a RoffInput.Reader as the C postprocessors read
   ditroff, with getc, ungetc, fscanf's %d, %f and %s, fgets, and dpost's
   sget (misc.c).

   A Scanner gives bytes back as ungetc does, a few at a time: fscanf
   gives back the one byte that ends a number, sget the blank after a
   word, and dpost ungets a newline after fgets. MaxBack is room for
   more than any of them needs.

   It counts lines itself: line is 1 plus the newlines read and not
   given back, so a message names the line the bad input is on. dpost's
   lineno counts commands that end lines instead, and goes wrong when a
   number is read across a newline or a command counts its line twice
   (Dt); poroff counts real lines (PLAN.md, Phase 6.1, choice 2).

   Blanks are the C's spacechar (asciitype.h), which is isspace in the C
   locale: space, tab, newline, vertical tab, form feed and carriage
   return. fscanf's %d and %f skip the same.

   Halts (AGENTS.md, "Halt codes"): 105, an Unget with no room left.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT RoffInput, S := RoffStrings, Strings;

CONST
  Eof* = -1;  (* Get's value at the end, as getc's EOF *)
  MaxBack = 4;
  NoRoom = 105;
  MaxNumber = 200;  (* longer numerals than StrToReal reads *)

TYPE
  Scanner* = POINTER TO ScannerDesc;
  ScannerDesc* = RECORD
    r-: RoffInput.Reader;
    line-: LONGINT;  (* the line the next byte is on, from 1 *)
    back: ARRAY MaxBack OF INTEGER;  (* bytes given back, last on top *)
    nback: INTEGER
  END;

(* A Scanner of r, at its line 1 *)
PROCEDURE New*(r: RoffInput.Reader): Scanner;
  VAR s: Scanner;
BEGIN
  NEW(s); s.r := r; s.line := 1; s.nback := 0;
  RETURN s
END New;

(* The next byte, 0 .. 255, or Eof *)
PROCEDURE Get*(s: Scanner): INTEGER;
  VAR ch: CHAR; c: INTEGER;
BEGIN
  IF s.nback > 0 THEN DEC(s.nback); c := s.back[s.nback]
  ELSIF RoffInput.Read(s.r, ch) THEN c := ORD(ch)
  ELSE c := Eof
  END;
  IF c = 0AH THEN INC(s.line) END;
  RETURN c
END Get;

(* Gives c back, to be read next; Eof is not given back, as ungetc
   leaves it. Halts (105) if MaxBack bytes are back already. *)
PROCEDURE Unget*(s: Scanner; c: INTEGER);
BEGIN
  IF c # Eof THEN
    ASSERT(s.nback < MaxBack, NoRoom);
    s.back[s.nback] := c; INC(s.nback);
    IF c = 0AH THEN DEC(s.line) END
  END
END Unget;

(* Whether c is a blank, as spacechar says; Eof is not *)
PROCEDURE IsSpace*(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c = ORD(" ")) OR (c >= 9) & (c <= 13)
END IsSpace;

PROCEDURE IsDigit(c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c >= ORD("0")) & (c <= ORD("9"))
END IsDigit;

(* Reads blanks, and gives back the first byte that isn't one *)
PROCEDURE SkipSpace*(s: Scanner);
  VAR c: INTEGER;
BEGIN
  REPEAT c := Get(s) UNTIL ~IsSpace(c);
  Unget(s, c)
END SkipSpace;

(* Reads to the end of the line, its newline included, or to the end *)
PROCEDURE SkipLine*(s: Scanner);
  VAR c: INTEGER;
BEGIN
  REPEAT c := Get(s) UNTIL (c = 0AH) OR (c = Eof)
END SkipLine;

(* Adds c to buf[n], making buf larger as it needs to be *)
PROCEDURE Put(VAR buf: S.String; VAR n: LONGINT; c: INTEGER);
  VAR b: S.String; i: LONGINT;
BEGIN
  IF buf = NIL THEN NEW(buf, 64) END;
  IF n + 1 >= LEN(buf^) THEN
    NEW(b, 2 * LEN(buf^));
    FOR i := 0 TO n - 1 DO b[i] := buf[i] END;
    buf := b
  END;
  buf[n] := CHR(c); INC(n); buf[n] := 0X
END Put;

(* fscanf's %d: blanks, an optional sign and decimal digits, in n, as
   an int, as strtol cut to 32 bits gives it (RoffStrings.Strtol); the
   byte after them is given back. FALSE, n unchanged, if there are no
   digits: what was read is not given back, but for the byte that is
   not a digit. *)
PROCEDURE Int*(s: Scanner; VAR n: INTEGER): BOOLEAN;
  VAR c: INTEGER; buf: S.String; len, i: LONGINT;
BEGIN
  SkipSpace(s);
  buf := NIL; len := 0;
  c := Get(s);
  IF (c = ORD("-")) OR (c = ORD("+")) THEN Put(buf, len, c); c := Get(s) END;
  IF ~IsDigit(c) THEN Unget(s, c); RETURN FALSE END;
  REPEAT Put(buf, len, c); c := Get(s) UNTIL ~IsDigit(c);
  Unget(s, c);
  i := 0; n := S.Strtol(buf^, i);
  RETURN TRUE
END Int;

(* fscanf's %f: blanks, then a decimal numeral (an optional sign,
   digits with an optional point, a digit before or after it, and an
   optional exponent), in x, as strtof gives it. An "e" with no digits
   after it is given back, with its sign, as strtod leaves them. FALSE,
   x unchanged, if there is no numeral. glibc's %f also reads "inf",
   "nan" and hexadecimal; troff writes none of them. *)
PROCEDURE Real*(s: Scanner; VAR x: REAL): BOOLEAN;
  VAR c, e, sign: INTEGER; buf: S.String; len, digits: LONGINT;
BEGIN
  SkipSpace(s);
  buf := NIL; len := 0; digits := 0;
  c := Get(s);
  IF (c = ORD("-")) OR (c = ORD("+")) THEN Put(buf, len, c); c := Get(s) END;
  WHILE IsDigit(c) DO Put(buf, len, c); INC(digits); c := Get(s) END;
  IF c = ORD(".") THEN
    Put(buf, len, c); c := Get(s);
    WHILE IsDigit(c) DO Put(buf, len, c); INC(digits); c := Get(s) END
  END;
  IF digits = 0 THEN Unget(s, c); RETURN FALSE END;
  IF (c = ORD("e")) OR (c = ORD("E")) THEN
    e := c; c := Get(s); sign := Eof;
    IF (c = ORD("-")) OR (c = ORD("+")) THEN sign := c; c := Get(s) END;
    IF IsDigit(c) THEN
      Put(buf, len, e);
      IF sign # Eof THEN Put(buf, len, sign) END;
      REPEAT Put(buf, len, c); c := Get(s) UNTIL ~IsDigit(c)
    ELSE
      Unget(s, c); Unget(s, sign); c := e
    END
  END;
  Unget(s, c);
  IF len > MaxNumber THEN x := 0 ELSE Strings.StrToReal(buf^, x) END;
  RETURN TRUE
END Real;

(* sget: blanks, then the bytes up to the next blank or the end, in w,
   with a 0X after them; the blank is given back. w is "" at the end.
   As sget, it keeps no more than max - 1 bytes, max being the size of
   the C's buffer, but reads the rest of the word. *)
PROCEDURE Word*(s: Scanner; max: LONGINT; VAR w: S.String);
  VAR c: INTEGER; len: LONGINT;
BEGIN
  w := NIL; len := 0; Put(w, len, 0); len := 0;
  REPEAT c := Get(s) UNTIL ~IsSpace(c);
  WHILE c # Eof DO
    IF IsSpace(c) THEN Unget(s, c); RETURN END;
    IF len + 1 < max THEN Put(w, len, c) END;
    c := Get(s)
  END
END Word;

(* fgets: the bytes up to and with the next newline, or to the end, in
   line[0 .. len-1], with a 0X after them; FALSE, line "", len 0, at the
   end. A line has no bound, where fgets cuts it at its buffer's size. *)
PROCEDURE Line*(s: Scanner; VAR line: S.String; VAR len: LONGINT): BOOLEAN;
  VAR c: INTEGER;
BEGIN
  line := NIL; len := 0; Put(line, len, 0); len := 0;
  c := Get(s);
  WHILE c # Eof DO
    Put(line, len, c);
    IF c = 0AH THEN RETURN TRUE END;
    c := Get(s)
  END;
  RETURN len > 0
END Line;

END RoffScan.

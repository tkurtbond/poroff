MODULE RefText;
(* RefText: what refer and its companions build their text in, and the
   C library's character classes as they see them.

   The C builds its answers in fixed arrays (refer's answer[ANSLEN],
   tagout's out[], baddrop's output[TXTLEN]) and its files in /tmp; a
   Buffer grows instead, so neither a limit nor a temporary file is
   needed (PLAN.md, Phase 13.1, the user's #4b and #6b).

   The classes are the C locale's, which is C.UTF-8's for a single
   byte: only ASCII letters and digits are isalpha and isdigit, and a
   byte above 127 is neither, read signed or unsigned.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, UnixErrors, UnixFiles, RoffInput, S := RoffStrings;

TYPE
  (* Bytes appended one after another: s[0 .. len-1], with a 0X after
     them, so s^ is a C string when the bytes hold no 0X *)
  Buffer* = POINTER TO BufferDesc;
  BufferDesc* = RECORD
    s-: S.String;
    len-: LONGINT
  END;

PROCEDURE New*(): Buffer;
  VAR b: Buffer;
BEGIN
  NEW(b); NEW(b.s, 64); b.s[0] := 0X; b.len := 0;
  RETURN b
END New;

PROCEDURE Clear*(b: Buffer);
BEGIN
  b.len := 0; b.s[0] := 0X
END Clear;

(* Room for n more bytes and the 0X *)
(* b cut to its first n bytes *)
PROCEDURE Truncate*(b: Buffer; n: LONGINT);
BEGIN
  IF (n >= 0) & (n < b.len) THEN b.len := n; b.s[n] := 0X END
END Truncate;

PROCEDURE Room(b: Buffer; n: LONGINT);
  VAR a: S.String; size, i: LONGINT;
BEGIN
  IF b.len + n + 1 > LEN(b.s^) THEN
    size := 2 * LEN(b.s^);
    WHILE b.len + n + 1 > size DO size := 2 * size END;
    a := b.s; NEW(b.s, size);
    FOR i := 0 TO b.len - 1 DO b.s[i] := a[i] END
  END
END Room;

PROCEDURE Char*(b: Buffer; ch: CHAR);
BEGIN
  Room(b, 1); b.s[b.len] := ch; INC(b.len); b.s[b.len] := 0X
END Char;

(* s[from .. from+n-1] *)
PROCEDURE Bytes*(b: Buffer; s-: ARRAY OF CHAR; from, n: LONGINT);
  VAR i: LONGINT;
BEGIN
  Room(b, n);
  FOR i := 0 TO n - 1 DO b.s[b.len + i] := s[from + i] END;
  INC(b.len, n); b.s[b.len] := 0X
END Bytes;

(* s up to its 0X *)
PROCEDURE String*(b: Buffer; s-: ARRAY OF CHAR);
BEGIN
  Bytes(b, s, 0, S.Length(s))
END String;

(* n in decimal, as %ld; at least width digits, with zeros before
   them, as %0*ld *)
PROCEDURE Int*(b: Buffer; n: HUGEINT; width: INTEGER);
  VAR d: ARRAY 24 OF CHAR; i: INTEGER;
BEGIN
  IF n < 0 THEN Char(b, "-"); n := -n END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(i) UNTIL n = 0;
  WHILE width > i DO Char(b, "0"); DEC(width) END;
  WHILE i > 0 DO DEC(i); Char(b, d[i]) END
END Int;

(* The index's words, written and read as the C's fwrite and fread
   write and read an int and a long: in the machine's size and byte
   order (PLAN.md, Phase 13.1, #5a). An int is 4 bytes on every host
   poroff runs on, INTEGER under -OC; a long is LONGINT's size, 8 on a
   64-bit host and 4 on a 32-bit one *)
PROCEDURE PutInt*(b: Buffer; x: INTEGER);
  VAR a: ARRAY SIZE(INTEGER) OF CHAR;
BEGIN
  SYSTEM.MOVE(SYSTEM.ADR(x), SYSTEM.ADR(a[0]), SIZE(INTEGER));
  Bytes(b, a, 0, SIZE(INTEGER))
END PutInt;

PROCEDURE PutLong*(b: Buffer; x: LONGINT);
  VAR a: ARRAY SIZE(LONGINT) OF CHAR;
BEGIN
  SYSTEM.MOVE(SYSTEM.ADR(x), SYSTEM.ADR(a[0]), SIZE(LONGINT));
  Bytes(b, a, 0, SIZE(LONGINT))
END PutLong;

(* The int at s[pos ..]: FALSE if s[0 .. len-1] ends before it, as
   fread finding too few bytes *)
PROCEDURE GetInt*(s-: ARRAY OF CHAR; len, pos: LONGINT; VAR x: INTEGER): BOOLEAN;
BEGIN
  IF (pos < 0) OR (pos + SIZE(INTEGER) > len) THEN RETURN FALSE END;
  SYSTEM.MOVE(SYSTEM.ADR(s[pos]), SYSTEM.ADR(x), SIZE(INTEGER));
  RETURN TRUE
END GetInt;

PROCEDURE GetLong*(s-: ARRAY OF CHAR; len, pos: LONGINT; VAR x: LONGINT): BOOLEAN;
BEGIN
  IF (pos < 0) OR (pos + SIZE(LONGINT) > len) THEN RETURN FALSE END;
  SYSTEM.MOVE(SYSTEM.ADR(s[pos]), SYSTEM.ADR(x), SIZE(LONGINT));
  RETURN TRUE
END GetLong;

(* The bytes as a String of their own *)
PROCEDURE Copy*(b: Buffer): S.String;
BEGIN
  RETURN S.Sub(b.s^, 0, b.len)
END Copy;

(* The whole of the file at path: FALSE if it can't be opened *)
PROCEDURE ReadFile*(path-: ARRAY OF CHAR; b: Buffer): BOOLEAN;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; ch: CHAR;
BEGIN
  Clear(b);
  IF ~RoffInput.Open(path, r, err) THEN RETURN FALSE END;
  WHILE RoffInput.Read(r, ch) DO Char(b, ch) END;
  RoffInput.Close(r);
  RETURN TRUE
END ReadFile;

(* The rest of r, appended to b *)
PROCEDURE ReadAll*(r: RoffInput.Reader; b: Buffer);
  VAR ch: CHAR;
BEGIN
  WHILE RoffInput.Read(r, ch) DO Char(b, ch) END
END ReadAll;

(* b written to the file at path, made if it isn't there (mode 666
   less the umask, as fopen's), emptied first, or, with add, added to
   at its end: FALSE if it can't be opened or written *)
PROCEDURE WriteFile*(path-: ARRAY OF CHAR; b: Buffer; add: BOOLEAN): BOOLEAN;
  VAR fd, pos, n: LONGINT; err: UnixErrors.Error; p: S.String; how: SET; ok: BOOLEAN;
BEGIN
  p := S.New(path);
  IF add THEN how := {UnixFiles.create, UnixFiles.append}
  ELSE how := {UnixFiles.create, UnixFiles.truncate}
  END;
  IF ~UnixFiles.OpenWrite(p^, how, 1B6H, fd, err) THEN RETURN FALSE END;
  pos := 0; ok := TRUE;
  WHILE ok & (pos < b.len) DO
    ok := UnixFiles.Write(fd, b.s^, pos, b.len - pos, n, err) & (n > 0);
    INC(pos, n)
  END;
  UnixFiles.Close(fd);
  RETURN ok
END WriteFile;

PROCEDURE IsDigit*(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch >= "0") & (ch <= "9")
END IsDigit;

PROCEDURE IsUpper*(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch >= "A") & (ch <= "Z")
END IsUpper;

PROCEDURE IsAlpha*(ch: CHAR): BOOLEAN;
BEGIN
  RETURN IsUpper(ch) OR (ch >= "a") & (ch <= "z")
END IsAlpha;

PROCEDURE IsAlnum*(ch: CHAR): BOOLEAN;
BEGIN
  RETURN IsAlpha(ch) OR IsDigit(ch)
END IsAlnum;

(* ch with 040 set if it is an upper-case letter, as tolower and the
   C's "c |= 040" after isupper *)
PROCEDURE Lower*(ch: CHAR): CHAR;
BEGIN
  IF IsUpper(ch) THEN RETURN CHR(ORD(ch) + 32) END;
  RETURN ch
END Lower;

END RefText.

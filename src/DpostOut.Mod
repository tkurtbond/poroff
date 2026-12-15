MODULE DpostOut;
(* DpostOut: dpost's output streams, kept in memory. The C writes the
   pages to its standard output, which it has made a temporary file, and
   the document's global data, resources, supplied and needed resources
   and custom page setup to five more, and at the end writes the header
   to the real standard output and copies each file into its place
   (dpost.c, main and header). Here each is a Stream, a growing buffer
   (PLAN.md, Phase 6.2, choice 1); the output is the same. A Stream made
   by Discard keeps nothing: it is dpost's /dev/null, for the pages -o
   leaves out (redirect).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, UnixErrors, RoffInput, RoffOut;

TYPE
  Buffer = POINTER TO ARRAY OF CHAR;

  Stream* = POINTER TO StreamDesc;
  StreamDesc* = RECORD
    buf: Buffer;
    len: LONGINT;
    discard: BOOLEAN
  END;

PROCEDURE New*(): Stream;
  VAR s: Stream;
BEGIN
  NEW(s); NEW(s.buf, 4096); s.len := 0; s.discard := FALSE;
  RETURN s
END New;

(* A Stream that keeps nothing written to it *)
PROCEDURE Discard*(): Stream;
  VAR s: Stream;
BEGIN
  NEW(s); s.buf := NIL; s.len := 0; s.discard := TRUE;
  RETURN s
END Discard;

(* Room in s.buf for n more bytes. The buffer doubles, moved whole:
   copied a byte at a time it was a quarter of dpost's time on a
   document that supplies its fonts (PLAN.md, Phase 14.2). *)
PROCEDURE Reserve(s: Stream; n: LONGINT);
  VAR b: Buffer; m: LONGINT;
BEGIN
  IF s.len + n > LEN(s.buf^) THEN
    m := 2 * LEN(s.buf^);
    WHILE s.len + n > m DO m := 2 * m END;
    NEW(b, m);
    IF s.len > 0 THEN
      SYSTEM.MOVE(SYSTEM.ADR(s.buf[0]), SYSTEM.ADR(b[0]), s.len)
    END;
    s.buf := b
  END
END Reserve;

PROCEDURE Char*(s: Stream; ch: CHAR);
BEGIN
  IF ~s.discard THEN
    IF s.len = LEN(s.buf^) THEN Reserve(s, 1) END;
    s.buf[s.len] := ch; INC(s.len)
  END
END Char;

(* b, a byte, in two hex digits taken from digits, room made once: a
   supplied font's bytes went out a Char at a time, a seventh of dpost's
   time on a document that supplies OpenType fonts (Phase 14.2) *)
PROCEDURE Hex*(s: Stream; b: LONGINT; digits-: ARRAY OF CHAR);
BEGIN
  IF ~s.discard THEN
    Reserve(s, 2);
    s.buf[s.len] := digits[b DIV 16]; s.buf[s.len + 1] := digits[b MOD 16];
    INC(s.len, 2)
  END
END Hex;

(* t[0 .. n-1], 0Xs and all *)
PROCEDURE Bytes*(s: Stream; t-: ARRAY OF CHAR; n: LONGINT);
BEGIN
  ASSERT((n >= 0) & (n <= LEN(t)));
  IF ~s.discard & (n > 0) THEN
    Reserve(s, n);
    SYSTEM.MOVE(SYSTEM.ADR(t[0]), SYSTEM.ADR(s.buf[s.len]), n);
    INC(s.len, n)
  END
END Bytes;

(* t, up to its first 0X *)
PROCEDURE String*(s: Stream; t-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  IF ~s.discard THEN
    (* measured, then moved whole: a Char a byte was a fifth of dpost's
       time on a document that supplies a PostScript font (Phase 14.2) *)
    i := 0;
    WHILE (i < LEN(t)) & (t[i] # 0X) DO INC(i) END;
    IF i > 0 THEN
      Reserve(s, i);
      SYSTEM.MOVE(SYSTEM.ADR(t[0]), SYSTEM.ADR(s.buf[s.len]), i);
      INC(s.len, i)
    END
  END
END String;

(* n in decimal, as printf's %d writes it *)
PROCEDURE Int*(s: Stream; n: HUGEINT);
  VAR d: ARRAY 24 OF CHAR; i: INTEGER; q, r: HUGEINT;
BEGIN
  (* the digits are taken from -|n|, which MIN(HUGEINT) has too *)
  IF n < 0 THEN Char(s, "-") ELSE n := -n END;
  i := 0;
  REPEAT
    q := n DIV 10; r := n - q * 10;
    IF r # 0 THEN INC(q); r := 10 - r END;
    d[i] := CHR(ORD("0") + SHORT(SHORT(r))); INC(i);
    n := q
  UNTIL n = 0;
  WHILE i > 0 DO DEC(i); Char(s, d[i]) END
END Int;

PROCEDURE Ln*(s: Stream);
BEGIN
  Char(s, 0AX)
END Ln;

(* Copies the file path to s, or gives FALSE if it can't be opened, as
   misc.c's cat does; a read error ends the copy, and is not reported *)
PROCEDURE CopyFile*(path-: ARRAY OF CHAR; s: Stream): BOOLEAN;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; ch: CHAR;
BEGIN
  IF ~RoffInput.Open(path, r, err) THEN RETURN FALSE END;
  WHILE RoffInput.Read(r, ch) DO Char(s, ch) END;
  RoffInput.Close(r);
  RETURN TRUE
END CopyFile;

(* Writes s to standard output (RoffOut) *)
PROCEDURE Write*(s: Stream);
BEGIN
  IF s.len > 0 THEN RoffOut.Bytes(s.buf^, s.len) END
END Write;

(* Whether s is a Stream made by Discard *)
PROCEDURE Discards*(s: Stream): BOOLEAN;
BEGIN
  RETURN s.discard
END Discards;

END DpostOut.

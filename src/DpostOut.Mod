MODULE DpostOut;
(* DpostOut: dpost's output streams, kept in memory. The C writes the
   pages to its standard output, which it has made a temporary file, and
   the document's global data, resources, supplied and needed resources
   and custom page setup to five more, and at the end writes the header
   to the real standard output and copies each file into its place
   (dpost.c, main and header). Here each is a Stream kept in memory
   (PLAN.md, Phase 6.2, choice 1); the output is the same. A Stream made
   by Discard keeps nothing: it is dpost's /dev/null, for the pages -o
   leaves out (redirect).

   A Stream is a chain of blocks, never copied once written. A buffer
   that doubled as it grew held a document's supplied fonts in up to
   twice their size, and twice again while it moved, and the collector
   keeps its heap at twice the live data: dpost took four times the
   reference's memory on a document that supplies its OpenType fonts
   (PLAN.md, Phase 14.3, #1b).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, UnixErrors, RoffInput, RoffOut;

CONST
  firstSize = 4096;  (* most streams hold a few lines *)
  maxSize = 65536;   (* blocks double up to this size *)

TYPE
  (* The bytes of a stream, a block at a time: dpdf compresses a page's
     stream from its blocks, with no copy of the whole *)
  Data* = POINTER TO ARRAY OF CHAR;

  Block = POINTER TO BlockDesc;
  BlockDesc = RECORD
    data: Data;
    len: LONGINT;  (* bytes used in data *)
    next: Block
  END;

  Stream* = POINTER TO StreamDesc;
  StreamDesc* = RECORD
    first, last: Block;  (* written into last *)
    total: HUGEINT;      (* bytes kept, for dpdf's offsets and lengths *)
    discard: BOOLEAN
  END;

  Cursor* = RECORD
    b: Block
  END;

PROCEDURE NewBlock(size: LONGINT): Block;
  VAR b: Block;
BEGIN
  NEW(b); NEW(b.data, size); b.len := 0; b.next := NIL;
  RETURN b
END NewBlock;

PROCEDURE New*(): Stream;
  VAR s: Stream;
BEGIN
  NEW(s); s.first := NewBlock(firstSize); s.last := s.first;
  s.total := 0; s.discard := FALSE;
  RETURN s
END New;

(* A Stream that keeps nothing written to it *)
PROCEDURE Discard*(): Stream;
  VAR s: Stream;
BEGIN
  NEW(s); s.first := NIL; s.last := NIL; s.total := 0; s.discard := TRUE;
  RETURN s
END Discard;

(* A new last block for s, s.last being full *)
PROCEDURE Grow(s: Stream);
  VAR size: LONGINT;
BEGIN
  size := 2 * LEN(s.last.data^);
  IF size > maxSize THEN size := maxSize END;
  s.last.next := NewBlock(size); s.last := s.last.next
END Grow;

(* The n bytes at adr, moved a block's room at a time *)
PROCEDURE Put(s: Stream; adr: SYSTEM.ADDRESS; n: LONGINT);
  VAR b: Block; m: LONGINT;
BEGIN
  INC(s.total, n);
  WHILE n > 0 DO
    b := s.last;
    IF b.len = LEN(b.data^) THEN Grow(s); b := s.last END;
    m := LEN(b.data^) - b.len;
    IF m > n THEN m := n END;
    SYSTEM.MOVE(adr, SYSTEM.ADR(b.data[b.len]), m);
    INC(b.len, m); INC(adr, m); DEC(n, m)
  END
END Put;

PROCEDURE Char*(s: Stream; ch: CHAR);
  VAR b: Block;
BEGIN
  IF ~s.discard THEN
    b := s.last;
    IF b.len = LEN(b.data^) THEN Grow(s); b := s.last END;
    b.data[b.len] := ch; INC(b.len); INC(s.total)
  END
END Char;

(* b, a byte, in two hex digits taken from digits, room made once: a
   supplied font's bytes went out a Char at a time, a seventh of dpost's
   time on a document that supplies OpenType fonts (Phase 14.2) *)
PROCEDURE Hex*(s: Stream; b: LONGINT; digits-: ARRAY OF CHAR);
  VAR k: Block;
BEGIN
  IF ~s.discard THEN
    k := s.last;
    IF k.len + 2 <= LEN(k.data^) THEN
      k.data[k.len] := digits[b DIV 16]; k.data[k.len + 1] := digits[b MOD 16];
      INC(k.len, 2); INC(s.total, 2)
    ELSE
      Char(s, digits[b DIV 16]); Char(s, digits[b MOD 16])
    END
  END
END Hex;

(* t[0 .. n-1], 0Xs and all *)
PROCEDURE Bytes*(s: Stream; t-: ARRAY OF CHAR; n: LONGINT);
BEGIN
  ASSERT((n >= 0) & (n <= LEN(t)));
  IF ~s.discard & (n > 0) THEN
    Put(s, SYSTEM.ADR(t[0]), n)
  END
END Bytes;

(* t[start .. start+n-1] *)
PROCEDURE Slice*(s: Stream; t-: ARRAY OF CHAR; start, n: LONGINT);
BEGIN
  ASSERT((start >= 0) & (n >= 0) & (start + n <= LEN(t)));
  IF ~s.discard & (n > 0) THEN
    Put(s, SYSTEM.ADR(t[start]), n)
  END
END Slice;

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
      Put(s, SYSTEM.ADR(t[0]), i)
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
  VAR b: Block;
BEGIN
  IF ~s.discard THEN
    b := s.first;
    WHILE b # NIL DO
      IF b.len > 0 THEN RoffOut.Bytes(b.data^, b.len) END;
      b := b.next
    END
  END
END Write;

(* The number of bytes written to s and kept *)
PROCEDURE Length*(s: Stream): HUGEINT;
BEGIN
  RETURN s.total
END Length;

(* Sets c at the first block of s *)
PROCEDURE Open*(s: Stream; VAR c: Cursor);
BEGIN
  c.b := s.first
END Open;

(* The next block's bytes, data[0 .. n-1], n > 0, or FALSE at the end *)
PROCEDURE Next*(VAR c: Cursor; VAR data: Data; VAR n: LONGINT): BOOLEAN;
BEGIN
  WHILE (c.b # NIL) & (c.b.len = 0) DO c.b := c.b.next END;
  IF c.b = NIL THEN RETURN FALSE END;
  data := c.b.data; n := c.b.len; c.b := c.b.next;
  RETURN TRUE
END Next;

(* Appends the bytes of t to s *)
PROCEDURE Append*(s, t: Stream);
  VAR c: Cursor; d: Data; n: LONGINT;
BEGIN
  Open(t, c);
  WHILE Next(c, d, n) DO Bytes(s, d^, n) END
END Append;

(* Whether s is a Stream made by Discard *)
PROCEDURE Discards*(s: Stream): BOOLEAN;
BEGIN
  RETURN s.discard
END Discards;

END DpostOut.

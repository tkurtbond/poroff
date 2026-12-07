MODULE RoffFontMap;
(*
 * Copyright (c) 2015, Carsten Kunze
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions are met:
 *
 * 1. Redistributions of source code must retain the above copyright notice,
 *    this list of conditions and the following disclaimer.
 *
 * 2. Redistributions in binary form must reproduce the above copyright notice,
 *    this list of conditions and the following disclaimer in the documentation
 *    and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
 * AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
 * LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
 * CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
 * SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
 * INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
 * CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
 * ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
 * POSSIBILITY OF SUCH DAMAGE.
 *)

(* RoffFontMap: a device's font map, devX/FONTMAP, which names the font
   file to load for a font name (devpost's maps TR to R). From
   heirloom-doctools' troff/troff.d/fontmap.c (rdftmap, mapft, getword),
   BSD 2-Clause, © 2015 Carsten Kunze, as this module is; the C keeps
   the map in its AVL tree (stuff/bst/bst.c, BSD 2-Clause, © 2015-2016
   Kunze), and this keeps it in a hash table, as only lookup is wanted.

   troff reads the map before DESC (t10.c), and maps a font's name when
   it loads the font (t6.c, t10.c); dpost does the same (dpost.c).

   The file holds pairs of words, a name and the name to load in its
   place, separated by blanks and tabs. A pair is on one line, and one
   line may hold several pairs (the C reads them two words at a time);
   "#" begins a comment, to the line's end; a line may be empty. As the
   C:
   - a file that isn't there is an empty map, quietly;
   - any other failure to read it, a line with an odd number of words,
     a file that ends after a name and before its pair, and a name
     mapped twice are fatal: Read gives the C's message and FALSE, and
     the tool exits with status 1, as the C does;
   - a name is mapped once: a name that maps to a mapped name maps to
     the latter, not on to the name it maps to.

   Differences from the C (docs/user/differences.md):
   - A carriage return is a blank, as space and tab are, so a map with
     CR LF line ends reads as one with LF ones. The C keeps the CR in
     the line's last name, so every font such a map names last on a
     line fails to load, by a name ending in CR; and a blank before
     the CR makes the CR a name with no pair, a syntax error (Phase
     5.4, #3b).
   - A directory is the C's read error, "Is a directory", on every
     system: the C reads a directory's bytes where the system gives
     them (NetBSD).
   - The C's fstat failure ("Can't get font map file status") can't
     happen here: the file is read without its size.
   - The C writes a 0 one byte past its copy of the file, when the file
     ends in a name with no newline after it; this doesn't (decision
     11). *)

IMPORT RoffInput, RoffDiag, RoffStrings, UnixErrors;

CONST
  Buckets = 64;
  (* GetWord's results *)
  Got = 0; None = 1; Bad = 2;

TYPE
  Entry = POINTER TO EntryDesc;
  EntryDesc = RECORD
    next: Entry;
    key, val: RoffStrings.String
  END;
  Map* = POINTER TO MapDesc;
  MapDesc = RECORD
    table: ARRAY Buckets OF Entry
  END;
  (* The file being read, as the C's buf, bufp and bufe *)
  Buffer = RECORD
    path: RoffStrings.String;
    buf: RoffStrings.String;
    pos, len: LONGINT
  END;

PROCEDURE Hash(s-: ARRAY OF CHAR): INTEGER;
  VAR h, i: LONGINT;
BEGIN
  h := 0; i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    h := (h * 31 + ORD(s[i])) MOD Buckets; INC(i)
  END;
  RETURN SHORT(h)
END Hash;

PROCEDURE Find(m: Map; key-: ARRAY OF CHAR): Entry;
  VAR e: Entry;
BEGIN
  e := m.table[Hash(key)];
  WHILE (e # NIL) & ~RoffStrings.Equal(e.key^, key) DO e := e.next END;
  RETURN e
END Find;

(* The name to load for the font name, or NIL if the map has none
   (mapft, which gives name itself then) *)
PROCEDURE Get*(m: Map; name-: ARRAY OF CHAR): RoffStrings.String;
  VAR e: Entry;
BEGIN
  e := Find(m, name);
  IF e = NIL THEN RETURN NIL END;
  RETURN e.val
END Get;

(* "<tool>: <what> <path>" and a newline *)
PROCEDURE Fail(what-: ARRAY OF CHAR; VAR b: Buffer);
BEGIN
  RoffDiag.Begin; RoffDiag.String(what); RoffDiag.String(b.path^);
  RoffDiag.Ln; RoffDiag.End
END Fail;

(* "<tool>: <what> <path>: <message>", as the C's message and perror *)
PROCEDURE FailSys(what-, path-, message-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(what); RoffDiag.String(path);
  RoffDiag.String(": "); RoffDiag.String(message); RoffDiag.Ln;
  RoffDiag.End
END FailSys;

PROCEDURE Blank(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = " ") OR (ch = 9X) OR (ch = 0DX)
END Blank;

(* The next word of b in w (getword). A name (~value) may follow blanks
   and lines that are empty or comments, and must have a blank after
   it; at the file's end there is None. A value must follow blanks
   only, on the name's line. Bad, with the C's message, when not so. *)
PROCEDURE GetWord(VAR b: Buffer; value: BOOLEAN;
    VAR w: RoffStrings.String): INTEGER;
  VAR pos, start, end, i: LONGINT; ch: CHAR;
BEGIN
  pos := b.pos;
  LOOP
    WHILE (pos < b.len) & Blank(b.buf[pos]) DO INC(pos) END;
    IF pos = b.len THEN
      IF value THEN Fail("Unexpected end of font map file ", b); RETURN Bad END;
      RETURN None
    END;
    ch := b.buf[pos];
    IF (ch # "#") & (ch # 0AX) THEN EXIT END;
    IF value THEN Fail("Syntax error in font map file ", b); RETURN Bad END;
    WHILE (pos < b.len) & (b.buf[pos] # 0AX) DO INC(pos) END;
    IF pos < b.len THEN INC(pos) END
  END;
  start := pos;
  WHILE (pos < b.len) & ~Blank(b.buf[pos]) & (b.buf[pos] # 0AX)
      & (b.buf[pos] # "#") DO
    INC(pos)
  END;
  IF ~value & (pos < b.len) THEN
    ch := b.buf[pos];
    IF (ch = "#") OR (ch = 0AX) THEN
      Fail("Syntax error in font map file ", b); RETURN Bad
    END
  END;
  (* cut at a 0X in it, as the C's strdup cuts it *)
  end := start;
  WHILE (end < pos) & (b.buf[end] # 0X) DO INC(end) END;
  NEW(w, end - start + 1);
  FOR i := start TO end - 1 DO w[i - start] := b.buf[i] END;
  w[end - start] := 0X;
  b.pos := pos;
  RETURN Got
END GetWord;

(* Reads all of r into b.buf[0 .. b.len-1]; FALSE, with the C's message,
   on a read error *)
PROCEDURE Slurp(r: RoffInput.Reader; VAR b: Buffer): BOOLEAN;
  VAR ch: CHAR; t: RoffStrings.String; i: LONGINT;
BEGIN
  IF RoffInput.IsDirectory(r) THEN
    (* the C's read fails with EISDIR, whose text is this everywhere *)
    FailSys("Can't read font map file ", b.path^, "Is a directory");
    RETURN FALSE
  END;
  NEW(b.buf, 256); b.len := 0;
  WHILE RoffInput.Read(r, ch) DO
    IF b.len + 1 >= LEN(b.buf^) THEN
      NEW(t, 2 * LEN(b.buf^));
      FOR i := 0 TO b.len - 1 DO t[i] := b.buf[i] END;
      b.buf := t
    END;
    b.buf[b.len] := ch; INC(b.len)
  END;
  b.buf[b.len] := 0X;
  IF r.failed THEN
    FailSys("Can't read font map file ", b.path^, r.error);
    RETURN FALSE
  END;
  RETURN TRUE
END Slurp;

(* Reads the map in the file path into m (rdftmap). A file that isn't
   there gives an empty map. FALSE, m NIL, with the C's message, if the
   file can't be read or is wrong; the tool then exits with status 1. *)
PROCEDURE Read*(path-: ARRAY OF CHAR; VAR m: Map): BOOLEAN;
  VAR r: RoffInput.Reader; err, msg: UnixErrors.Error; b: Buffer;
    key, val: RoffStrings.String; e: Entry; ok: BOOLEAN; i, h: INTEGER;
    k: INTEGER; text: ARRAY UnixErrors.TextLen OF CHAR;
BEGIN
  NEW(m); FOR i := 0 TO Buckets - 1 DO m.table[i] := NIL END;
  b.path := RoffStrings.New(path); b.pos := 0;
  IF ~RoffInput.Open(path, r, err) THEN
    IF err.code = UnixErrors.ENOENT THEN RETURN TRUE END;
    (* perror's text alone: an empty what leaves ": " before it *)
    UnixErrors.SetSystem(msg, err.code, "");
    i := 2;
    WHILE msg.text[i] # 0X DO text[i - 2] := msg.text[i]; INC(i) END;
    text[i - 2] := 0X;
    FailSys("Can't open font map file ", path, text);
    m := NIL; RETURN FALSE
  END;
  ok := Slurp(r, b);
  RoffInput.Close(r);
  k := Got;
  WHILE ok & (k = Got) DO
    k := GetWord(b, FALSE, key);
    IF k = Got THEN k := GetWord(b, TRUE, val) END;
    IF k = Bad THEN ok := FALSE
    ELSIF k = None THEN (* the end *)
    ELSIF Find(m, key^) # NIL THEN
      (* the C's tree says so first, with no tool's name (bst.c) *)
      RoffDiag.Start; RoffDiag.String("bst_add: Key does already exist");
      RoffDiag.Ln; RoffDiag.End;
      RoffDiag.Begin; RoffDiag.String("Error while adding font mapping ");
      RoffDiag.String(key^); RoffDiag.String(" -> "); RoffDiag.String(val^);
      RoffDiag.Ln; RoffDiag.End;
      ok := FALSE
    ELSE
      h := Hash(key^);
      NEW(e); e.key := key; e.val := val; e.next := m.table[h];
      m.table[h] := e
    END
  END;
  IF ~ok THEN m := NIL END;
  RETURN ok
END Read;

END RoffFontMap.

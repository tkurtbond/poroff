MODULE RefKeys;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* RefKeys: the keys of a bibliography's records, as mkey makes them,
   the common words left out of them, and the hash both they and the
   index use.

   Ported from heirloom-doctools' refer/mkey2.c (dofile, outkey, grec,
   chkey), refer/mkey3.c (common, cominit, c_look) and refer/deliv2.c
   (hash), at 2e9b0c6, under their licence, the Regents of the
   University of California's (LICENSE.d/BERKELEY.LICENSE). Their
   header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "mkey2.c	1.3	05/06/02 SMI"
	from OpenSolaris "mkey3.c	1.4	05/06/02 SMI"
	from OpenSolaris "deliv2.c	1.3	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   What the C does, which this keeps:
   - A record is the lines up to and including an empty one, or the
     end. The C reads them with fgets into 200 bytes, so a line of
     more than 199 bytes comes in pieces, and each piece is judged as
     a line: one beginning "%" or "." sets the field's type from the
     byte after it, and one that is only a newline ends the record.
   - Pieces are kept while the record's length, counting every piece
     read, is under 500, and the field's type is not in the ignore
     list (-i, "XYZ#"); a field's continuation lines keep its type.
   - A key is a run of letters and digits, its first six kept, made
     lower case, and ended by any other byte (one still open at the
     record's end is lost). It is left out if shorter than the least
     length (-l), if shorter than three and either followed by "." or
     following one of ".%,!#$%&'();+:*", if it begins with a digit and
     is not a year from 1000 to 2099, or if it is a common word.
   - A record's keys go on one line: "name:start,length", a tab, and
     the keys parted by blanks, no more than the key count (-k); with
     -s (no labels) the keys alone; with -w, the whole file one record,
     "name", a tab and the keys.
   - The common words are the first lines (-n, 100) of the file -c
     names, REFDIR's eign by default, which neither upstream nor
     poroff ships, so none are common unless -c names one. Lines are
     read in pieces of 14 bytes, each a word.

   What poroff does differently (PLAN.md, Phase 13.1):
   - The common words' table grows, where the C's 500 words' space
     overflows, and a full table no longer loops for ever (decision
     11).
   - The hash of a string whose sum is -2^31 is 2^31, where the C's
     negation overflows and the index taken from it falls before its
     table (decision 11). *)

IMPORT UnixErrors, RoffInput, S := RoffStrings, T := RefText, RoffData,
  RoffArgs;

CONST
  MaxLine = 500;	(* the C's MAXLINE: a record's bytes kept *)
  Piece = 199;	(* fgets into tm[200] *)
  ComPiece = 14;	(* fgets into 15 bytes *)
  ComSize = 997;	(* COMTSIZE *)
  KeyLen = 6;

TYPE
  Options* = RECORD
    wholeFile*: BOOLEAN;	(* -w *)
    labels*: BOOLEAN;	(* not -s *)
    keyCount*: LONGINT;	(* -k *)
    minLen*: LONGINT;	(* -l *)
    ignore*: S.String	(* -i *)
  END;

VAR
  (* the common words, as the C's cwds; comName and comCount say
     which, until they are read *)
  comName*: S.String;
  comCount*: LONGINT;
  comRead: BOOLEAN;
  comWords: ARRAY ComSize OF S.String;
  comUsed: LONGINT;

PROCEDURE Defaults*(VAR o: Options);
BEGIN
  o.wholeFile := FALSE; o.labels := TRUE; o.keyCount := 100;
  o.minLen := 3; o.ignore := S.New("XYZ#")
END Defaults;

(* (a * b) MOD 2^32, a and b in 0 .. 2^32-1, without overflowing 64
   bits *)
PROCEDURE MulMod32(a, b: HUGEINT): HUGEINT;
  CONST M = 100000000H;
BEGIN
  RETURN ((a DIV 10000H * b) MOD 10000H * 10000H + a MOD 10000H * b) MOD M
END MulMod32;

(* The C's hash: n := n + c*n + (c << n%4) in unsigned 32 bits, each
   byte read as a signed char, and the absolute value of n as an int *)
PROCEDURE Hash*(s-: ARRAY OF CHAR): HUGEINT;
  CONST M = 100000000H;
  VAR n, c: HUGEINT; i: LONGINT;
BEGIN
  n := 0; i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    c := ORD(s[i]);
    IF c >= 128 THEN c := c - 256 + M END;	(* sign-extended *)
    n := (n + MulMod32(c, n) + MulMod32(c, ASH(1, n MOD 4))) MOD M;
    INC(i)
  END;
  IF n >= M DIV 2 THEN n := M - n END;	(* (int)n, negated *)
  RETURN n
END Hash;

(* Whether s is in the table, as c_look; with enter, s is put in it if
   not *)
PROCEDURE Look(s-: ARRAY OF CHAR; enter: BOOLEAN): BOOLEAN;
  VAR h, tries: LONGINT;
BEGIN
  h := SHORT(Hash(s) MOD ComSize); tries := 0;
  WHILE (comWords[h] # NIL) & (tries < ComSize) DO
    IF S.Equal(s, comWords[h]^) THEN RETURN TRUE END;
    h := (h + 1) MOD ComSize; INC(tries)
  END;
  IF enter & (comWords[h] = NIL) THEN
    comWords[h] := S.New(s); INC(comUsed)
  END;
  RETURN FALSE
END Look;

(* Reads the common words, as cominit: the first comCount lines, read
   as fgets reads them into 15 bytes, so a line of more than 13 bytes
   is more than one word, each less its newline *)
PROCEDURE ComInit;
  VAR r: RoffInput.Reader; err: UnixErrors.Error; ch: CHAR;
    w: ARRAY ComPiece + 1 OF CHAR; i, n: LONGINT; eof: BOOLEAN;
BEGIN
  comRead := TRUE;
  IF comName = NIL THEN comName := S.Concat(RoffData.refDir^, "/eign") END;
  IF ~RoffInput.Open(comName^, r, err) THEN RETURN END;
  eof := FALSE; n := 0;
  WHILE ~eof & (n < comCount) DO
    i := 0; ch := 0X;
    WHILE (i < ComPiece) & (ch # 0AX) & ~eof DO
      IF RoffInput.Read(r, ch) THEN w[i] := ch; INC(i) ELSE eof := TRUE END
    END;
    IF i > 0 THEN
      IF w[i - 1] = 0AX THEN DEC(i) END;	(* trimnl *)
      w[i] := 0X;
      IF (comUsed < ComSize) & ~Look(w, TRUE) THEN END;
      INC(n)
    END
  END;
  RoffInput.Close(r)
END ComInit;

(* Whether s is a common word, as common *)
PROCEDURE Common*(s-: ARRAY OF CHAR): BOOLEAN;
BEGIN
  IF ~comRead THEN ComInit END;
  RETURN Look(s, FALSE)
END Common;

(* The common words from the first count lines of the file name (NIL:
   REFDIR's eign), as -c and -n, read when first needed; those read
   before are forgotten *)
PROCEDURE SetCommon*(name: S.String; count: LONGINT);
  VAR i: LONGINT;
BEGIN
  comName := name; comCount := count; comRead := FALSE; comUsed := 0;
  FOR i := 0 TO ComSize - 1 DO comWords[i] := NIL END
END SetCommon;

(* The value after option -c, -f or -i: the next argument, k moved
   past it; NIL if there is none *)
PROCEDURE Value(VAR k: INTEGER): S.String;
BEGIN
  INC(k);
  IF k < RoffArgs.count THEN RETURN RoffArgs.Get(k) END;
  RETURN NIL
END Value;

(* mkey's options, from argument 1 on, into o, with -c and -n's common
   words set and -f's list in inlist (NIL if none); k the first
   argument after them. Options come first, each a word of its own:
   -c file, -w, -f list, -i fields, -lN (3 if N is not more than 0),
   -nN, -kN and -s; others are passed over. -c, -f or -i with
   nothing after it is as if it weren't given *)
PROCEDURE Args*(VAR o: Options; VAR inlist: S.String; VAR k: INTEGER);
  VAR a, name: S.String; count: LONGINT;
BEGIN
  Defaults(o); name := NIL; count := 100; inlist := NIL;
  k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    CASE a[1] OF
    | "c": name := Value(k)
    | "w": o.wholeFile := TRUE
    | "f": inlist := Value(k)
    | "i": o.ignore := Value(k); IF o.ignore = NIL THEN o.ignore := S.New("") END
    | "l": o.minLen := S.Atoi(a^, 2); IF o.minLen <= 0 THEN o.minLen := 3 END
    | "n": count := S.Atoi(a^, 2)
    | "k": o.keyCount := S.Atoi(a^, 2)
    | "s": o.labels := FALSE
    ELSE
    END;
    INC(k)
  END;
  SetCommon(name, count)
END Args;

(* Whether c is in s, before its 0X, as mindex: never for 0X *)
PROCEDURE In(s-: ARRAY OF CHAR; c: CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    IF s[i] = c THEN RETURN TRUE END;
    INC(i)
  END;
  RETURN FALSE
END In;

(* Whether key, after lead and before trail, is a key, as outkey *)
PROCEDURE Wanted(VAR o: Options; key-: ARRAY OF CHAR; lead, trail: CHAR): BOOLEAN;
  VAR n: LONGINT;
BEGIN
  n := S.Length(key);
  IF n < o.minLen THEN RETURN FALSE END;
  IF n < 3 THEN
    IF trail = "." THEN RETURN FALSE END;
    IF In(".%,!#$%&'();+:*", lead) THEN RETURN FALSE END
  END;
  IF T.IsDigit(key[0]) THEN
    (* the years 1000 to 2099 *)
    IF ~((key[0] = "1") OR (key[0] = "2") & (key[1] = "0")) OR (n # 4) THEN
      RETURN FALSE
    END
  END;
  RETURN ~Common(key)
END Wanted;

(* The keys of the file whose text is text[0 .. len-1] and whose name
   is name, appended to out, as dofile *)
PROCEDURE File*(VAR o: Options; text-: ARRAY OF CHAR; len: LONGINT;
    name-: ARRAY OF CHAR; out: T.Buffer);
  VAR
    pos: LONGINT;	(* the next byte of text *)
    eof: BOOLEAN;
    start, lim: LONGINT;	(* the record's place, lp and lim *)
    rec: T.Buffer;	(* the record's bytes kept *)
    key: ARRAY KeyLen + 1 OF CHAR;
    keyLen: INTEGER;
    alph, used: LONGINT;
    prevc: CHAR;
    i: LONGINT;

  (* The next record into rec, and its length, 0 at the end, as grec *)
  PROCEDURE Record(): LONGINT;
    VAR from, n, k, tlen: LONGINT; type, second: CHAR;
  BEGIN
    IF eof THEN RETURN 0 END;
    T.Clear(rec); type := 0X; tlen := 0;
    WHILE pos < len DO
      (* a piece, as fgets: up to a newline or 199 bytes *)
      from := pos; n := 0;
      REPEAT INC(n); INC(pos) UNTIL (text[pos - 1] = 0AX) OR (n = Piece) OR (pos = len);
      (* its strlen *)
      k := 0; WHILE (k < n) & (text[from + k] # 0X) DO INC(k) END;
      INC(tlen, k);
      IF n > 1 THEN second := text[from + 1] ELSE second := 0X END;
      IF (text[from] = "%") OR (text[from] = ".") THEN type := second END;
      IF (tlen < MaxLine) & ~In(o.ignore^, type) THEN T.Bytes(rec, text, from, k) END;
      IF text[from] = 0AX THEN RETURN tlen END
    END;
    eof := TRUE;
    IF rec.len > 0 THEN RETURN tlen END;
    RETURN 0
  END Record;

  (* The byte c of the record, as chkey *)
  PROCEDURE Key(c: CHAR);
    VAR j: INTEGER;
  BEGIN
    IF T.IsAlnum(c) THEN
      IF alph < KeyLen THEN key[keyLen] := c; INC(keyLen) END;
      INC(alph)
    ELSE
      key[keyLen] := 0X;
      FOR j := 0 TO keyLen - 1 DO key[j] := T.Lower(key[j]) END;
      IF Wanted(o, key, prevc, c) THEN
        IF used = 0 THEN
          IF o.labels THEN
            T.String(out, name);
            IF ~o.wholeFile THEN
              T.Char(out, ":"); T.Int(out, start, 0);
              T.Char(out, ","); T.Int(out, lim, 0)
            END;
            T.Char(out, 9X)
          END
        ELSE T.Char(out, " ")
        END;
        T.String(out, key); INC(used)
      END;
      keyLen := 0; prevc := c; alph := 0
    END
  END Key;

BEGIN
  eof := FALSE; start := 0; prevc := 0X; pos := 0; rec := T.New();
  IF ~o.wholeFile THEN
    lim := Record();
    WHILE lim # 0 DO
      used := 0; alph := 0; keyLen := 0; i := 0;
      WHILE (rec.s[i] # 0X) & (used < o.keyCount) DO Key(rec.s[i]); INC(i) END;
      INC(start, lim);
      IF used # 0 THEN T.Char(out, 0AX) END;
      lim := Record()
    END
  ELSE
    used := 0; alph := 0; keyLen := 0; i := 0;
    WHILE (i < len) & (used < o.keyCount) DO Key(text[i]); INC(i) END;
    IF used # 0 THEN T.Char(out, 0AX) END
  END
END File;

BEGIN
  comName := NIL; comCount := 100; comRead := FALSE; comUsed := 0
END RefKeys.
